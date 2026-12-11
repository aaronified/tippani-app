/// The words a reader saved from the dictionary: language, word, a note of their own, the book they came from and a copy of
/// the entry as it was, so a word opens with no connection (Tippani ADR-0094). Modelled on Lexodle's saved words. Kept on this
/// phone and mirrored to the server, so a word saved on the web is here and the other way round.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../api/api_client.dart';
import 'entry.dart';

class SavedWord {
  SavedWord({
    required this.language,
    required this.word,
    required this.savedAt,
    this.note = '',
    this.entry,
    this.workId,
    this.serverId,
    this.workTitle = '',
  });

  final String language;
  final String word;
  final DateTime savedAt;
  String note;
  DictEntry? entry;

  /// The work it was saved from, on this phone, and the server's id for the saved word once it has one.
  int? workId;
  int? serverId;
  String workTitle;

  /// What identifies it: the same word in two languages is two saved words.
  String get key => '$language|${word.toLowerCase()}';

  String get firstMeaning => entry?.firstMeaning ?? '';

  Map<String, Object?> toJson() => {
    'l': language,
    'w': word,
    'd': savedAt.toUtc().toIso8601String(),
    if (note.isNotEmpty) 'n': note,
    if (entry != null) 'e': entry!.toJson(),
    'work': ?workId,
    'sid': ?serverId,
    if (workTitle.isNotEmpty) 'wt': workTitle,
  };

  static SavedWord? fromJson(Object? j) {
    if (j is! Map) return null;
    final l = j['l'], w = j['w'], d = j['d'];
    if (l is! String || w is! String || w.isEmpty || d is! String) return null;
    final at = DateTime.tryParse(d);
    if (at == null) return null;
    return SavedWord(
      language: l,
      word: w,
      savedAt: at,
      note: j['n'] is String ? j['n'] as String : '',
      entry: DictEntry.fromJson(j['e']),
      workId: j['work'] is num ? (j['work'] as num).toInt() : null,
      serverId: j['sid'] is num ? (j['sid'] as num).toInt() : null,
      workTitle: j['wt'] is String ? j['wt'] as String : '',
    );
  }
}

/// What the server side of saved words answers to; a test stands in for it.
abstract class SavedWordsRemote {
  /// Every saved word the server holds, as the server sends them.
  Future<List<Map<String, Object?>>> list();

  /// Saves a word (upsert by language and word) and returns the server's row.
  Future<Map<String, Object?>> put(SavedWord w);

  Future<void> setNote(int id, String note);
  Future<void> delete(int id);
}

class SavedWords extends ChangeNotifier {
  SavedWords({required this.file, this.remote});

  final Future<File> Function() file;

  /// The server, or null when the phone is not paired.
  final SavedWordsRemote? Function()? remote;

  /// The app's one list, set up by the harness.
  static SavedWords? instance;

  List<SavedWord> words = const [];
  bool _loaded = false;
  Object? lastError;

  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final f = await file();
      if (await f.exists()) {
        final j = jsonDecode(await f.readAsString());
        if (j is List) {
          words = [
            for (final e in j)
              if (SavedWord.fromJson(e) != null) SavedWord.fromJson(e)!,
          ];
          _sort();
        }
      }
    } on Object {
      words = const [];
    }
    notifyListeners();
  }

  void _sort() =>
      words = [...words]..sort((a, b) => b.savedAt.compareTo(a.savedAt));

  Future<void> _write() async {
    final f = await file();
    await f.parent.create(recursive: true);
    await f.writeAsString(jsonEncode([for (final w in words) w.toJson()]));
  }

  SavedWord? find(String language, String word) {
    final key = '$language|${word.toLowerCase()}';
    for (final w in words) {
      if (w.key == key) return w;
    }
    return null;
  }

  bool isSaved(String language, String word) => find(language, word) != null;

  /// Saves a word (or finds it already saved) with the entry the reader was looking at.
  Future<SavedWord> save(
    String language,
    String word, {
    DictEntry? entry,
    int? workId,
    String workTitle = '',
  }) async {
    await load();
    final have = find(language, word);
    if (have != null) return have;
    final w = SavedWord(
      language: language,
      word: word,
      savedAt: DateTime.now(),
      entry: entry,
      workId: workId,
      workTitle: workTitle,
    );
    words = [w, ...words];
    await _write();
    notifyListeners();
    unawaited(_push(w));
    return w;
  }

  Future<void> _push(SavedWord w) async {
    final r = remote?.call();
    if (r == null) return;
    try {
      final row = await r.put(w);
      final id = row['id'];
      if (id is num) {
        w.serverId = id.toInt();
        await _write();
      }
    } on Object catch (e) {
      lastError = e;
    }
  }

  Future<void> setNote(SavedWord w, String note) async {
    w.note = note;
    await _write();
    notifyListeners();
    final r = remote?.call();
    final id = w.serverId;
    if (r != null && id != null) {
      try {
        await r.setNote(id, note);
      } on Object catch (e) {
        lastError = e;
      }
    }
  }

  Future<void> remove(SavedWord w) async {
    words = [
      for (final o in words)
        if (o != w) o,
    ];
    await _write();
    notifyListeners();
    final r = remote?.call();
    final id = w.serverId;
    if (r != null && id != null) {
      try {
        await r.delete(id);
      } on Object catch (e) {
        lastError = e;
      }
    }
  }

  /// Takes the server's list in: words only the server has are kept here, words only this phone has are sent up. A word on both
  /// keeps the note that was written last (the server's, when its `updated_at` is later).
  Future<void> sync() async {
    await load();
    final r = remote?.call();
    if (r == null) return;
    try {
      final rows = await r.list();
      // a word the server no longer lists was removed on the web or another phone
      final listed = {
        for (final row in rows)
          if (row['id'] is num) (row['id'] as num).toInt(),
      };
      words = [
        for (final w in words)
          if (w.serverId == null || listed.contains(w.serverId)) w,
      ];
      for (final row in rows) {
        final l = row['language'], w = row['word'], id = row['id'];
        if (l is! String || w is! String || id is! num) continue;
        final have = find(l, w);
        final entry = _entryOf(row['entry']);
        if (have == null) {
          words = [
            ...words,
            SavedWord(
              language: l,
              word: w,
              savedAt:
                  DateTime.tryParse('${row['created_at']}') ?? DateTime.now(),
              note: row['note'] is String ? row['note'] as String : '',
              entry: entry,
              serverId: id.toInt(),
              workId: null,
            ),
          ];
        } else {
          have.serverId = id.toInt();
          if (row['note'] is String &&
              (row['note'] as String).isNotEmpty &&
              have.note.isEmpty) {
            have.note = row['note'] as String;
          }
          have.entry ??= entry;
        }
      }
      _sort();
      for (final w in words.where((w) => w.serverId == null)) {
        await _push(w);
      }
      await _write();
      lastError = null;
      notifyListeners();
    } on Object catch (e) {
      lastError = e;
    }
  }

  static DictEntry? _entryOf(Object? v) {
    if (v is Map) return DictEntry.fromJson(v);
    if (v is String && v.isNotEmpty) {
      try {
        return DictEntry.fromJson(jsonDecode(v));
      } on Object {
        return null;
      }
    }
    return null;
  }
}

/// The server's saved words (`/saved-words`, API revision 27 and feature `saved-words`); on a server without it every call
/// fails and the words stay on the phone until it has.
class ServerSavedWords implements SavedWordsRemote {
  const ServerSavedWords(this.api);

  final ApiClient? Function() api;

  ApiClient get _c => api() ?? (throw StateError('not connected'));

  @override
  Future<List<Map<String, Object?>>> list() async {
    final j = await _c.getJson('/saved-words');
    final rows = j is Map ? j['saved_words'] : null;
    return [
      if (rows is List)
        for (final r in rows)
          if (r is Map) r.cast<String, Object?>(),
    ];
  }

  @override
  Future<Map<String, Object?>> put(SavedWord w) async {
    final j = await _c.postJson('/saved-words', {
      'language': w.language,
      'word': w.word,
      if (w.note.isNotEmpty) 'note': w.note,
      if (w.entry != null) 'entry': jsonEncode(w.entry!.toJson()),
      'work_id': ?w.workId,
    });
    return j is Map ? j.cast<String, Object?>() : const {};
  }

  @override
  Future<void> setNote(int id, String note) async {
    await _c.patchJson('/saved-words/$id', {'note': note});
  }

  @override
  Future<void> delete(int id) async {
    await _c.delete('/saved-words/$id');
  }
}
