import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../api/server_call.dart';
import '../../library/library_store.dart';
import '../../library/models.dart';
import '../../tools/work_details_source.dart';
import '../../tools/work_edit_service.dart';
import '../abs/abs_client.dart';
import '../abs/abs_models.dart';
import 'edition_store.dart';

/// Where a listener is with an audiobook, in the shelf's words: '' (not started), 'reading' (listening, with a
/// percent) or 'completed'.
class AudioState {
  const AudioState(this.status, [this.percent = 0]);

  final String status;
  final int percent;

  /// What Audiobookshelf says about [p]: finished, partway (at least 1% in) or not started. A record with no time
  /// listened is not started.
  static AudioState ofAbs(AbsProgress? p) {
    if (p == null) return const AudioState('');
    if (p.finished) return const AudioState('completed', 100);
    final frac = p.duration > 0 ? p.currentTime / p.duration : 0.0;
    final pct = (frac * 100).round().clamp(0, 99);
    return pct > 0 || p.currentTime > 0
        ? AudioState('reading', pct < 1 ? 1 : pct)
        : const AudioState('');
  }

  /// Two states mean the same thing when the status is the same and, while listening, so is the percent.
  bool sameAs(AudioState o) =>
      status == o.status && (status != 'reading' || percent == o.percent);

  String encode() => jsonEncode({'s': status, 'p': percent});

  static AudioState? decode(String? raw) {
    if (raw == null) return null;
    try {
      final m = jsonDecode(raw);
      if (m is Map && m['s'] is String) {
        return AudioState(m['s'] as String, m['p'] is int ? m['p'] as int : 0);
      }
    } on FormatException {
      // an unreadable entry counts as none
    }
    return null;
  }
}

/// What one run did.
class ProgressSyncReport {
  const ProgressSyncReport({
    this.toTippani = 0,
    this.toAbs = 0,
    this.failed = 0,
  });

  /// Audiobooks whose state came from Audiobookshelf into the shelf, and the other way round.
  final int toTippani, toAbs;

  /// Books left as they were because a side refused.
  final int failed;
}

/// Keeps the audiobook side of the shelf and Audiobookshelf's progress the same, both ways, for every mirrored
/// audiobook: finished ones as well as the one being listened to.
///
/// A three-way comparison. After each run the state both sides agreed on is kept on the phone (the base). Next time,
/// a side that differs from the base has changed: only Audiobookshelf changed, so it goes to the shelf; only the
/// shelf changed (Finished pressed, the status cleared), so it goes to Audiobookshelf; both changed, Audiobookshelf
/// wins, because it knows what was actually listened to. With no base yet (the first run, and the first time a book
/// is seen) Audiobookshelf's state is taken when it has one, and the shelf's own is left alone otherwise.
///
/// The shelf is the Tippani server's, so a run needs the app paired and a server with `audiobook-state`; without
/// one nothing is written either way. 'Paused' and 'abandoned' have no Audiobookshelf equivalent: they stay on the
/// shelf and nothing is sent.
class ProgressSync {
  ProgressSync({
    required this.library,
    required this.editions,
    required this.details,
    this.edit,
    this._prefs,
    this.sourceId = 'abs',
    this.keyPrefix = 'abs_progress_base',
  });

  final LibraryStore library;
  final EditionStore editions;

  /// The shelf: the Tippani server, through the same calls the sheet makes.
  final WorkDetailsSource details;

  /// Used to give a finish brought in from Audiobookshelf the dates Audiobookshelf has for it, not today's.
  final WorkEditService? edit;
  final String sourceId;
  final String keyPrefix;
  SharedPreferences? _prefs;

  Future<ProgressSyncReport> run(AbsClient client) async {
    final p = _prefs ??= await SharedPreferences.getInstance();
    final me = await client.me();
    final byItem = {for (final x in me.progress) x.itemId: x};
    var toTippani = 0, toAbs = 0, failed = 0;
    for (final e in await editions.forSource(sourceId)) {
      if (e.type != EditionType.audio || e.state == EditionState.missing) {
        continue;
      }
      final w = await library.work(e.workId);
      if (w == null || w.serverId == null) continue;
      final abs = byItem[e.remoteId];
      final absNow = AudioState.ofAbs(abs);
      final shelfNow = AudioState(
        w.details.audioStatus,
        w.details.audioProgress,
      );
      final key = '$keyPrefix.${e.remoteId}';
      final base = AudioState.decode(p.getString(key));

      var agreed = base;
      try {
        final absChanged = base == null
            ? absNow.status.isNotEmpty
            : !absNow.sameAs(base);
        final shelfChanged = base != null && !shelfNow.sameAs(base);
        if (absChanged && !absNow.sameAs(shelfNow)) {
          // Audiobookshelf changed (alone, or with the shelf: it wins)
          if (await _toShelf(w, absNow, abs)) {
            toTippani++;
            agreed = absNow;
          }
        } else if (shelfChanged && !shelfNow.sameAs(absNow)) {
          final sent = await _toAbs(client, e.remoteId, abs, shelfNow);
          if (sent == null) {
            agreed = shelfNow; // nothing to send (paused, abandoned): the shelf keeps it
          } else if (sent) {
            toAbs++;
            agreed = shelfNow;
          }
        } else {
          agreed = absNow.sameAs(shelfNow) ? absNow : (base ?? absNow);
        }
      } on ServerException {
        failed++;
        continue;
      } on AbsException {
        failed++;
        continue;
      }
      if (agreed != null) await p.setString(key, agreed.encode());
    }
    return ProgressSyncReport(
      toTippani: toTippani,
      toAbs: toAbs,
      failed: failed,
    );
  }

  /// Puts [s] on the shelf's audiobook side. False when the server did not take it (no pairing, an older server).
  Future<bool> _toShelf(Work w, AudioState s, AbsProgress? abs) async {
    final d = await details.setStatus(
      w,
      s.status,
      progress: s.percent,
      format: 'audio',
    );
    if (d == null) return false;
    var kept = d;
    final svc = edit;
    if (s.status == 'completed' &&
        svc != null &&
        abs != null &&
        abs.finishedAt > 0) {
      // the server dated the finish today; Audiobookshelf knows the day it was
      final fresh = [
        for (final r in d.audioReads)
          if (r.outcome == 'finished' && r.id > 0) r,
      ];
      if (fresh.isNotEmpty) {
        final r = fresh.last;
        try {
          await svc.updateRead(
            r.id,
            startedAt: abs.startedAt > 0 ? _day(abs.startedAt) : r.startedAt,
            finishedAt: _day(abs.finishedAt),
            outcome: 'finished',
          );
          kept = await details.fetch(w) ?? d;
        } on ServerException {
          // the finish stands, with the server's date
        }
      }
    }
    await library.setWorkDetails(w.id, kept);
    return true;
  }

  static String _day(int ms) {
    final d = DateTime.fromMillisecondsSinceEpoch(ms);
    return '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }

  /// Puts [s] on Audiobookshelf. Null when there is nothing to send for that status; true when sent.
  Future<bool?> _toAbs(
    AbsClient client,
    String itemId,
    AbsProgress? abs,
    AudioState s,
  ) async {
    switch (s.status) {
      case 'completed':
        await client.setProgress(itemId, finished: true);
        return true;
      case '':
        if (abs == null || abs.id.isEmpty) return true;
        await client.resetProgress(abs.id);
        return true;
      case 'reading':
        final duration = abs != null && abs.duration > 0
            ? abs.duration
            : (await client.book(itemId)).book.duration;
        if (duration <= 0) return null;
        await client.setProgress(
          itemId,
          finished: false,
          currentTime: duration * s.percent / 100,
          duration: duration,
        );
        return true;
      default:
        return null;
    }
  }
}
