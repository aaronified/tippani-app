/// Audiobookshelf bookmark moves that did not finish, kept to be tried again (ADR-0057).
///
/// Sending a portion moves the bookmark made at the press to the portion's start: the new one is made first and the
/// old one deleted after, so a failure leaves two bookmarks and never none. A move that failed is kept here with the
/// step it had reached, and tried again quietly when the next pipeline run starts or when the network returns. Nothing
/// on the screen waits for it.
library;

import 'dart:convert';

import '../../settings/settings_store.dart';

class PendingMove {
  const PendingMove({
    required this.uuid,
    required this.itemId,
    required this.from,
    required this.to,
    required this.end,
    required this.title,
    required this.at,
    this.created = false,
  });

  /// The bookmark row on the phone that the press made.
  final String uuid;
  final String itemId;

  /// Whole seconds: where the press put the bookmark, and where the portion starts.
  final int from, to;

  /// Where the portion ends, so the native row can be told the move is done.
  final double end;

  /// The new bookmark's title (the first words of the portion).
  final String title;
  final DateTime at;

  /// The new bookmark is made; only the old one is left to delete.
  final bool created;

  PendingMove madeNew() => PendingMove(
    uuid: uuid,
    itemId: itemId,
    from: from,
    to: to,
    end: end,
    title: title,
    at: at,
    created: true,
  );

  Map<String, Object?> toJson() => {
    'uuid': uuid,
    'item': itemId,
    'from': from,
    'to': to,
    'end': end,
    'title': title,
    'at': at.toUtc().toIso8601String(),
    'created': created,
  };

  static PendingMove? fromJson(Object? j) {
    if (j is! Map) return null;
    final at = j['at'] is String ? DateTime.tryParse(j['at'] as String) : null;
    if (j['uuid'] is! String ||
        j['item'] is! String ||
        j['from'] is! num ||
        j['to'] is! num ||
        at == null) {
      return null;
    }
    return PendingMove(
      uuid: j['uuid'] as String,
      itemId: j['item'] as String,
      from: (j['from'] as num).toInt(),
      to: (j['to'] as num).toInt(),
      end: j['end'] is num ? (j['end'] as num).toDouble() : 0,
      title: '${j['title'] ?? ''}',
      at: at,
      created: j['created'] == true,
    );
  }
}

class BookmarkMoveQueue {
  BookmarkMoveQueue(this._store, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  static const key = 'bookmark.moves.pending';

  /// A move that never worked is dropped after this long.
  static const keepFor = Duration(days: 30);

  final SettingsStore _store;
  final DateTime Function() _clock;

  List<PendingMove> load() {
    final raw = _store.read(key);
    if (raw == null || raw.isEmpty) return [];
    try {
      final now = _clock();
      return [
        for (final e in jsonDecode(raw) as List)
          if (PendingMove.fromJson(e) case final m?)
            if (now.difference(m.at) < keepFor) m,
      ];
    } on Object {
      return [];
    }
  }

  Future<void> _save(List<PendingMove> all) async {
    if (all.isEmpty) {
      await _store.remove(key);
    } else {
      await _store.write(key, jsonEncode([for (final m in all) m.toJson()]));
    }
  }

  /// Keeps [m]; one for the same bookmark row is replaced.
  Future<void> add(PendingMove m) async =>
      _save([...load()..removeWhere((o) => o.uuid == m.uuid), m]);

  Future<void> remove(String uuid) async =>
      _save(load()..removeWhere((o) => o.uuid == uuid));

  Future<void> clear() => _store.remove(key);
}
