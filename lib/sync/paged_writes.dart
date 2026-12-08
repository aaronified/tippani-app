import 'dart:math' as math;

import '../library/library_store.dart';

/// How many rows a sync writes in one [LibraryStore.bulk]: enough that a library of tens of thousands is a few dozen
/// writes, few enough that a screen reading between two of them waits a moment, not the whole sync.
const syncPage = 500;

/// What a step has to do once the rows before it are written: a request to the server, which is never made while a
/// write is open. Returns false when the sync must stop.
typedef Later = Future<bool> Function();

/// Runs [step] over [rows] in order, a page at a time, each page ONE write ([LibraryStore.bulk], not the reader's
/// edit, so no `changes` fires and the screens hear one `updates` per page). A step that has to talk to the server
/// does its writing and hands the request back as a [Later]: the page is written there, the request made, and the
/// next page starts after it, so a transaction is never held open across the network and the order of everything is
/// the order of [rows]. Between pages the event loop runs, so frames are drawn while a long list is written.
///
/// Returns false when a [Later] said stop (the rows after it are not looked at).
Future<bool> pagedWrites<R>(
  LibraryStore store,
  List<R> rows,
  Future<Later?> Function(R row) step, {
  int page = syncPage,
}) async {
  var i = 0;
  while (i < rows.length) {
    final start = i;
    Later? later;
    i = await store.bulk(() async {
      var j = start;
      final end = math.min(start + page, rows.length);
      while (j < end) {
        later = await step(rows[j++]);
        if (later != null) break;
      }
      return j;
    });
    final then = later;
    if (then != null && !await then()) return false;
    // a breath between pages, so a frame can be drawn; none after the last
    if (i < rows.length) await Future<void>.delayed(Duration.zero);
  }
  return true;
}
