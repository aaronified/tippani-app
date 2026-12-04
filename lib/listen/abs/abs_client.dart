import 'dart:async';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import 'abs_models.dart';

/// Why a call to Audiobookshelf failed. The words for the reader are chosen where it is shown.
enum AbsFailure {
  /// No answer: offline, wrong address, or the server is down.
  network,

  /// No answer in time.
  timeout,

  /// The server refused the credential and a refresh did not help: sign in again.
  unauthorised,

  /// The signed-in user may not do this.
  forbidden,

  /// Too many sign-in attempts. ABS counts failed logins in one bucket for every client, so wait.
  rateLimited,

  /// The server failed.
  server,

  /// The server sent something this app does not understand.
  badResponse,

  /// The item or route is not there.
  notFound,
}

class AbsException implements Exception {
  const AbsException(this.failure, [this.detail = '']);
  final AbsFailure failure;
  final String detail;
  @override
  String toString() => 'AbsException(${failure.name}): $detail';
}

/// What the app asks of one Audiobookshelf server, as the one user the Tippani server is connected as.
///
/// This class holds the questions and the parsers for the answers. It does not reach Audiobookshelf itself: the one
/// subclass, `GatewayAbsClient`, sends every control call through the Tippani server and fetches bytes (covers, audio)
/// straight from Audiobookshelf with a short-lived token the server hands out. The phone holds no Audiobookshelf
/// sign-in of its own (ADR-0059).
abstract class AbsClient {
  AbsClient(
    String baseUrl, {
    http.Client? client,
    this.timeout = const Duration(seconds: 20),
    this.clientName = 'Tippani',
  }) : baseUrl = baseUrl.replaceAll(RegExp(r'/+$'), ''),
       _http = client ?? http.Client();

  final String baseUrl;
  final Duration timeout;
  final String clientName;

  final http.Client _http;

  Uri _uri(String path, [Map<String, String>? query]) {
    final u = Uri.parse('$baseUrl$path');
    return query == null ? u : u.replace(queryParameters: query);
  }

  Never _fail(AbsFailure f, [String detail = '']) =>
      throw AbsException(f, detail);

  /// One control call, answered as JSON (null for Audiobookshelf's bare `OK`). Every call that asks for or changes
  /// something goes through here, so a subclass that reaches Audiobookshelf another way replaces this one method and
  /// keeps every parser below.
  Future<Object?> authed(
    String method,
    String path, {
    Map<String, String>? query,
    Object? body,
  });

  Future<List<AbsLibrary>> libraries() async {
    final j = await authed('GET', '/api/libraries');
    final list = j is Map ? j['libraries'] : null;
    if (list is! List) _fail(AbsFailure.badResponse, 'no libraries list');
    return [for (final l in list) AbsLibrary.fromJson(l)];
  }

  /// One page of a library's books. [page] counts from zero.
  Future<AbsBookPage> books(
    String libraryId, {
    int page = 0,
    int limit = 100,
    String sort = 'media.metadata.title',
  }) async {
    final j = await authed(
      'GET',
      '/api/libraries/$libraryId/items',
      query: {
        'limit': '$limit',
        'page': '$page',
        'sort': sort,
        'minified': '1',
      },
    );
    final m = j is Map ? j : const {};
    final results = m['results'];
    if (results is! List) _fail(AbsFailure.badResponse, 'no results list');
    return AbsBookPage([
      for (final b in results) AbsBook.fromJson(b),
    ], m['total'] is num ? (m['total'] as num).toInt() : results.length);
  }

  Future<AbsBookDetail> book(String itemId) async {
    final j = await authed(
      'GET',
      '/api/items/$itemId',
      query: {'expanded': '1', 'include': 'progress'},
    );
    if (j is! Map) _fail(AbsFailure.badResponse, 'no item');
    return AbsBookDetail.fromJson(j);
  }

  /// What the user is partway through, most recent first: the server's own Continue listening shelf, which leaves
  /// out what the listener took off it. A server that will not give the shelf is asked for everything in progress.
  Future<List<AbsBook>> inProgress() async {
    try {
      for (final l in await libraries()) {
        if (l.mediaType != 'book') continue;
        final j = await authed('GET', '/api/libraries/${l.id}/personalized');
        if (j is! List) continue;
        for (final shelf in j) {
          if (shelf is Map && shelf['id'] == 'continue-listening') {
            final es = shelf['entities'];
            if (es is List) return [for (final e in es) AbsBook.fromJson(e)];
          }
        }
      }
    } on AbsException {
      // fall back to everything in progress
    }
    final j = await authed('GET', '/api/me/items-in-progress');
    final list = j is Map ? j['libraryItems'] : null;
    if (list is! List) return const [];
    return [for (final b in list) AbsBook.fromJson(b)];
  }

  /// The series of a library, each with the books of it that fit the page.
  Future<List<AbsSeries>> series(
    String libraryId, {
    int page = 0,
    int limit = 100,
  }) async {
    final j = await authed(
      'GET',
      '/api/libraries/$libraryId/series',
      query: {'limit': '$limit', 'page': '$page', 'sort': 'name'},
    );
    final list = j is Map ? j['results'] : null;
    if (list is! List) return const [];
    return [for (final s in list) AbsSeries.fromJson(s)];
  }

  /// Titles and series matching [query] in one library.
  Future<AbsSearchResult> search(String libraryId, String query) async {
    final j = await authed(
      'GET',
      '/api/libraries/$libraryId/search',
      query: {'q': query, 'limit': '25'},
    );
    return AbsSearchResult.fromJson(j);
  }

  /// A book's cover. ABS needs no credential for it, so an image widget can load it with no header.
  Uri coverUri(String itemId, {int width = 400, int? stamp}) => _uri(
    '/api/items/$itemId/cover',
    {'width': '$width', 'format': 'webp', if (stamp != null) 'ts': '$stamp'},
  );

  /// A book's cover as bytes, or null when it has none or the server did not answer. The app keeps these as the
  /// cover of the book it mirrored, so the library shows a picture with no further call.
  Future<Uint8List?> coverBytes(String itemId, {int width = 400}) async {
    try {
      final r = await _http
          .get(coverUri(itemId, width: width))
          .timeout(timeout);
      if (r.statusCode == 200 && r.bodyBytes.isNotEmpty) return r.bodyBytes;
    } on Object {
      // no cover this time: the next opening asks again
    }
    return null;
  }

  /// Takes a book off Continue listening. The progress stays; the book simply stops being offered. [progressId]
  /// is the server's id for the progress record.
  Future<void> removeFromContinueListening(String progressId) async {
    await authed(
      'GET',
      '/api/me/progress/$progressId/remove-from-continue-listening',
    );
  }

  /// Resets a book's progress: the record is deleted, so the book is unstarted and is no longer on Continue
  /// listening.
  Future<void> resetProgress(String progressId) async {
    await authed('DELETE', '/api/me/progress/$progressId');
  }

  /// Sets where the user is in a book: [finished] marks it finished or not, and [currentTime] (with [duration]) says
  /// how far in. Only what is given is sent.
  Future<void> setProgress(
    String itemId, {
    bool? finished,
    double? currentTime,
    double? duration,
  }) async {
    await authed(
      'PATCH',
      '/api/me/progress/$itemId',
      body: {
        'isFinished': ?finished,
        'currentTime': ?currentTime,
        'duration': ?duration,
        if (currentTime != null && duration != null && duration > 0)
          'progress': currentTime / duration,
      },
    );
  }

  /// The play history, newest first, a page at a time.
  Future<AbsSessionPage> listeningSessions({
    int page = 0,
    int perPage = 20,
  }) async {
    final j = await authed(
      'GET',
      '/api/me/listening-sessions',
      query: {'itemsPerPage': '$perPage', 'page': '$page'},
    );
    return AbsSessionPage.fromJson(j);
  }

  Future<AbsMe> me() async {
    final j = await authed('GET', '/api/me');
    if (j is! Map) _fail(AbsFailure.badResponse, 'no user');
    return AbsMe.fromJson(j);
  }

  /// Opens a play session. The server picks direct play when the phone says it can play the formats.
  Future<AbsPlaySession> openPlaySession(
    String itemId, {
    required String deviceId,
    List<String> mimeTypes = const [
      'audio/mpeg',
      'audio/mp4',
      'audio/flac',
      'audio/ogg',
      'audio/aac',
    ],
  }) async {
    final j = await authed(
      'POST',
      '/api/items/$itemId/play',
      body: {
        'deviceInfo': {'clientName': clientName, 'deviceId': deviceId},
        'mediaPlayer': clientName,
        'forceDirectPlay': true,
        'forceTranscode': false,
        'supportedMimeTypes': mimeTypes,
      },
    );
    if (j is! Map) _fail(AbsFailure.badResponse, 'no session');
    return AbsPlaySession.fromJson(j);
  }

  /// Reports progress on an open session. [listened] is the seconds heard since the last report.
  Future<void> syncSession(
    String sessionId, {
    required double currentTime,
    required double listened,
    required double duration,
  }) async {
    await authed(
      'POST',
      '/api/session/$sessionId/sync',
      body: {
        'currentTime': currentTime,
        'timeListened': listened,
        'duration': duration,
      },
    );
  }

  Future<void> closeSession(
    String sessionId, {
    required double currentTime,
    required double listened,
  }) async {
    await authed(
      'POST',
      '/api/session/$sessionId/close',
      body: {'currentTime': currentTime, 'timeListened': listened},
    );
  }

  /// Sends a listening session made offline. [session] is ABS's own session shape.
  Future<void> uploadLocalSession(Map<String, Object?> session) async {
    await authed('POST', '/api/session/local', body: session);
  }

  Future<AbsBookmark> createBookmark(
    String itemId, {
    required int time,
    required String title,
  }) async {
    final j = await authed(
      'POST',
      '/api/me/item/$itemId/bookmark',
      body: {'time': time, 'title': title},
    );
    return AbsBookmark.fromJson(j);
  }

  Future<void> deleteBookmark(String itemId, int time) async {
    await authed('DELETE', '/api/me/item/$itemId/bookmark/$time');
  }

  /// The headers that let a player fetch [contentUrl] from this server.
  Map<String, String> streamHeaders();

  Uri streamUri(String contentUrl) => _uri(contentUrl);

  void close() => _http.close();
}
