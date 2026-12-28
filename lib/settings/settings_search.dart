import 'dart:convert';

import 'package:sqflite/sqflite.dart';

/// Finding a setting by the words a reader types (ADR-0162): each setting's English and Bengali names and the words
/// people use for it (`assets/search/settings_synonyms.json`), in an in-memory FTS5 table, so either language finds it
/// whatever language the screen is in. Pure of widgets: the screens say what there is to find.

/// The words for one setting.
class SettingsDoc {
  const SettingsDoc({
    required this.id,
    required this.title,
    this.words = '',
    this.section = '',
    this.concerns = const [],
  });

  /// What the screens know it by; results come back as these.
  final String id;

  /// Its names, in both languages.
  final String title;

  /// Its line under the name and the words a reader might type for it.
  final String words;

  /// The names of the pages it is on.
  final String section;

  /// The problems this is the answer to, as their chips word them. Asked in those words, it comes first.
  final List<String> concerns;
}

/// The words people use for one setting or one group of them.
class SettingsSynonyms {
  const SettingsSynonyms(this._ids, this.concerns);

  static const empty = SettingsSynonyms({}, []);

  static const asset = 'assets/search/settings_synonyms.json';

  factory SettingsSynonyms.parse(String source) {
    final data = jsonDecode(source);
    if (data is! Map) return empty;
    final ids = <String, String>{};
    final concerns = <Map<String, String>>[];
    for (final e in data.entries) {
      final v = e.value;
      if (v is! Map) continue;
      if (e.key == 'concerns') {
        final en = v['en'], bn = v['bn'];
        if (en is! List || bn is! List) continue;
        for (var i = 0; i < en.length && i < bn.length; i++) {
          concerns.add({'en': '${en[i]}', 'bn': '${bn[i]}'});
        }
        continue;
      }
      ids['${e.key}'] = '${v['en'] ?? ''} ${v['bn'] ?? ''}';
    }
    return SettingsSynonyms(ids, concerns);
  }

  final Map<String, String> _ids;

  /// The problems offered before a word is typed, in the order shown: each `{'en': …, 'bn': …}`.
  final List<Map<String, String>> concerns;

  Iterable<String> get ids => _ids.keys;

  /// Both languages' words for [id], or nothing.
  String of(String id) => _ids[id] ?? '';
}

/// One spelling for what can be typed two ways: the Bengali য়, ড় and ঢ় each have a single code point and a two-part
/// form (letter and nukta) that look alike, and a zero-width joiner or non-joiner is invisible. Both sides of a search
/// are written the same way before they are compared.
String foldSearch(String s) => s
    .replaceAll('\u09DF', '\u09AF\u09BC')
    .replaceAll('\u09DC', '\u09A1\u09BC')
    .replaceAll('\u09DD', '\u09A2\u09BC')
    .replaceAll(RegExp('[\u200C\u200D]'), '')
    .toLowerCase();

final _letterOrDigit = RegExp(r'[\p{L}\p{N}]', unicode: true);

/// The words of a query that hold something to look for.
List<String> searchTerms(String query) => [
  for (final t in foldSearch(query).split(RegExp(r'\s+')))
    if (_letterOrDigit.hasMatch(t)) t,
];

/// [query] as an FTS5 match: every word quoted, so nothing typed is read as syntax, and each a prefix. Null when there is
/// nothing to look for.
String? matchExpression(String query) {
  final terms = searchTerms(query);
  if (terms.isEmpty) return null;
  return [for (final t in terms) '"${t.replaceAll('"', '""')}"*'].join(' ');
}

/// The index over a list of [SettingsDoc]s. Without FTS5 (an SQLite built without it) the words are matched plainly, as
/// the library's search falls back.
class SettingsIndex {
  SettingsIndex._(this._docs, this._db);

  final List<SettingsDoc> _docs;
  final Database? _db;

  /// Whether FTS5 answers the searches.
  bool get indexed => _db != null;

  static Future<SettingsIndex> build(
    List<SettingsDoc> docs, {
    DatabaseFactory? factory,
  }) async {
    Database? db;
    try {
      db = await (factory ?? databaseFactory).openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(singleInstance: false),
      );
      // Bengali vowel signs and the hasanta are marks (M*): the default tokenizer would cut a word at each one
      await db.execute(
        'CREATE VIRTUAL TABLE settings_fts USING fts5(title, words, section, '
        'tokenize="unicode61 categories \'L* M* N* Co\'")',
      );
      final batch = db.batch();
      for (var i = 0; i < docs.length; i++) {
        batch.insert('settings_fts', {
          'rowid': i + 1,
          'title': foldSearch(docs[i].title),
          'words': foldSearch('${docs[i].words} ${docs[i].concerns.join(' ')}'),
          'section': foldSearch(docs[i].section),
        });
      }
      await batch.commit(noResult: true);
    } on Object {
      // no factory (a test with none) or no FTS5: the plain match below answers
      await db?.close();
      db = null;
    }
    return SettingsIndex._(docs, db);
  }

  /// The ids that match [query], best first: a match in the name counts ten times one in the page's, and the words a
  /// reader might type four times. Ties keep the order the settings were given in.
  Future<List<String>> search(String query) async {
    final terms = searchTerms(query);
    if (terms.isEmpty) return const [];
    final found = await _found(query, terms);
    final asked = terms.join(' ');
    final answers = [
      for (final d in _docs)
        if (d.concerns.any((c) => searchTerms(c).join(' ') == asked)) d.id,
    ];
    return [
      ...answers,
      for (final id in found)
        if (!answers.contains(id)) id,
    ];
  }

  Future<List<String>> _found(String query, List<String> terms) async {
    final db = _db;
    if (db != null) {
      try {
        final rows = await db.rawQuery(
          'SELECT rowid FROM settings_fts WHERE settings_fts MATCH ? '
          'ORDER BY bm25(settings_fts, 10.0, 4.0, 1.0), rowid',
          [matchExpression(query)],
        );
        return _named(terms, [for (final r in rows) (r['rowid'] as int) - 1]);
      } on DatabaseException {
        // a word FTS cannot parse even quoted: the plain match answers
      }
    }
    return _plain(terms);
  }

  /// A setting whose own name holds every word comes before one that only has them among its words.
  List<String> _named(List<String> terms, List<int> ranked) {
    bool named(int i) {
      final title = foldSearch(_docs[i].title);
      return terms.every(title.contains);
    }

    return [
      for (final i in ranked)
        if (named(i)) _docs[i].id,
      for (final i in ranked)
        if (!named(i)) _docs[i].id,
    ];
  }

  List<String> _plain(List<String> terms) => _named(terms, [
    for (var i = 0; i < _docs.length; i++)
      if (terms.every(
        foldSearch(
          '${_docs[i].title} ${_docs[i].words} ${_docs[i].concerns.join(' ')} '
          '${_docs[i].section}',
        ).contains,
      ))
        i,
  ]);

  Future<void> close() async => _db?.close();
}
