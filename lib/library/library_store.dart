import 'dart:async';
import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../listen/portion/quote_audio.dart';
import 'kind_fields.dart';
import '../search/search_terms.dart';
import '../sync/fingerprint.dart';
import 'bulk_ops.dart' show QuoteAsDraft;
import 'models.dart';
import 'search_match.dart' show workMatches;

/// The app's own library of works and quotes, kept on the phone. It is what lets the app work with no
/// server: capture, browse, search, edit, tag and the quiz all read and write this and nothing else.
/// Pairing adds a push and a pull on top; it never replaces this.
abstract interface class LibraryStore {
  Future<Work> addWork(WorkDraft draft);
  Future<Work?> work(int id);
  Future<Work> updateWork(int id, WorkDraft draft);

  /// Deletes a work and every quote that came from it.
  Future<void> deleteWork(int id);

  /// Works, by title, optionally of one kind and matching a query word by word (see workMatches).
  Future<List<Work>> works({WorkKind? kind, String query = ''});

  Future<Quote> addQuote(QuoteDraft draft);
  Future<Quote?> quote(int id);
  Future<Quote> updateQuote(int id, QuoteDraft draft);
  Future<void> deleteQuote(int id);

  /// Takes back a [deleteQuote] (the Undo of a delete). When the server has not been told of the delete yet, the
  /// quote returns as itself, with the server's row it was linked to; true. When it has been told, the server's
  /// bin holds the original and what comes back here is a new quote, with no anthology and no link; false. A quote
  /// that was never on the server has nothing to lose and is always true.
  Future<bool> undeleteQuote(Quote gone);
  Future<void> setFavorite(int id, bool favorite);

  /// Quotes, newest met first. [query] is read word by word: every word, or quoted phrase, must be in the words,
  /// the translation, the note, who said it, the work's title or creator, or a tag of the quote (each word in any
  /// one of these). [tag] keeps only quotes with that tag.
  ///
  /// [standalone] keeps only quotes with no work behind them (a line from a speech, a proverb, something a
  /// friend said): the quote board.
  Future<List<Quote>> quotes({
    int? workId,
    String query = '',
    bool favouritesOnly = false,
    String? tag,
    int? boardId,
    bool unfiled = false,
    bool standalone = false,
    int limit = 200,
    int offset = 0,
  });

  Future<List<String>> tags();
  Future<LibraryCounts> counts();

  /// How many quotes each work has, by work id (a work with none is not in the map).
  Future<Map<int, int>> quoteCounts();

  /// What the paired server has never been given: works and quotes whose `server_id` is empty, oldest first.
  Future<List<Work>> unsyncedWorks();
  Future<List<Quote>> unsyncedQuotes();

  /// Records the server's id for a work or quote it now holds. Changes nothing else, not even `updated_at`:
  /// being on the server is not an edit.
  Future<void> setWorkServerId(int id, int serverId);
  Future<void> setQuoteServerId(int id, int serverId);

  /// Records what the phone and the server last agreed a work or quote said. Like the server id, it is not
  /// an edit and leaves `updated_at` alone.
  Future<void> markWorkSynced(int id, String hash);
  Future<void> markQuoteSynced(int id, String hash);

  /// Sets where in the audiobook a quote was said (ADR-0057). Not an edit: `updated_at` and the sync agreement are
  /// left alone, because the audio time is not part of what the two sides compare.
  Future<void> setQuoteAudio(int id, QuoteAudio audio);

  /// Adds a work or quote that came from the server, already linked to it and already agreed. One write,
  /// so a crash cannot leave it without its server id (which would send it back up as a duplicate).
  Future<Work> adoptWork(WorkDraft draft, int serverId, String hash);
  Future<Quote> adoptQuote(QuoteDraft draft, int serverId, String hash);

  /// Everything, as JSON-encodable data, for a backup or an export.
  Future<Map<String, Object?>> exportAll();

  /// What the reader deleted here that the server still holds, to be deleted there too (its bin keeps it for
  /// a while). Written when a linked work or quote is deleted; cleared once the server has been told.
  Future<List<PendingDeletion>> pendingDeletions();
  Future<void> clearDeletion(int id);

  /// Forgets that a work or quote is on the server, so the next push sends it as new.
  Future<void> unlinkWork(int id);
  Future<void> unlinkQuote(int id);

  /// Removes a work or quote because the server no longer has it. Unlike [deleteWork] and [deleteQuote] it
  /// leaves no pending deletion behind, which would only tell the server what it already knows.
  Future<void> dropWork(int id);
  Future<void> dropQuote(int id);

  /// Records which cover file the server holds for a work ('' for none). Changes nothing else, not even
  /// `updated_at`: a cover is metadata, not an edit.
  Future<void> setWorkCover(int id, String name);

  /// Keeps what the server knows about a work (see [WorkDetails]). Changes nothing else, not even `updated_at`.
  Future<void> setWorkDetails(int id, WorkDetails details);

  /// Sets the rating of a work in half stars (0 to 10; 0 clears it). The phone's own: a fetch of the work's record
  /// from the server leaves it as it is.
  Future<void> setWorkRating(int id, int halves);

  /// The boards, by name, each with how many quotes are on it.
  Future<List<Board>> boards();

  /// Makes a board. A name already in use (any letter case) is an error.
  Future<Board> addBoard(String name, {String color = ''});
  Future<void> renameBoard(int id, String name);
  Future<void> recolourBoard(int id, String color);

  /// Deletes a board. Its quotes are kept, and are no longer on any board.
  Future<void> deleteBoard(int id);

  /// Board sync. [linkBoard] records the server's id, the agreed fingerprint and the server's row;
  /// [adoptBoard] makes a board that came from the server; [applyBoard] writes the server's name and colour
  /// over a board; [dropBoard] removes a board the server no longer has (no pending deletion is left).
  /// None of them fires [changes]: that is for what the reader does.
  Future<void> linkBoard(int id, int serverId, String hash, Map row);
  Future<Board> adoptBoard(
    String name,
    String color,
    int serverId,
    String hash,
    Map row,
  );
  Future<void> applyBoard(
    int id,
    String name,
    String color,
    String hash,
    Map row,
  );
  Future<void> dropBoard(int id);

  /// Forgets that a board is on the server, so the next sync sends it as new.
  Future<void> unlinkBoard(int id);

  /// Where the standalone quotes that are on the server are filed, here and there, and where they were filed
  /// when the two last agreed.
  Future<List<Filing>> filings();

  /// Files a quote on a board here ([boardId] null: on none). No `updated_at`, no [changes].
  Future<void> setQuoteBoard(int quoteId, int? boardId);

  /// Records the server's board the quote was filed on at the last agreement.
  Future<void> markQuoteFiled(int quoteId, int? serverBoard);

  /// Fires after the reader changes the library (add, edit, delete, favourite). Not for what a sync writes.
  Stream<void> get changes;

  /// Replaces everything with what [exportAll] gave. Validated first and written in one transaction, so a
  /// damaged file changes nothing.
  Future<void> replaceAll(Map<String, Object?> data);
}

/// One standalone quote that is on the server: which board it is on here ([boardServerId] is that board's id
/// on the server), and the server's board at the last agreement ([agreed]).
class Filing {
  const Filing({
    required this.quoteId,
    required this.quoteServerId,
    required this.boardId,
    required this.boardServerId,
    required this.agreed,
  });
  final int quoteId;
  final int quoteServerId;
  final int? boardId;
  final int? boardServerId;
  final int? agreed;
}

/// A delete the server has yet to hear of: [route] is the server's collection (`/books`, `/annotations`...).
class PendingDeletion {
  const PendingDeletion(this.id, this.route, this.serverId);
  final int id;
  final String route;
  final int serverId;
}

class LibraryException implements Exception {
  const LibraryException(this.message);
  final String message;

  @override
  String toString() => 'LibraryException($message)';
}

/// SQLite on the phone (or in memory, in a test).
class SqliteLibraryStore implements LibraryStore {
  SqliteLibraryStore(
    this._db, {
    DateTime Function()? clock,
    this._indexed = false,
  }) : _clock = clock ?? DateTime.now;

  final Database _db;

  /// Whether the FTS5 search index exists (ADR-0061). With it a word of three letters or more is found through the
  /// index; without it, or for a shorter word, the search reads the rows with `LIKE`, as before.
  final bool _indexed;
  final DateTime Function() _clock;

  static const schemaVersion = 10;

  /// The longest a quote's text or a title may be. A pasted book is not a quote.
  static const maxText = 20000;
  static const maxTitle = 500;

  /// Opens (and creates, or upgrades) the library at [path]. Use `inMemoryDatabasePath` for a test.
  ///
  /// [singleInstance] is sqflite's: true (the default) shares one connection per path, which is right for
  /// the app and wrong for two independent in-memory libraries in one test.
  static Future<SqliteLibraryStore> open(
    String path, {
    DateTime Function()? clock,
    bool singleInstance = true,
  }) async {
    final db = await openDatabase(
      path,
      version: schemaVersion,
      singleInstance: singleInstance,
      onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
      onCreate: (db, v) async => _create(db),
      onUpgrade: (db, from, to) async {
        if (from < 2) {
          await db.execute('ALTER TABLE works ADD COLUMN synced_hash TEXT');
          await db.execute('ALTER TABLE quotes ADD COLUMN synced_hash TEXT');
        }
        if (from < 3) await _createDeletions(db);
        if (from < 8) {
          // Where in the audiobook a quote was said (ADR-0057). Empty for every quote already here.
          await db.execute(
            "ALTER TABLE quotes ADD COLUMN audio TEXT NOT NULL DEFAULT ''",
          );
        }
        if (from < 10) {
          // A standalone quote's kind and the fields only some kinds show, as one JSON column (empty for every quote
          // already here).
          await db.execute(
            "ALTER TABLE quotes ADD COLUMN kind_fields TEXT NOT NULL DEFAULT ''",
          );
        }
        if (from < 9) await _createSearchIndex(db);
        if (from < 7) {
          if (from >= 6) {
            await db.execute('ALTER TABLE boards ADD COLUMN server_id INTEGER');
            await db.execute('ALTER TABLE boards ADD COLUMN synced_hash TEXT');
            await db.execute(
              "ALTER TABLE boards ADD COLUMN server_row TEXT NOT NULL DEFAULT ''",
            );
          }
          await db.execute(
            'ALTER TABLE quotes ADD COLUMN board_synced INTEGER',
          );
        }
        if (from < 6) {
          await _createBoards(db);
          await db.execute(
            'ALTER TABLE quotes ADD COLUMN board_id INTEGER REFERENCES boards(id) ON DELETE SET NULL',
          );
        }
        if (from < 5) {
          await db.execute(
            "ALTER TABLE works ADD COLUMN details TEXT NOT NULL DEFAULT ''",
          );
        }
        if (from < 4) {
          await db.execute(
            "ALTER TABLE works ADD COLUMN cover TEXT NOT NULL DEFAULT ''",
          );
        }
      },
    );
    final indexed = (await db.rawQuery(
      "SELECT 1 FROM sqlite_master WHERE name = 'quotes_fts'",
    )).isNotEmpty;
    return SqliteLibraryStore(db, clock: clock, indexed: indexed);
  }

  /// The FTS5 index over quotes (text, translation, note, speaker) and works (title, creator). The trigram tokenizer
  /// finds a piece of a word, as the box always did, but from an index; the triggers keep it in step with the rows.
  /// If this SQLite has no FTS5 nothing is left half made and the search reads the rows instead.
  static Future<void> _createSearchIndex(Database db) async {
    const tokenizer = "tokenize='trigram remove_diacritics 1'";
    try {
      await db.execute(
        "CREATE VIRTUAL TABLE quotes_fts USING fts5(text, translation, note, speaker, content='quotes', content_rowid='id', $tokenizer)",
      );
      await db.execute(
        "CREATE VIRTUAL TABLE works_fts USING fts5(title, creator, content='works', content_rowid='id', $tokenizer)",
      );
      await db.execute('''
        CREATE TRIGGER quotes_fts_ai AFTER INSERT ON quotes BEGIN
          INSERT INTO quotes_fts(rowid, text, translation, note, speaker)
          VALUES (new.id, new.text, new.translation, new.note, new.speaker);
        END''');
      await db.execute('''
        CREATE TRIGGER quotes_fts_ad AFTER DELETE ON quotes BEGIN
          INSERT INTO quotes_fts(quotes_fts, rowid, text, translation, note, speaker)
          VALUES ('delete', old.id, old.text, old.translation, old.note, old.speaker);
        END''');
      await db.execute('''
        CREATE TRIGGER quotes_fts_au AFTER UPDATE ON quotes BEGIN
          INSERT INTO quotes_fts(quotes_fts, rowid, text, translation, note, speaker)
          VALUES ('delete', old.id, old.text, old.translation, old.note, old.speaker);
          INSERT INTO quotes_fts(rowid, text, translation, note, speaker)
          VALUES (new.id, new.text, new.translation, new.note, new.speaker);
        END''');
      await db.execute('''
        CREATE TRIGGER works_fts_ai AFTER INSERT ON works BEGIN
          INSERT INTO works_fts(rowid, title, creator) VALUES (new.id, new.title, new.creator);
        END''');
      await db.execute('''
        CREATE TRIGGER works_fts_ad AFTER DELETE ON works BEGIN
          INSERT INTO works_fts(works_fts, rowid, title, creator)
          VALUES ('delete', old.id, old.title, old.creator);
        END''');
      await db.execute('''
        CREATE TRIGGER works_fts_au AFTER UPDATE ON works BEGIN
          INSERT INTO works_fts(works_fts, rowid, title, creator)
          VALUES ('delete', old.id, old.title, old.creator);
          INSERT INTO works_fts(rowid, title, creator) VALUES (new.id, new.title, new.creator);
        END''');
      await db.execute("INSERT INTO quotes_fts(quotes_fts) VALUES ('rebuild')");
      await db.execute("INSERT INTO works_fts(works_fts) VALUES ('rebuild')");
    } on DatabaseException {
      for (final t in [
        'quotes_fts_ai',
        'quotes_fts_ad',
        'quotes_fts_au',
        'works_fts_ai',
        'works_fts_ad',
        'works_fts_au',
      ]) {
        await db.execute('DROP TRIGGER IF EXISTS $t');
      }
      for (final t in ['quotes_fts', 'works_fts']) {
        try {
          await db.execute('DROP TABLE IF EXISTS $t');
        } on DatabaseException {
          // never made: nothing to drop
        }
      }
    }
  }

  final _changes = StreamController<void>.broadcast(sync: true);

  @override
  Stream<void> get changes => _changes.stream;

  static Future<void> _createBoards(Database db) => db.execute('''
      CREATE TABLE boards (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL UNIQUE COLLATE NOCASE,
        color TEXT NOT NULL DEFAULT '',
        created_at TEXT NOT NULL,
        server_id INTEGER,
        synced_hash TEXT,
        server_row TEXT NOT NULL DEFAULT ''
      )''');

  static Future<void> _createDeletions(Database db) => db.execute('''
      CREATE TABLE deletions (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        route TEXT NOT NULL,
        server_id INTEGER NOT NULL,
        deleted_at TEXT NOT NULL
      )''');

  static Future<void> _create(Database db) async {
    await db.execute('''
      CREATE TABLE works (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        kind TEXT NOT NULL,
        title TEXT NOT NULL,
        creator TEXT NOT NULL DEFAULT '',
        year INTEGER,
        language TEXT NOT NULL DEFAULT '',
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        server_id INTEGER,
        synced_hash TEXT,
        cover TEXT NOT NULL DEFAULT '',
        details TEXT NOT NULL DEFAULT ''
      )''');
    await db.execute('''
      CREATE TABLE quotes (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        work_id INTEGER REFERENCES works(id) ON DELETE CASCADE,
        text TEXT NOT NULL,
        translation TEXT NOT NULL DEFAULT '',
        language TEXT NOT NULL DEFAULT '',
        speaker TEXT NOT NULL DEFAULT '',
        chapter TEXT NOT NULL DEFAULT '',
        location TEXT NOT NULL DEFAULT '',
        note TEXT NOT NULL DEFAULT '',
        color TEXT NOT NULL DEFAULT 'yellow',
        favorite INTEGER NOT NULL DEFAULT 0,
        noted_at TEXT NOT NULL,
        source TEXT NOT NULL DEFAULT 'manual',
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        server_id INTEGER,
        synced_hash TEXT,
        board_id INTEGER REFERENCES boards(id) ON DELETE SET NULL,
        board_synced INTEGER,
        audio TEXT NOT NULL DEFAULT '',
        kind_fields TEXT NOT NULL DEFAULT ''
      )''');
    await db.execute('CREATE INDEX quotes_work ON quotes(work_id)');
    await db.execute('CREATE INDEX quotes_noted ON quotes(noted_at)');
    await _createDeletions(db);
    await _createBoards(db);
    await db.execute(
      'CREATE TABLE tags (id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL UNIQUE COLLATE NOCASE)',
    );
    await db.execute('''
      CREATE TABLE quote_tags (
        quote_id INTEGER NOT NULL REFERENCES quotes(id) ON DELETE CASCADE,
        tag_id INTEGER NOT NULL REFERENCES tags(id) ON DELETE CASCADE,
        PRIMARY KEY (quote_id, tag_id)
      )''');
    await _createSearchIndex(db);
  }

  String _now() => _clock().toUtc().toIso8601String();

  // ---- works --------------------------------------------------------------------------------------

  Work _work(Map<String, Object?> r) => Work(
    id: r['id']! as int,
    kind: workKindOf(r['kind']),
    title: r['title']! as String,
    creator: r['creator']! as String,
    year: r['year'] as int?,
    language: r['language']! as String,
    createdAt: DateTime.parse(r['created_at']! as String),
    updatedAt: DateTime.parse(r['updated_at']! as String),
    serverId: r['server_id'] as int?,
    syncedHash: r['synced_hash'] as String?,
    cover: (r['cover'] as String?) ?? '',
    details: _details(r['details']),
  );

  static WorkDetails _details(Object? raw) {
    if (raw is! String || raw.isEmpty) return const WorkDetails();
    try {
      return WorkDetails.fromJson(jsonDecode(raw));
    } on FormatException {
      return const WorkDetails();
    }
  }

  String _title(String raw) {
    final t = raw.trim();
    if (t.isEmpty) throw const LibraryException('a work needs a title');
    if (t.length > maxTitle) {
      throw const LibraryException('that title is too long');
    }
    return t;
  }

  @override
  Future<Work> addWork(WorkDraft d) async {
    final now = _now();
    final id = await _db.insert('works', {
      'kind': d.kind.name,
      'title': _title(d.title),
      'creator': d.creator.trim(),
      'year': d.year,
      'language': d.language.trim(),
      'created_at': now,
      'updated_at': now,
    });
    _changes.add(null);
    return (await work(id))!;
  }

  @override
  Future<Work?> work(int id) async {
    final rows = await _db.query('works', where: 'id = ?', whereArgs: [id]);
    return rows.isEmpty ? null : _work(rows.single);
  }

  @override
  Future<Work> updateWork(int id, WorkDraft d) async {
    final n = await _db.update(
      'works',
      {
        'kind': d.kind.name,
        'title': _title(d.title),
        'creator': d.creator.trim(),
        'year': d.year,
        'language': d.language.trim(),
        'updated_at': _now(),
      },
      where: 'id = ?',
      whereArgs: [id],
    );
    if (n == 0) throw const LibraryException('no such work');
    _changes.add(null);
    return (await work(id))!;
  }

  @override
  Future<void> deleteWork(int id) async {
    await _db.transaction((tx) async {
      final rows = await tx.query('works', where: 'id = ?', whereArgs: [id]);
      if (rows.isNotEmpty) {
        final w = _work(rows.single);
        final realm = realmOfKind(w.kind);
        if (w.serverId != null) {
          await _note(tx, workRoute(realm), w.serverId!);
        }
        for (final q in await tx.query(
          'quotes',
          columns: ['server_id'],
          where: 'work_id = ? AND server_id IS NOT NULL',
          whereArgs: [id],
        )) {
          await _note(tx, quoteRoute(realm), q['server_id']! as int);
        }
      }
      await tx.delete('works', where: 'id = ?', whereArgs: [id]);
    });
    await _dropUnusedTags();
    _changes.add(null);
  }

  Future<void> _note(DatabaseExecutor tx, String route, int serverId) =>
      tx.insert('deletions', {
        'route': route,
        'server_id': serverId,
        'deleted_at': _now(),
      });

  @override
  Future<void> dropWork(int id) async {
    await _db.delete('works', where: 'id = ?', whereArgs: [id]);
    await _dropUnusedTags();
  }

  @override
  Future<void> dropQuote(int id) async {
    await _db.delete('quotes', where: 'id = ?', whereArgs: [id]);
    await _dropUnusedTags();
  }

  @override
  Future<List<PendingDeletion>> pendingDeletions() async => [
    for (final r in await _db.query('deletions', orderBy: 'id'))
      PendingDeletion(
        r['id']! as int,
        r['route']! as String,
        r['server_id']! as int,
      ),
  ];

  @override
  Future<void> clearDeletion(int id) async {
    await _db.delete('deletions', where: 'id = ?', whereArgs: [id]);
  }

  @override
  Future<void> unlinkWork(int id) async {
    await _db.update(
      'works',
      {'server_id': null, 'synced_hash': null},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  @override
  Future<void> unlinkQuote(int id) async {
    await _db.update(
      'quotes',
      {'server_id': null, 'synced_hash': null},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  /// A LIKE pattern that matches [raw] literally: a `%` or `_` the reader types is the character they mean.
  static String like(String raw) =>
      '%${raw.trim().replaceAll(r'\', r'\\').replaceAll('%', r'\%').replaceAll('_', r'\_')}%';

  @override
  Future<List<Work>> works({WorkKind? kind, String query = ''}) async {
    final where = <String>[];
    final args = <Object?>[];
    if (kind != null) {
      where.add('kind = ?');
      args.add(kind.name);
    }
    final rows = await _db.query(
      'works',
      where: where.isEmpty ? null : where.join(' AND '),
      whereArgs: args,
      orderBy: 'title COLLATE NOCASE, id',
    );
    final all = [for (final r in rows) _work(r)];
    // read in Dart, not SQL: the series, cast, genres and the rest sit in the work's details, not in columns
    if (query.trim().isEmpty) return all;
    return [
      for (final w in all)
        if (workMatches(w, query)) w,
    ];
  }

  // ---- quotes -------------------------------------------------------------------------------------

  static const _quoteSelect = '''
    SELECT q.*, COALESCE((SELECT group_concat(t.name, char(31)) FROM quote_tags qt JOIN tags t ON t.id = qt.tag_id WHERE qt.quote_id = q.id), '') AS tag_list
    FROM quotes q
  ''';

  Quote _quote(Map<String, Object?> r) {
    final tagList = r['tag_list']! as String;
    final tags = tagList.isEmpty
        ? <String>[]
        : (tagList.split('\x1f')
            ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase())));
    return Quote(
      id: r['id']! as int,
      workId: r['work_id'] as int?,
      text: r['text']! as String,
      translation: r['translation']! as String,
      language: r['language']! as String,
      speaker: r['speaker']! as String,
      chapter: r['chapter']! as String,
      location: r['location']! as String,
      note: r['note']! as String,
      color: r['color']! as String,
      favorite: (r['favorite']! as int) != 0,
      notedAt: DateTime.parse(r['noted_at']! as String),
      source: r['source']! as String,
      createdAt: DateTime.parse(r['created_at']! as String),
      updatedAt: DateTime.parse(r['updated_at']! as String),
      tags: tags,
      serverId: r['server_id'] as int?,
      syncedHash: r['synced_hash'] as String?,
      boardId: r['board_id'] as int?,
      audio: QuoteAudio.decode(r['audio']),
      kindFields: KindFields.decode(r['kind_fields']),
    );
  }

  String _text(String raw) {
    final t = raw.trim();
    if (t.isEmpty) throw const LibraryException('a quote needs its words');
    if (t.length > maxText) {
      throw const LibraryException('that is too long to be a quote');
    }
    return t;
  }

  List<String> _cleanTags(List<String> raw) {
    final seen = <String>{};
    final out = <String>[];
    for (final t in raw) {
      final name = t.trim();
      if (name.isEmpty || name.length > 80) continue;
      if (seen.add(name.toLowerCase())) out.add(name);
    }
    return out;
  }

  Map<String, Object?> _quoteRow(QuoteDraft d) => {
    'work_id': d.workId,
    'text': _text(d.text),
    'translation': d.translation.trim(),
    'language': d.language.trim(),
    'speaker': d.speaker.trim(),
    'chapter': d.chapter.trim(),
    'location': d.location.trim(),
    'note': d.note.trim(),
    'color': quoteColors.contains(d.color) ? d.color : 'yellow',
    'favorite': d.favorite ? 1 : 0,
    'noted_at': (d.notedAt ?? _clock()).toUtc().toIso8601String(),
    'source': d.source.trim().isEmpty ? 'manual' : d.source.trim(),
    // a quote from a work is never on a board
    'board_id': d.workId == null ? d.boardId : null,
    // A draft with no audio leaves the column as it is (ADR-0057): a screen that does not know about audio time
    // must not clear it.
    if (d.audio != null) 'audio': QuoteAudio.encode(d.audio),
    // the same rule for the kind fields: a draft that does not carry them leaves them
    if (d.kindFields != null) 'kind_fields': KindFields.encode(d.kindFields),
  };

  Future<void> _writeTags(
    DatabaseExecutor tx,
    int quoteId,
    List<String> tags,
  ) async {
    await tx.delete('quote_tags', where: 'quote_id = ?', whereArgs: [quoteId]);
    for (final name in _cleanTags(tags)) {
      await tx.rawInsert('INSERT OR IGNORE INTO tags (name) VALUES (?)', [
        name,
      ]);
      final id = Sqflite.firstIntValue(
        await tx.rawQuery('SELECT id FROM tags WHERE name = ? COLLATE NOCASE', [
          name,
        ]),
      )!;
      await tx.insert('quote_tags', {'quote_id': quoteId, 'tag_id': id});
    }
  }

  Future<void> _dropUnusedTags() => _db.execute(
    'DELETE FROM tags WHERE id NOT IN (SELECT tag_id FROM quote_tags)',
  );

  Future<void> _checkWork(DatabaseExecutor tx, int? workId) async {
    if (workId == null) return;
    final n = Sqflite.firstIntValue(
      await tx.rawQuery('SELECT COUNT(*) FROM works WHERE id = ?', [workId]),
    );
    if (n == 0) throw const LibraryException('no such work');
  }

  @override
  Future<Quote> addQuote(QuoteDraft d) async {
    final now = _now();
    final row = _quoteRow(d);
    final id = await _db.transaction((tx) async {
      await _checkWork(tx, d.workId);
      final id = await tx.insert('quotes', {
        ...row,
        'created_at': now,
        'updated_at': now,
      });
      await _writeTags(tx, id, d.tags);
      return id;
    });
    _changes.add(null);
    return (await quote(id))!;
  }

  @override
  Future<Quote?> quote(int id) async {
    final rows = await _db.rawQuery('$_quoteSelect WHERE q.id = ?', [id]);
    return rows.isEmpty ? null : _quote(rows.single);
  }

  @override
  Future<Quote> updateQuote(int id, QuoteDraft d) async {
    final row = _quoteRow(d);
    await _db.transaction((tx) async {
      await _checkWork(tx, d.workId);
      final n = await tx.update(
        'quotes',
        {...row, 'updated_at': _now()},
        where: 'id = ?',
        whereArgs: [id],
      );
      if (n == 0) throw const LibraryException('no such quote');
      await _writeTags(tx, id, d.tags);
    });
    await _dropUnusedTags();
    _changes.add(null);
    return (await quote(id))!;
  }

  @override
  Future<void> deleteQuote(int id) async {
    await _db.transaction((tx) async {
      final rows = await tx.rawQuery(
        'SELECT q.server_id AS sid, w.kind AS kind FROM quotes q LEFT JOIN works w ON w.id = q.work_id WHERE q.id = ?',
        [id],
      );
      if (rows.isNotEmpty && rows.single['sid'] != null) {
        final kind = rows.single['kind'];
        final realm = kind == null
            ? Realm.loose
            : realmOfKind(workKindOf(kind));
        await _note(tx, quoteRoute(realm), rows.single['sid']! as int);
      }
      await tx.delete('quotes', where: 'id = ?', whereArgs: [id]);
    });
    await _dropUnusedTags();
    _changes.add(null);
  }

  @override
  Future<bool> undeleteQuote(Quote gone) async {
    final sid = gone.serverId;
    if (sid == null) {
      await addQuote(gone.toDraft());
      return true;
    }
    final w = gone.workId == null ? null : await work(gone.workId!);
    final route = quoteRoute(w == null ? Realm.loose : realmOfKind(w.kind));
    final pending = await _db.query(
      'deletions',
      where: 'route = ? AND server_id = ?',
      whereArgs: [route, sid],
    );
    if (pending.isEmpty) {
      await addQuote(gone.toDraft());
      return false;
    }
    await _db.transaction((tx) async {
      await _checkWork(tx, gone.workId);
      await tx.delete(
        'deletions',
        where: 'route = ? AND server_id = ?',
        whereArgs: [route, sid],
      );
      await tx.insert('quotes', {
        ..._quoteRow(gone.toDraft()),
        'id': gone.id,
        'server_id': sid,
        'synced_hash': gone.syncedHash,
        'created_at': gone.createdAt.toUtc().toIso8601String(),
        'updated_at': _now(),
      });
      await _writeTags(tx, gone.id, gone.tags);
    });
    _changes.add(null);
    return true;
  }

  @override
  Future<void> setFavorite(int id, bool favorite) async {
    await _db.update(
      'quotes',
      {'favorite': favorite ? 1 : 0, 'updated_at': _now()},
      where: 'id = ?',
      whereArgs: [id],
    );
    _changes.add(null);
  }

  @override
  Future<List<Quote>> quotes({
    int? workId,
    String query = '',
    bool favouritesOnly = false,
    String? tag,
    int? boardId,
    bool unfiled = false,
    bool standalone = false,
    int limit = 200,
    int offset = 0,
  }) async {
    final where = <String>[];
    final args = <Object?>[];
    if (workId != null) {
      where.add('q.work_id = ?');
      args.add(workId);
    }
    if (standalone) where.add('q.work_id IS NULL');
    if (favouritesOnly) where.add('q.favorite = 1');
    if (boardId != null) {
      where.add('q.board_id = ?');
      args.add(boardId);
    }
    if (unfiled) where.add('q.board_id IS NULL');
    if (tag != null && tag.trim().isNotEmpty) {
      where.add(
        'q.id IN (SELECT qt.quote_id FROM quote_tags qt JOIN tags t ON t.id = qt.tag_id WHERE t.name = ? COLLATE NOCASE)',
      );
      args.add(tag.trim());
    }
    // every word (or quoted phrase) must be found, each in any one of the quote's fields
    final ranked = <String>[];
    for (final term in searchTerms(query)) {
      final p = like(term.text);
      if (_indexed && term.text.runes.length >= 3) {
        // from the index: a piece of a word, in the quote's own words, or in its work's title or maker
        final m = '"${term.text.replaceAll('"', '""')}"';
        where.add(
          r"""(q.id IN (SELECT rowid FROM quotes_fts WHERE quotes_fts MATCH ?)
            OR q.work_id IN (SELECT rowid FROM works_fts WHERE works_fts MATCH ?)
            OR q.id IN (SELECT qt.quote_id FROM quote_tags qt JOIN tags t ON t.id = qt.tag_id WHERE t.name LIKE ? ESCAPE '\'))""",
        );
        args.addAll([m, m, p]);
        ranked.add(m);
        continue;
      }
      where.add(
        r"""(q.text LIKE ? ESCAPE '\' OR q.translation LIKE ? ESCAPE '\' OR q.note LIKE ? ESCAPE '\' OR q.speaker LIKE ? ESCAPE '\'
          OR q.work_id IN (SELECT w.id FROM works w WHERE w.title LIKE ? ESCAPE '\' OR w.creator LIKE ? ESCAPE '\')
          OR q.id IN (SELECT qt.quote_id FROM quote_tags qt JOIN tags t ON t.id = qt.tag_id WHERE t.name LIKE ? ESCAPE '\'))""",
      );
      args.addAll([p, p, p, p, p, p, p]);
    }
    // best match first when the words came from the index: bm25 over the quote's own words (lower is better), the
    // quotes found only through their work or tag after those, and date order within a tie. No words, date order.
    const rank =
        '(SELECT bm25(quotes_fts) FROM quotes_fts WHERE quotes_fts MATCH ? AND rowid = q.id)';
    final order = ranked.isEmpty
        ? 'q.noted_at DESC, q.id DESC'
        : '($rank IS NULL), $rank, q.noted_at DESC, q.id DESC';
    final match = ranked.join(' ');
    final rows = await _db.rawQuery(
      '$_quoteSelect ${where.isEmpty ? '' : 'WHERE ${where.join(' AND ')}'} ORDER BY $order LIMIT ? OFFSET ?',
      [
        ...args,
        if (ranked.isNotEmpty) ...[match, match],
        limit,
        offset,
      ],
    );
    return [for (final r in rows) _quote(r)];
  }

  @override
  Future<List<String>> tags() async {
    final rows = await _db.rawQuery(
      'SELECT name FROM tags ORDER BY name COLLATE NOCASE',
    );
    return [for (final r in rows) r['name']! as String];
  }

  @override
  Future<Map<int, int>> quoteCounts() async => {
    for (final r in await _db.rawQuery(
      'SELECT work_id, COUNT(*) AS n FROM quotes WHERE work_id IS NOT NULL GROUP BY work_id',
    ))
      r['work_id'] as int: r['n'] as int,
  };

  @override
  Future<LibraryCounts> counts() async {
    Future<int> n(String sql) async =>
        Sqflite.firstIntValue(await _db.rawQuery(sql)) ?? 0;
    return LibraryCounts(
      works: await n('SELECT COUNT(*) FROM works'),
      quotes: await n('SELECT COUNT(*) FROM quotes'),
      favourites: await n('SELECT COUNT(*) FROM quotes WHERE favorite = 1'),
      tags: await n('SELECT COUNT(*) FROM tags'),
    );
  }

  @override
  Future<List<Work>> unsyncedWorks() async {
    final rows = await _db.query(
      'works',
      where: 'server_id IS NULL',
      orderBy: 'id',
    );
    return [for (final r in rows) _work(r)];
  }

  @override
  Future<List<Quote>> unsyncedQuotes() async {
    final rows = await _db.rawQuery(
      '$_quoteSelect WHERE q.server_id IS NULL ORDER BY q.id',
    );
    return [for (final r in rows) _quote(r)];
  }

  @override
  Future<void> setWorkServerId(int id, int serverId) async {
    await _db.update(
      'works',
      {'server_id': serverId},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  @override
  Future<void> setQuoteServerId(int id, int serverId) async {
    await _db.update(
      'quotes',
      {'server_id': serverId},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  @override
  Future<List<Board>> boards() async => [
    for (final r in await _db.rawQuery(
      'SELECT b.id, b.name, b.color, b.server_id, b.synced_hash, b.server_row, (SELECT COUNT(*) FROM quotes q WHERE q.board_id = b.id) AS n FROM boards b ORDER BY b.name COLLATE NOCASE',
    ))
      Board(
        id: r['id']! as int,
        name: r['name']! as String,
        color: r['color']! as String,
        quotes: r['n']! as int,
        serverId: r['server_id'] as int?,
        syncedHash: r['synced_hash'] as String?,
        serverRow: _row(r['server_row']),
      ),
  ];

  static Map<String, Object?> _row(Object? raw) {
    if (raw is String && raw.isNotEmpty) {
      try {
        final d = jsonDecode(raw);
        if (d is Map) return Map<String, Object?>.from(d);
      } on FormatException {
        // an unreadable row is the same as none: the next sync writes it again
      }
    }
    return const {};
  }

  @override
  Future<void> linkBoard(int id, int serverId, String hash, Map row) async {
    await _db.update(
      'boards',
      {
        'server_id': serverId,
        'synced_hash': hash,
        'server_row': jsonEncode(row),
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  @override
  Future<Board> adoptBoard(
    String name,
    String color,
    int serverId,
    String hash,
    Map row,
  ) async {
    final c = quoteColors.contains(color) ? color : '';
    final id = await _db.insert('boards', {
      'name': name,
      'color': c,
      'created_at': _now(),
      'server_id': serverId,
      'synced_hash': hash,
      'server_row': jsonEncode(row),
    });
    return Board(
      id: id,
      name: name,
      color: c,
      serverId: serverId,
      syncedHash: hash,
      serverRow: Map<String, Object?>.from(row),
    );
  }

  @override
  Future<void> applyBoard(
    int id,
    String name,
    String color,
    String hash,
    Map row,
  ) async {
    await _db.update(
      'boards',
      {
        'name': name,
        'color': quoteColors.contains(color) ? color : '',
        'synced_hash': hash,
        'server_row': jsonEncode(row),
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  @override
  Future<void> dropBoard(int id) async {
    await _db.delete('boards', where: 'id = ?', whereArgs: [id]);
  }

  @override
  Future<void> unlinkBoard(int id) async {
    await _db.update(
      'boards',
      {'server_id': null, 'synced_hash': null, 'server_row': ''},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  @override
  Future<List<Filing>> filings() async => [
    for (final r in await _db.rawQuery(
      'SELECT q.id, q.server_id, q.board_id, q.board_synced, b.server_id AS bsid '
      'FROM quotes q LEFT JOIN boards b ON b.id = q.board_id '
      'WHERE q.work_id IS NULL AND q.server_id IS NOT NULL',
    ))
      Filing(
        quoteId: r['id']! as int,
        quoteServerId: r['server_id']! as int,
        boardId: r['board_id'] as int?,
        boardServerId: r['bsid'] as int?,
        agreed: r['board_synced'] as int?,
      ),
  ];

  @override
  Future<void> setQuoteBoard(int quoteId, int? boardId) async {
    await _db.update(
      'quotes',
      {'board_id': boardId},
      where: 'id = ?',
      whereArgs: [quoteId],
    );
  }

  @override
  Future<void> markQuoteFiled(int quoteId, int? serverBoard) async {
    await _db.update(
      'quotes',
      {'board_synced': serverBoard},
      where: 'id = ?',
      whereArgs: [quoteId],
    );
  }

  String _boardName(String raw) {
    final n = raw.trim();
    if (n.isEmpty) throw const LibraryException('a board needs a name');
    if (n.length > 80) throw const LibraryException('that name is too long');
    return n;
  }

  @override
  Future<Board> addBoard(String name, {String color = ''}) async {
    final n = _boardName(name);
    try {
      final id = await _db.insert('boards', {
        'name': n,
        'color': quoteColors.contains(color) ? color : '',
        'created_at': _now(),
      });
      _changes.add(null);
      return Board(
        id: id,
        name: n,
        color: quoteColors.contains(color) ? color : '',
      );
    } on DatabaseException {
      throw const LibraryException('a board with that name already exists');
    }
  }

  @override
  Future<void> renameBoard(int id, String name) async {
    try {
      final n = await _db.update(
        'boards',
        {'name': _boardName(name)},
        where: 'id = ?',
        whereArgs: [id],
      );
      if (n == 0) throw const LibraryException('no such board');
      _changes.add(null);
    } on DatabaseException {
      throw const LibraryException('a board with that name already exists');
    }
  }

  @override
  Future<void> recolourBoard(int id, String color) async {
    await _db.update(
      'boards',
      {'color': quoteColors.contains(color) ? color : ''},
      where: 'id = ?',
      whereArgs: [id],
    );
    _changes.add(null);
  }

  @override
  Future<void> deleteBoard(int id) async {
    await _db.transaction((tx) async {
      final r = await tx.query(
        'boards',
        columns: ['server_id'],
        where: 'id = ?',
        whereArgs: [id],
      );
      final sid = r.isEmpty ? null : r.first['server_id'] as int?;
      if (sid != null) await _note(tx, '/boards', sid);
      await tx.delete('boards', where: 'id = ?', whereArgs: [id]);
    });
    _changes.add(null);
  }

  @override
  Future<void> setWorkDetails(int id, WorkDetails details) async {
    // what the server says never carries the phone's rating, so the one kept stays
    final kept = await _ratingOf(id);
    final next = details.copyWith(rating: kept);
    await _db.update(
      'works',
      {'details': next.isEmpty ? '' : jsonEncode(next.toJson())},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<int> _ratingOf(int id) async {
    final rows = await _db.query(
      'works',
      columns: ['details'],
      where: 'id = ?',
      whereArgs: [id],
    );
    return rows.isEmpty ? 0 : _details(rows.first['details']).rating;
  }

  @override
  Future<void> setWorkRating(int id, int halves) async {
    final rows = await _db.query(
      'works',
      columns: ['details'],
      where: 'id = ?',
      whereArgs: [id],
    );
    if (rows.isEmpty) return;
    final next = _details(rows.first['details'])
        .copyWith(rating: halves.clamp(0, 10));
    await _db.update(
      'works',
      {'details': next.isEmpty ? '' : jsonEncode(next.toJson())},
      where: 'id = ?',
      whereArgs: [id],
    );
    _changes.add(null);
  }

  @override
  Future<void> setWorkCover(int id, String name) async {
    await _db.update(
      'works',
      {'cover': name},
      where: 'id = ?',
      whereArgs: [id],
    );
    // Many covers can arrive in a row (a mirror fetching a library's): the screens are told once, shortly after the
    // last. A debounce, not a retry.
    _coverChanged?.cancel();
    _coverChanged = Timer(const Duration(milliseconds: 400), () {
      _coverChanged = null;
      _changes.add(null);
    });
  }

  Timer? _coverChanged;

  @override
  Future<void> markWorkSynced(int id, String hash) async {
    await _db.update(
      'works',
      {'synced_hash': hash},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  @override
  Future<void> setQuoteAudio(int id, QuoteAudio audio) async {
    await _db.update(
      'quotes',
      {'audio': QuoteAudio.encode(audio)},
      where: 'id = ?',
      whereArgs: [id],
    );
    // no change announced: the sync calls this, and an announcement would start another run
  }

  @override
  Future<void> markQuoteSynced(int id, String hash) async {
    await _db.update(
      'quotes',
      {'synced_hash': hash},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  @override
  Future<Work> adoptWork(WorkDraft d, int serverId, String hash) async {
    final now = _now();
    final id = await _db.insert('works', {
      'kind': d.kind.name,
      'title': _title(d.title),
      'creator': d.creator.trim(),
      'year': d.year,
      'language': d.language.trim(),
      'created_at': now,
      'updated_at': now,
      'server_id': serverId,
      'synced_hash': hash,
    });
    return (await work(id))!;
  }

  @override
  Future<Quote> adoptQuote(QuoteDraft d, int serverId, String hash) async {
    final now = _now();
    final row = _quoteRow(d);
    final id = await _db.transaction((tx) async {
      await _checkWork(tx, d.workId);
      final id = await tx.insert('quotes', {
        ...row,
        'created_at': now,
        'updated_at': now,
        'server_id': serverId,
        'synced_hash': hash,
      });
      await _writeTags(tx, id, d.tags);
      return id;
    });
    return (await quote(id))!;
  }

  // ---- everything, for backup and export -------------------------------------------------------------

  @override
  Future<Map<String, Object?>> exportAll() async {
    final ws = await works();
    final qs = await quotes(limit: 1 << 30);
    return {
      'version': schemaVersion,
      'works': [for (final w in ws) w.toJson()],
      'boards': [for (final b in await boards()) b.toJson()],
      'quotes': [for (final q in qs.reversed) q.toJson()],
    };
  }

  /// Throws [LibraryException] unless [data] is a library [replaceAll] could write. Nothing is changed.
  static void validate(Map<String, Object?> data) {
    final works = data['works'];
    final quotes = data['quotes'];
    if (works is! List || quotes is! List) {
      throw const LibraryException('not a library');
    }
    final version = data['version'];
    if (version is! int || version > schemaVersion) {
      throw const LibraryException('a library from a newer version of the app');
    }
    final workIds = <int>{};
    for (final w in works) {
      if (w is! Map ||
          w['id'] is! int ||
          w['title'] is! String ||
          (w['title'] as String).trim().isEmpty) {
        throw const LibraryException('a work in the file is damaged');
      }
      workIds.add(w['id'] as int);
    }
    for (final q in quotes) {
      if (q is! Map ||
          q['id'] is! int ||
          q['text'] is! String ||
          (q['text'] as String).trim().isEmpty) {
        throw const LibraryException('a quote in the file is damaged');
      }
      final wid = q['work_id'];
      if (wid != null && (wid is! int || !workIds.contains(wid))) {
        throw const LibraryException(
          'a quote points at a work that is not in the file',
        );
      }
    }
  }

  @override
  Future<void> replaceAll(Map<String, Object?> data) async {
    // Validate every row before anything is cleared, so a damaged file changes nothing.
    validate(data);
    final works = data['works']! as List;
    final quotes = data['quotes']! as List;
    await _db.transaction((tx) async {
      await tx.delete('quote_tags');
      await tx.delete('quotes');
      await tx.delete('works');
      await tx.delete('boards');
      await tx.delete('tags');
      final boardIds = <int>{};
      for (final b
          in data['boards'] is List ? data['boards']! as List : const []) {
        if (b is! Map || b['id'] is! int || b['name'] is! String) continue;
        if ((b['name'] as String).trim().isEmpty) continue;
        try {
          await tx.insert('boards', {
            'id': b['id'],
            'name': (b['name'] as String).trim(),
            'color': quoteColors.contains(b['color']) ? b['color'] : '',
            'created_at': _now(),
          });
          boardIds.add(b['id'] as int);
        } on DatabaseException {
          // a second board of the same name in the file is left out
        }
      }
      for (final w in works) {
        final m = w as Map;
        await tx.insert('works', {
          'id': m['id'],
          'kind': workKindOf(m['kind']).name,
          'title': (m['title'] as String).trim(),
          'creator': _str(m['creator']),
          'year': m['year'] is int ? m['year'] : null,
          'language': _str(m['language']),
          'created_at': _time(m['created_at']),
          'updated_at': _time(m['updated_at']),
          'server_id': m['server_id'] is int ? m['server_id'] : null,
          'synced_hash': m['synced_hash'] is String ? m['synced_hash'] : null,
          'cover': m['cover'] is String ? m['cover'] : '',
          'details': m['details'] is Map
              ? jsonEncode(WorkDetails.fromJson(m['details']).toJson())
              : '',
        });
      }
      for (final q in quotes) {
        final m = q as Map;
        await tx.insert('quotes', {
          'id': m['id'],
          'work_id': m['work_id'],
          'text': (m['text'] as String).trim(),
          'translation': _str(m['translation']),
          'language': _str(m['language']),
          'speaker': _str(m['speaker']),
          'chapter': _str(m['chapter']),
          'location': _str(m['location']),
          'note': _str(m['note']),
          'color': quoteColors.contains(m['color']) ? m['color'] : 'yellow',
          'favorite': m['favorite'] == true ? 1 : 0,
          'noted_at': _time(m['noted_at']),
          'source': _str(m['source']).isEmpty ? 'manual' : _str(m['source']),
          'created_at': _time(m['created_at']),
          'updated_at': _time(m['updated_at']),
          'server_id': m['server_id'] is int ? m['server_id'] : null,
          'synced_hash': m['synced_hash'] is String ? m['synced_hash'] : null,
          'board_id': m['work_id'] == null && boardIds.contains(m['board_id'])
              ? m['board_id']
              : null,
          'audio': QuoteAudio.encode(QuoteAudio.fromJson(m['audio'])),
          'kind_fields': m['kind_fields'] is Map
              ? KindFields.encode(
                  KindFields.fromServer(m['kind_fields'] as Map),
                )
              : '',
        });
        final tags = m['tags'];
        await _writeTags(
          tx,
          m['id'] as int,
          tags is List
              ? [
                  for (final t in tags)
                    if (t is String) t,
                ]
              : const [],
        );
      }
    });
  }

  String _str(Object? v) => v is String ? v.trim() : '';

  String _time(Object? v) =>
      (v is String ? DateTime.tryParse(v) : null)?.toUtc().toIso8601String() ??
      _now();

  Future<void> close() async {
    await _changes.close();
    await _db.close();
  }
}
