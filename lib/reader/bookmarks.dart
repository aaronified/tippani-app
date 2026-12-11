/// A reader's bookmarks: a place in a book, with a name they may change, kept on this phone and mirrored to the server
/// (Tippani ADR-0096; the server half is ADR-0970, `/bookmarks`).
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../api/api_client.dart';

class Bookmark {
  Bookmark({
    required this.workId,
    required this.location,
    required this.fraction,
    this.label = '',
    this.chapter = '',
    this.serverId,
  });

  final int workId;

  /// Where it is in the edition (an EPUB CFI), which is what the server keys it on.
  final String location;
  final double fraction;
  String label;
  final String chapter;
  int? serverId;

  /// What a list shows: the name the reader gave it, else the chapter.
  String get title => label.isNotEmpty ? label : chapter;

  Map<String, Object?> toJson() => {
    'w': workId,
    'l': location,
    'f': fraction,
    if (label.isNotEmpty) 'n': label,
    if (chapter.isNotEmpty) 'c': chapter,
    'sid': ?serverId,
  };

  static Bookmark? fromJson(Object? j) {
    if (j is! Map || j['w'] is! num || j['l'] is! String) return null;
    return Bookmark(
      workId: (j['w'] as num).toInt(),
      location: j['l'] as String,
      fraction: (j['f'] as num?)?.toDouble() ?? 0,
      label: j['n'] as String? ?? '',
      chapter: j['c'] as String? ?? '',
      serverId: (j['sid'] as num?)?.toInt(),
    );
  }
}

abstract class BookmarksRemote {
  Future<List<Map<String, Object?>>> list(int workId);
  Future<Map<String, Object?>> put(Bookmark b);
  Future<void> rename(int id, String label);
  Future<void> delete(int id);
}

class ServerBookmarks implements BookmarksRemote {
  const ServerBookmarks(this.api);

  final ApiClient? Function() api;

  ApiClient get _c => api() ?? (throw StateError('not connected'));

  @override
  Future<List<Map<String, Object?>>> list(int workId) async {
    final j = await _c.getJson('/bookmarks?work_id=$workId');
    final rows = j is Map ? j['bookmarks'] : null;
    return [
      if (rows is List)
        for (final r in rows)
          if (r is Map) r.cast<String, Object?>(),
    ];
  }

  @override
  Future<Map<String, Object?>> put(Bookmark b) async {
    final j = await _c.postJson('/bookmarks', {
      'work_id': b.workId,
      'location': b.location,
      if (b.label.isNotEmpty) 'label': b.label,
      if (b.chapter.isNotEmpty) 'chapter': b.chapter,
      'fraction': b.fraction,
    });
    return j is Map ? j.cast<String, Object?>() : const {};
  }

  @override
  Future<void> rename(int id, String label) async {
    await _c.patchJson('/bookmarks/$id', {'label': label});
  }

  @override
  Future<void> delete(int id) async {
    await _c.delete('/bookmarks/$id');
  }
}

class Bookmarks extends ChangeNotifier {
  Bookmarks({required this.file, this.remote});

  final Future<File> Function() file;
  final BookmarksRemote? Function()? remote;

  /// The app's one store, set by the harness.
  static Bookmarks? instance;

  List<Bookmark> all = const [];
  bool _loaded = false;

  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final f = await file();
      if (await f.exists()) {
        final j = jsonDecode(await f.readAsString());
        if (j is List) {
          all = [
            for (final e in j)
              if (Bookmark.fromJson(e) != null) Bookmark.fromJson(e)!,
          ];
        }
      }
    } on Object {
      all = const [];
    }
  }

  Future<void> _write() async => (await file()).writeAsString(
    jsonEncode([for (final b in all) b.toJson()]),
  );

  /// The bookmarks of one book, in reading order.
  List<Bookmark> of(int workId) =>
      all.where((b) => b.workId == workId).toList()
        ..sort((a, b) => a.fraction.compareTo(b.fraction));

  /// The bookmark on the page at [fraction] ([cfi]), if there is one: the same place, or within [reach] of it, since a page
  /// reflows with the font and the same words no longer begin at the same address.
  Bookmark? at(int workId, String cfi, double fraction, {double reach = 0}) {
    for (final b in all) {
      if (b.workId != workId) continue;
      if (b.location == cfi || (b.fraction - fraction).abs() < reach) return b;
    }
    return null;
  }

  Future<Bookmark> add(
    int workId,
    String cfi,
    double fraction, {
    String chapter = '',
  }) async {
    await load();
    final b = Bookmark(
      workId: workId,
      location: cfi,
      fraction: fraction,
      chapter: chapter,
    );
    all = [...all, b];
    await _write();
    notifyListeners();
    final r = remote?.call();
    if (r != null) {
      try {
        final id = (await r.put(b))['id'];
        if (id is num) {
          b.serverId = id.toInt();
          await _write();
        }
      } on Object {
        // kept on the phone; sync() sends it when the server is reachable
      }
    }
    return b;
  }

  Future<void> rename(Bookmark b, String label) async {
    b.label = label;
    await _write();
    notifyListeners();
    final r = remote?.call(), id = b.serverId;
    if (r != null && id != null) {
      try {
        await r.rename(id, label);
      } on Object {
        // the name is kept here
      }
    }
  }

  Future<void> remove(Bookmark b) async {
    all = [
      for (final o in all)
        if (o != b) o,
    ];
    await _write();
    notifyListeners();
    final r = remote?.call(), id = b.serverId;
    if (r != null && id != null) {
      try {
        await r.delete(id);
      } on Object {
        // gone here; the server's copy is dropped the next time it is told
      }
    }
  }

  /// Brings one book's bookmarks level with the server's: those only the server has come here, those only this phone has go up,
  /// and one the server no longer lists was removed elsewhere.
  Future<void> sync(int workId) async {
    await load();
    final r = remote?.call();
    if (r == null) return;
    try {
      final rows = await r.list(workId);
      final listed = <int>{};
      for (final row in rows) {
        final id = row['id'], loc = row['location'];
        if (id is! num || loc is! String) continue;
        listed.add(id.toInt());
        final have = all
            .where((b) => b.workId == workId && b.location == loc)
            .firstOrNull;
        if (have != null) {
          have.serverId = id.toInt();
          if (row['label'] is String && have.label.isEmpty) {
            have.label = row['label'] as String;
          }
        } else {
          all = [
            ...all,
            Bookmark(
              workId: workId,
              location: loc,
              fraction: (row['fraction'] as num?)?.toDouble() ?? 0,
              label: row['label'] as String? ?? '',
              chapter: row['chapter'] as String? ?? '',
              serverId: id.toInt(),
            ),
          ];
        }
      }
      all = [
        for (final b in all)
          if (b.workId != workId ||
              b.serverId == null ||
              listed.contains(b.serverId))
            b,
      ];
      for (final b in all.where(
        (b) => b.workId == workId && b.serverId == null,
      )) {
        final id = (await r.put(b))['id'];
        if (id is num) b.serverId = id.toInt();
      }
      await _write();
      notifyListeners();
    } on Object {
      // offline or an old server: the phone's own bookmarks stand
    }
  }
}
