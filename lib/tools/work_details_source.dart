import 'package:flutter/widgets.dart';

import '../api/api_client.dart';
import '../api/server_call.dart';
import '../app_controller.dart';
import '../library/models.dart';
import '../lookup/casts.dart' show keepFoundPictures, lookedUpHere;
import '../sync/fingerprint.dart';

/// Where a work's extra facts come from. An interface so a test can stand in for the server.
abstract class WorkDetailsSource {
  /// What the server knows about [work] (its description, genres, cast and the rest), or null when it cannot be
  /// asked: the work is not on the server yet, no server is paired, or the server did not answer.
  Future<WorkDetails?> fetch(Work work);

  /// Moves [work] on the shelf (to [status], at [progress] per cent) on the server, which owns the shelf and
  /// keeps the read log. Returns the work's record as the server now holds it, or null when the work is not on the
  /// server (or no server is paired). A refusal throws a [ServerException] with the server's words.
  ///
  /// [format] is 'audio' for the audiobook's own status (a book only; it needs a server that has `audiobook-state`),
  /// and 'text' for the book, ebook or paper.
  Future<WorkDetails?> setStatus(
    Work work,
    String status, {
    int progress = 0,
    String format = 'text',
  });
}

/// How long fetched details are trusted before a work's page asks again.
const detailsFreshFor = Duration(days: 1);

/// Fetches a work's record and its cast from the paired server.
class PairedWorkDetails implements WorkDetailsSource {
  PairedWorkDetails(
    this._controller, {
    DateTime Function()? clock,
    this.ratingWaiting,
    this.castWaiting,
    this.castOnlyHere,
  }) : _clock = clock ?? DateTime.now;

  final AppController _controller;
  final DateTime Function() _clock;

  /// Whether a change of the reader's to the ratings of the book with this server id has not been sent. The server's
  /// own ratings are not taken for it (ADR-0075).
  final bool Function(int serverId)? ratingWaiting;

  /// Whether a cast this phone looked up for the film or show with this server id is still on its way there.
  final bool Function(int serverId)? castWaiting;

  /// Told of a film or show the server lists nobody for while this phone holds a cast it looked up (a work linked to
  /// the server's own copy of it, say), so the cast is sent rather than lost.
  final Future<void> Function(Work work)? castOnlyHere;

  WorkDetails _read(Object? row, int serverId) => WorkDetails.fromServer(
    row,
    takeOwn: !(ratingWaiting?.call(serverId) ?? false),
  );

  @override
  Future<WorkDetails?> fetch(Work work) async {
    final id = work.serverId;
    if (id == null || !_controller.paired) return null;
    final route = workRoute(realmOfKind(work.kind));
    try {
      return await serverCall<WorkDetails?>(_controller, (c) async {
        final row = await c.getJson('$route/$id');
        if (row is! Map) return null;
        final base = _read(row, id);
        // The cast is a separate answer; if it fails the rest still counts, and the cast already held is kept.
        var cast = work.details.cast;
        try {
          final body = await c.getJson('$route/$id/cast');
          final list = body is Map ? body['cast'] : null;
          // while the phone's list has not arrived, the server's is not yet the whole one
          if (list is List && !(castWaiting?.call(id) ?? false)) {
            final theirs = [
              for (final x in list)
                if (CastMember.fromJson(x) != null) CastMember.fromJson(x)!,
            ];
            if (theirs.isEmpty && lookedUpHere(work.details.cast)) {
              await castOnlyHere?.call(work);
            } else {
              cast = keepFoundPictures(theirs, work.details.cast);
            }
          }
        } on ApiException {
          // keep what was there
        }
        return base.copyWith(cast: cast, fetchedAt: _clock());
      });
    } on ServerException {
      return null;
    }
  }

  @override
  Future<WorkDetails?> setStatus(
    Work work,
    String status, {
    int progress = 0,
    String format = 'text',
  }) async {
    final id = work.serverId;
    if (id == null || !_controller.paired) return null;
    final route = workRoute(realmOfKind(work.kind));
    // a refusal ("a finished book can only be started again") reaches the reader in the server's own words
    return serverCall<WorkDetails?>(_controller, (c) async {
      final row = await c.putJson('$route/$id/status', {
        'status': status,
        'progress': progress,
        if (format == 'audio') 'format': 'audio',
      });
      if (row is! Map) return null;
      // the answer is the whole record; the cast is kept as it was
      return _read(
        row,
        id,
      ).copyWith(cast: work.details.cast, fetchedAt: _clock());
    });
  }
}

/// Gives the work screen the [WorkDetailsSource] without every screen taking one.
class DetailsScope extends InheritedWidget {
  const DetailsScope({super.key, required this.source, required super.child});

  final WorkDetailsSource? source;

  static WorkDetailsSource? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<DetailsScope>()?.source;

  @override
  bool updateShouldNotify(DetailsScope old) => old.source != source;
}
