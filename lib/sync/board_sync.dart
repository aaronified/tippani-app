import 'dart:convert';

import '../api/api_client.dart';
import '../app_controller.dart';
import '../harness/app_log.dart';
import '../library/library_store.dart';
import '../library/models.dart';
import 'fingerprint.dart';
import 'paged_writes.dart';

/// What one board sync did.
class BoardResult {
  const BoardResult({
    this.added = 0,
    this.updated = 0,
    this.sent = 0,
    this.removedHere = 0,
    this.removedThere = 0,
    this.filed = 0,
    this.refused = const [],
    this.stoppedBy,
  });

  /// Boards brought down: new on the server, or changed there.
  final int added, updated;

  /// Boards sent up: new here, or changed here.
  final int sent;
  final int removedHere, removedThere;

  /// Quotes whose board changed, either way.
  final int filed;
  final List<String> refused;
  final ApiFailure? stoppedBy;

  int get changed =>
      added + updated + sent + removedHere + removedThere + filed;
}

/// What a board says that both sides hold: its name and its colour. (The server calls an unset colour yellow,
/// so the phone's "none" and the server's yellow are one thing.)
Fields boardFields(String name, String color) => {
  'name': name.trim(),
  'color': quoteColors.contains(color) ? color : 'yellow',
};

Fields serverBoardFields(Map row) {
  final name = row['name'];
  final color = row['color'];
  return boardFields(
    name is String ? name : '',
    color is String ? color.trim() : '',
  );
}

/// Keeps the phone's boards, and which board each standalone quote is on, the same as the server's.
///
/// - A board only on the server comes down; a board only here goes up; boards with the same name (any letter
///   case) that were never linked are linked, not duplicated.
/// - A linked board changed on one side is copied to the other. Changed on both: the server's wins, since a
///   board is a name and a colour and there is nothing to lose that a sentence of the reader's would be in.
/// - What the server holds that the phone does not (description, kind, languages, picture) is kept from the
///   server's own row and sent back with every edit, because the server's board edit replaces the whole board.
/// - A board deleted here is deleted there, its quotes moved to another board first, as the server requires. A
///   board deleted there is deleted here if it was not changed here since, and its quotes are left on none.
/// - A standalone quote's board is compared the same way, by the server's board id at the last agreement.
///
/// A server that has no boards (an older one) answers 404 and the whole step is skipped.
class BoardSync {
  BoardSync(this._store, this._controller, {this._log});

  final LibraryStore _store;
  final AppController _controller;
  final AppLog? _log;

  /// Syncs the boards. Returns the server's board ids that exist, for the filing step to use.
  Future<BoardResult> boards() async {
    var added = 0, updated = 0, sent = 0, here = 0, there = 0;
    final refused = <String>[];
    final List<Map<String, Object?>> rows;
    try {
      final got = await _controller.withClient((c) => c.getJson('/boards'));
      if (got == null) {
        return const BoardResult(stoppedBy: ApiFailure.unauthorised);
      }
      final l = got is Map ? got['boards'] : null;
      if (l is! List) {
        return const BoardResult(stoppedBy: ApiFailure.badResponse);
      }
      rows = [
        for (final x in l)
          if (x is Map && x['id'] is int) Map<String, Object?>.from(x),
      ];
    } on ApiException catch (e) {
      if (e.status == 404) return const BoardResult();
      return BoardResult(stoppedBy: e.failure);
    }

    // What the reader deleted here goes first, so the list read above cannot bring it back.
    final gone = <int>{};
    for (final d in await _store.pendingDeletions()) {
      if (d.route != '/boards') continue;
      final moveTo = rows
          .map((r) => r['id']! as int)
          .where((id) => id != d.serverId && !gone.contains(id))
          .firstOrNull;
      try {
        await _controller.withClient(
          (c) => c.delete(
            '/boards/${d.serverId}',
            body: moveTo == null ? null : {'move_to': moveTo},
          ),
        );
        there++;
      } on ApiException catch (e) {
        if (e.status == 400 || e.status == 409) {
          refused.add('deleting board ${d.serverId}: ${e.detail}');
        } else if (e.status != 404) {
          return BoardResult(stoppedBy: e.failure, refused: refused);
        }
      }
      gone.add(d.serverId);
      await _store.clearDeletion(d.id);
    }
    rows.removeWhere((r) => gone.contains(r['id']));

    final mine = await _store.boards();
    final byServer = {for (final r in rows) r['id']! as int: r};
    final taken = <int>{
      for (final b in mine)
        if (b.serverId != null) b.serverId!,
    };

    // A board the server no longer lists: removed here only if unchanged since they agreed, and not when so many
    // are missing that the server looks wiped or restored.
    final missing = [
      for (final b in mine)
        if (b.serverId != null && !byServer.containsKey(b.serverId)) b,
    ];
    final linked = mine.where((b) => b.serverId != null).length;
    final wiped = missing.length >= 3 && missing.length * 2 > linked;

    for (final b in mine) {
      final lf = boardFields(b.name, b.color);
      final lfp = fingerprint(lf);
      if (b.serverId == null) {
        final twin = rows
            .where(
              (r) =>
                  !taken.contains(r['id']) &&
                  (r['name'] as String? ?? '').trim().toLowerCase() ==
                      b.name.trim().toLowerCase(),
            )
            .firstOrNull;
        if (twin != null) {
          // The same board on both sides: linked, and the server's colour is the one kept.
          final sf = serverBoardFields(twin);
          taken.add(twin['id']! as int);
          await _store.applyBoard(
            b.id,
            b.name,
            sf['color']! as String,
            fingerprint(sf),
            twin,
          );
          await _store.linkBoard(
            b.id,
            twin['id']! as int,
            fingerprint(sf),
            twin,
          );
          updated++;
          continue;
        }
        final made = await _create(b, lf);
        if (made.stopped != null) {
          return BoardResult(
            added: added,
            updated: updated,
            sent: sent,
            removedHere: here,
            removedThere: there,
            refused: refused,
            stoppedBy: made.stopped,
          );
        }
        if (made.row != null) {
          await _store.linkBoard(b.id, made.row!['id']! as int, lfp, made.row!);
          taken.add(made.row!['id']! as int);
          sent++;
        } else {
          refused.add('board ${b.id}: ${made.reason}');
        }
        continue;
      }
      final row = byServer[b.serverId];
      if (row == null) {
        if (wiped) continue;
        if (b.syncedHash == lfp) {
          await _store.dropBoard(b.id);
          here++;
        } else {
          // Changed here since: kept, and sent again as new next time.
          await _store.unlinkBoard(b.id);
        }
        continue;
      }
      final sf = serverBoardFields(row);
      final sfp = fingerprint(sf);
      if (lfp == sfp) {
        // the server's own row is kept current too (hidden, order, picture, kind), so the phone shows what the web
        // set; the quote count changes with every filing and is not a reason to write
        if (b.syncedHash != lfp ||
            b.serverRow.isEmpty ||
            _rowKey(b.serverRow) != _rowKey(row)) {
          await _store.linkBoard(b.id, b.serverId!, lfp, row);
        }
      } else if (b.syncedHash == sfp) {
        // only the phone moved
        final put = await _put(b, row, lf);
        if (put.stopped != null) {
          return BoardResult(
            added: added,
            updated: updated,
            sent: sent,
            removedHere: here,
            removedThere: there,
            refused: refused,
            stoppedBy: put.stopped,
          );
        }
        if (put.reason == null) {
          await _store.linkBoard(b.id, b.serverId!, lfp, put.row ?? row);
          sent++;
        } else {
          refused.add('board ${b.id}: ${put.reason}');
        }
      } else {
        // only the server moved, or both did (the server's wins)
        await _store.applyBoard(
          b.id,
          sf['name']! as String,
          sf['color']! as String,
          sfp,
          row,
        );
        updated++;
      }
    }

    final known = {for (final b in await _store.boards()) ?b.serverId: b};
    for (final r in rows) {
      final id = r['id']! as int;
      if (known.containsKey(id) || taken.contains(id)) continue;
      final sf = serverBoardFields(r);
      final name = sf['name']! as String;
      if (name.isEmpty) continue;
      // A name the phone already holds (for another server board) cannot be added a second time.
      if ((await _store.boards()).any(
        (b) => b.name.toLowerCase() == name.toLowerCase(),
      )) {
        continue;
      }
      await _store.adoptBoard(
        name,
        sf['color']! as String,
        id,
        fingerprint(sf),
        r,
      );
      added++;
    }
    final result = BoardResult(
      added: added,
      updated: updated,
      sent: sent,
      removedHere: here,
      removedThere: there,
      refused: refused,
    );
    _log?.info(
      'boards: $added added, $updated changed here, $sent sent, $here removed here, $there removed there, '
      '${refused.length} refused',
    );
    return result;
  }

  // ---- the change feed (ADR-0073) ----------------------------------------------------------------------------
  //
  // With the change feed the server's boards come a page at a time, and only those that changed. The rules are the
  // ones above; what differs is where each piece of knowledge comes from: a board the server deleted is named in the
  // page instead of being missing from a list, and a board the phone changed whose server row did not come is compared
  // with the row kept at the last agreement, since the server has not changed it since.

  /// Sends the boards the reader deleted here, before the feed is read, so its pages already show their quotes moved.
  /// The quotes go to another board the phone knows is on the server (the server needs somewhere to put them).
  Future<BoardResult> sendDeletions() async {
    var there = 0;
    final refused = <String>[];
    final pending = [
      for (final d in await _store.pendingDeletions())
        if (d.route == '/boards') d,
    ];
    if (pending.isEmpty) return const BoardResult();
    final gone = {for (final d in pending) d.serverId};
    final elsewhere = [
      for (final b in await _store.boards())
        if (b.serverId != null && !gone.contains(b.serverId)) b.serverId!,
    ];
    for (final d in pending) {
      final moveTo = elsewhere.firstOrNull;
      try {
        await _controller.withClient(
          (c) => c.delete(
            '/boards/${d.serverId}',
            body: moveTo == null ? null : {'move_to': moveTo},
          ),
        );
        there++;
      } on ApiException catch (e) {
        if (e.status == 400 || e.status == 409) {
          refused.add('deleting board ${d.serverId}: ${e.detail}');
        } else if (e.status != 404) {
          return BoardResult(
            removedThere: there,
            stoppedBy: e.failure,
            refused: refused,
          );
        }
      }
      await _store.clearDeletion(d.id);
    }
    return BoardResult(removedThere: there, refused: refused);
  }

  /// Takes the server's board [rows] from one page of the feed, and the ids it says were deleted. Only the phone is
  /// written: what has to go to the server goes in [sendLocal], once every page is in. Call inside a bulk.
  Future<BoardResult> applyPage(
    List<Map<String, Object?>> rows,
    Iterable<int> deleted,
  ) async {
    var added = 0, updated = 0, here = 0;
    var mine = await _store.boards();
    final gone = deleted.toSet();
    for (final b in mine) {
      if (b.serverId == null || !gone.contains(b.serverId)) continue;
      if (b.syncedHash == fingerprint(boardFields(b.name, b.color))) {
        await _store.dropBoard(b.id);
        here++;
      } else {
        // changed here since: kept, and sent as new
        await _store.unlinkBoard(b.id);
      }
    }
    if (here > 0 || gone.isNotEmpty) mine = await _store.boards();
    for (final row in rows) {
      final id = row['id']! as int;
      if (gone.contains(id)) continue;
      final sf = serverBoardFields(row);
      final sfp = fingerprint(sf);
      final b = mine.where((b) => b.serverId == id).firstOrNull;
      if (b != null) {
        final lfp = fingerprint(boardFields(b.name, b.color));
        if (lfp == sfp) {
          if (b.syncedHash != lfp || _rowKey(b.serverRow) != _rowKey(row)) {
            await _store.linkBoard(b.id, id, lfp, row);
          }
        } else if (b.syncedHash == sfp) {
          // only the phone moved: the row is kept for the send, the agreement as it was
          if (_rowKey(b.serverRow) != _rowKey(row)) {
            await _store.linkBoard(b.id, id, b.syncedHash!, row);
          }
        } else {
          // only the server moved, or both did (the server's wins)
          await _store.applyBoard(
            b.id,
            sf['name']! as String,
            sf['color']! as String,
            sfp,
            row,
          );
          updated++;
        }
        continue;
      }
      final name = sf['name']! as String;
      if (name.isEmpty) continue;
      // a board here of the same name that was never linked is the same board
      final twin = mine
          .where(
            (b) =>
                b.serverId == null &&
                b.name.trim().toLowerCase() == name.toLowerCase(),
          )
          .firstOrNull;
      if (twin != null) {
        await _store.applyBoard(
          twin.id,
          twin.name,
          sf['color']! as String,
          sfp,
          row,
        );
        await _store.linkBoard(twin.id, id, sfp, row);
        updated++;
      } else if (!mine.any((b) => b.name.toLowerCase() == name.toLowerCase())) {
        await _store.adoptBoard(name, sf['color']! as String, id, sfp, row);
        added++;
      } else {
        continue;
      }
      mine = await _store.boards();
    }
    return BoardResult(added: added, updated: updated, removedHere: here);
  }

  /// Sends what changed here and was not settled by a page: a board made here (linked to the server's board of the
  /// same name if a page brought one, else made there), and a linked board renamed or recoloured here, written over
  /// the server's row as last kept.
  Future<BoardResult> sendLocal() async {
    var sent = 0;
    final refused = <String>[];
    for (final b in await _store.boards()) {
      final lf = boardFields(b.name, b.color);
      final lfp = fingerprint(lf);
      if (b.serverId == null) {
        final made = await _create(b, lf);
        if (made.stopped != null) {
          return BoardResult(
            sent: sent,
            refused: refused,
            stoppedBy: made.stopped,
          );
        }
        if (made.row != null) {
          await _store.linkBoard(b.id, made.row!['id']! as int, lfp, made.row!);
          sent++;
        } else {
          refused.add('board ${b.id}: ${made.reason}');
        }
        continue;
      }
      if (b.syncedHash == lfp) continue;
      final put = await _put(b, b.serverRow, lf);
      if (put.stopped != null) {
        return BoardResult(
          sent: sent,
          refused: refused,
          stoppedBy: put.stopped,
        );
      }
      if (put.reason == null) {
        await _store.linkBoard(b.id, b.serverId!, lfp, put.row ?? b.serverRow);
        sent++;
      } else {
        refused.add('board ${b.id}: ${put.reason}');
      }
    }
    return BoardResult(sent: sent, refused: refused);
  }

  /// After the whole library was read from the feed (a first sync, or after the server said to start again): a linked
  /// board none of its pages named is gone from the server, and goes here as it does after a full read, with the same
  /// guard against a server that looks wiped. [seen] is every board id the pages carried. Answers how many went here,
  /// and how many the guard kept (the caller then keeps no place in the feed, so they are looked at again).
  Future<({int removed, int heldBack})> missing(Set<int> seen) async {
    final mine = await _store.boards();
    final linked = mine.where((b) => b.serverId != null).length;
    final gone = [
      for (final b in mine)
        if (b.serverId != null && !seen.contains(b.serverId)) b,
    ];
    if (gone.isEmpty) return (removed: 0, heldBack: 0);
    if (gone.length >= 3 && gone.length * 2 > linked) {
      return (removed: 0, heldBack: gone.length);
    }
    var here = 0;
    await _store.bulk(() async {
      for (final b in gone) {
        if (b.syncedHash == fingerprint(boardFields(b.name, b.color))) {
          await _store.dropBoard(b.id);
          here++;
        } else {
          await _store.unlinkBoard(b.id);
        }
      }
    });
    return (removed: here, heldBack: 0);
  }

  /// The server's board row as text, without the quote count.
  static String _rowKey(Map row) => jsonEncode({
    for (final e in row.entries)
      if (e.key != 'quotes') '${e.key}': e.value,
  });

  Future<_Wrote> _create(Board b, Fields lf) async {
    try {
      final answer = await _controller.withClient(
        (c) =>
            c.postJson('/boards', {'name': lf['name'], 'color': lf['color']}),
      );
      if (answer is Map && answer['id'] is int) {
        return _Wrote(row: Map<String, Object?>.from(answer));
      }
      return const _Wrote(stopped: ApiFailure.badResponse);
    } on ApiException catch (e) {
      if (e.status == 400 || e.status == 409) {
        return _Wrote(reason: e.detail.isEmpty ? 'refused' : e.detail);
      }
      return _Wrote(stopped: e.failure);
    }
  }

  /// The server's own row with the phone's name and colour written over it.
  Future<_Wrote> _put(Board b, Map<String, Object?> row, Fields lf) async {
    final body = <String, Object?>{
      for (final k in const [
        'description',
        'image_path',
        'hidden',
        'pos',
        'kind',
        'languages',
        'text_order',
      ])
        if (row.containsKey(k)) k: row[k],
      'name': lf['name'],
      'color': lf['color'],
    };
    try {
      await _controller.withClient(
        (c) => c.putJson('/boards/${b.serverId}', body),
      );
      return _Wrote(row: {...row, ...body});
    } on ApiException catch (e) {
      if (e.status == 400 || e.status == 409 || e.status == 404) {
        return _Wrote(reason: e.detail.isEmpty ? 'refused' : e.detail);
      }
      return _Wrote(stopped: e.failure);
    }
  }

  /// Compares where each standalone quote is filed here and there, and moves whichever side is behind. [rows] is
  /// the server's `/quotes` list as read for this sync; with [stale] it is read again, because deleting a board
  /// on the server moved the quotes that were on it.
  ///
  /// With [unchangedWhenAbsent] (the change feed's last pass) a quote with no row in [read] is taken to be where the
  /// server had it at the last agreement, since the server would have sent its row had it moved: a quote moved here is
  /// then sent.
  Future<BoardResult> filing(
    List<Map<String, Object?>> read, {
    bool stale = false,
    bool unchangedWhenAbsent = false,
  }) async {
    var rows = read;
    if (stale) {
      try {
        final got = await _controller.withClient((c) => c.getJson('/quotes'));
        final l = got is Map ? got['utterances'] : null;
        if (l is List) {
          rows = [
            for (final x in l)
              if (x is Map && x['id'] is int) Map<String, Object?>.from(x),
          ];
        }
      } on ApiException catch (e) {
        return BoardResult(stoppedBy: e.failure);
      }
    }
    final bySid = {for (final r in rows) r['id']! as int: r};
    final byBoardServer = {
      for (final b in await _store.boards()) ?b.serverId: b.id,
    };
    var filed = 0;
    final refused = <String>[];
    ApiFailure? stopped;
    // every standalone quote on the server is looked at: a page at a time, each page one write that is not the
    // reader's edit, and a move the server has to be told of made after its page is written
    await pagedWrites(_store, await _store.filings(), (f) async {
      final row = bySid[f.quoteServerId];
      if (row == null && !unchangedWhenAbsent) return null;
      final raw = row == null ? f.agreed : row['board_id'];
      final there = raw is int && raw > 0 ? raw : null;
      final here = f.boardServerId;
      if (here == there) {
        if (f.agreed != there) await _store.markQuoteFiled(f.quoteId, there);
        return null;
      }
      if (here == f.agreed || there != f.agreed) {
        // only the server moved it, or both did (the server's wins)
        final local = there == null ? null : byBoardServer[there];
        if (there != null && local == null) return null;
        await _store.setQuoteBoard(f.quoteId, local);
        await _store.markQuoteFiled(f.quoteId, there);
        filed++;
        return null;
      }
      // only the phone moved it: the server's current row with the board changed
      return () async {
        try {
          final ok = await _controller.withClient((c) async {
            // The server has no GET /quotes/{id}; the one-row read is `?id=` on the list.
            final found = await c.getJson('/quotes?id=${f.quoteServerId}');
            final rows = found is Map ? found['utterances'] : null;
            // A server older than 1.15.0 ignores `?id=` and answers the whole list. Saving the first
            // row of that would overwrite another quote, so exactly the one asked for is accepted.
            final row = rows is List && rows.length == 1 ? rows.single : null;
            if (row is! Map || row['id'] != f.quoteServerId) return false;
            final body = Map<String, Object?>.from(row)..remove('board_id');
            if (here != null) body['board_id'] = here;
            await c.putJson('/quotes/${f.quoteServerId}', body);
            return true;
          });
          if (ok == true) {
            await _store.markQuoteFiled(f.quoteId, here);
            filed++;
          }
        } on ApiException catch (e) {
          if (e.status == 400 || e.status == 409 || e.status == 404) {
            refused.add('quote ${f.quoteId}: ${e.detail}');
          } else {
            stopped = e.failure;
            return false;
          }
        }
        return true;
      };
    });
    if (stopped != null) {
      return BoardResult(filed: filed, refused: refused, stoppedBy: stopped);
    }
    return BoardResult(filed: filed, refused: refused);
  }
}

class _Wrote {
  const _Wrote({this.row, this.reason, this.stopped});
  final Map<String, Object?>? row;
  final String? reason;
  final ApiFailure? stopped;
}
