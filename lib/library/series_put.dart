import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../tools/work_edit_service.dart';
import 'library_store.dart';
import 'models.dart';
import 'work_stacks.dart' show seriesNameOf, seriesNumberOf;

/// The number a book added to [name] takes: one after the highest the series holds among [works] (any letter case).
double nextInSeries(Iterable<Work> works, String name) {
  final key = name.trim().toLowerCase();
  var top = 0.0;
  for (final w in works) {
    if (seriesNameOf(w).toLowerCase() != key) continue;
    final n = seriesNumberOf(w) ?? 0;
    if (n > top) top = n;
  }
  return top.floorToDouble() + 1;
}

/// Series a book was put in before the server knew the book (ADR-0107), by the book's id on the phone. The server keeps
/// a work's series, and sync does not carry one, so it waits here until the book has a server id and the next sync sends it.
class PendingSeries {
  static const _key = 'series.pending';

  static Future<Map<int, (String, double)>> load() async {
    final raw = (await SharedPreferences.getInstance()).getString(_key);
    if (raw == null) return {};
    final out = <int, (String, double)>{};
    (jsonDecode(raw) as Map<String, dynamic>).forEach((id, v) {
      final m = v as Map<String, dynamic>;
      out[int.parse(id)] = (m['name'] as String, (m['n'] as num).toDouble());
    });
    return out;
  }

  static Future<void> _save(Map<int, (String, double)> all) async =>
      (await SharedPreferences.getInstance()).setString(
        _key,
        jsonEncode({
          for (final e in all.entries)
            '${e.key}': {'name': e.value.$1, 'n': e.value.$2},
        }),
      );

  static Future<void> set(int workId, String name, double n) async {
    final all = await load();
    all[workId] = (name, n);
    await _save(all);
  }

  static Future<void> clear(int workId) async {
    final all = await load();
    if (all.remove(workId) != null) await _save(all);
  }
}

/// Puts [work] in the series [name] at [n]. A book the server already holds is told at once (and the call fails if the
/// server cannot be reached, so the reader is told); any other is kept on the phone with its series waiting to be sent.
Future<void> putInSeries(
  LibraryStore store,
  WorkEditService? service,
  Work work,
  String name,
  double n,
) async {
  final joined = joinSeries(name, n);
  if (work.serverId != null && service != null && service.available) {
    await service.setSeries(work, name, n);
    await store.setWorkDetails(work.id, work.details.copyWith(series: joined));
    await PendingSeries.clear(work.id);
    return;
  }
  await store.setWorkDetails(work.id, work.details.copyWith(series: joined));
  await PendingSeries.set(work.id, name, n);
}

/// Sends every waiting series whose book now has a server id; the rest keep waiting, and a book that is gone is forgotten.
Future<int> flushPendingSeries(
  LibraryStore store,
  WorkEditService? service,
) async {
  if (service == null || !service.available) return 0;
  final waiting = await PendingSeries.load();
  if (waiting.isEmpty) return 0;
  final byId = {for (final w in await store.works()) w.id: w};
  var sent = 0;
  for (final e in waiting.entries) {
    final w = byId[e.key];
    if (w == null) {
      await PendingSeries.clear(e.key);
      continue;
    }
    if (w.serverId == null) continue;
    await service.setSeries(w, e.value.$1, e.value.$2);
    await PendingSeries.clear(e.key);
    sent++;
  }
  return sent;
}

/// Moves every book of the series [from] into [into], each keeping its number (one with none takes the next free one).
/// Returns how many moved. Series are compared without regard to letter case.
Future<int> mergeSeries(
  LibraryStore store,
  WorkEditService? service,
  String from,
  String into,
) async {
  final all = await store.works();
  final key = from.trim().toLowerCase();
  final moving = [
    for (final w in all)
      if (seriesNameOf(w).toLowerCase() == key) w,
  ];
  var top = nextInSeries(all, into) - 1;
  for (final w in moving) {
    final n = seriesNumberOf(w) ?? ++top;
    await putInSeries(store, service, w, into, n);
  }
  return moving.length;
}
