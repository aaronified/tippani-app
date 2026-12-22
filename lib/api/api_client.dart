import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import 'capabilities.dart';
import 'offline_cache.dart';

enum ApiFailure {
  /// Nothing answered: no route to the host, a refused connection, a bad certificate.
  network,

  /// Something answered too slowly.
  timeout,

  /// The server does not accept the credential (401). A revoked device token looks like this.
  unauthorised,

  /// The credential is good but not allowed to do this (403): an admin-only route asked by someone who is
  /// not an admin. It is NOT a reason to unpair the phone.
  forbidden,

  /// The server is limiting how often this can be asked (429). The pairing claim is limited on purpose.
  rateLimited,

  /// The server answered with an error of its own.
  server,

  /// Something answered, but not in a shape this app reads.
  badResponse,
}

class ApiException implements Exception {
  const ApiException(this.failure, [this.detail = '', this.status, this.body]);

  final ApiFailure failure;
  final String detail;
  final int? status;

  /// The server's JSON answer to a refused request, where it sent one. A duplicate (409) carries the row it
  /// clashed with here (`{"error": ..., "existing": {...}}`), which a retrying client needs.
  final Object? body;

  @override
  String toString() =>
      'ApiException($failure${status == null ? '' : ' $status'}: $detail)';
}

/// How a read made inside [readFromPhone] or [readLive] behaves (ADR-0032). Carried by the zone, so a service that
/// calls [ApiClient.getJson] three levels down needs no change to be asked "from the phone only".
enum ReadMode {
  /// Never touches the network: [ApiClient.getJson] answers from the phone's kept copy or says there is none, and
  /// anything else the call tries (a write, a live read, a picture) is refused as if the network were down.
  keptOnly,

  /// Never answers from the phone: the read that follows a write, where an old answer would look like the write
  /// was undone. The answer is still kept, so the phone's copy is the new one.
  live,
}

final Object _modeKey = Object();
final Object _shownKey = Object();

/// Runs [read] with every [ApiClient.getJson] inside it answered from the phone only (see [ReadMode.keptOnly]).
Future<T> readFromPhone<T>(Future<T> Function() read) =>
    runZoned(read, zoneValues: {_modeKey: ReadMode.keptOnly});

/// Runs [read] with every [ApiClient.getJson] inside it asking the server and never answering from the phone (see
/// [ReadMode.live]). [copyShown] says the screen is already drawing a copy: a refusal then marks the screen as
/// showing the phone's copy, because that is what it is.
Future<T> readLive<T>(Future<T> Function() read, {bool copyShown = false}) =>
    runZoned(
      read,
      zoneValues: {_modeKey: ReadMode.live, if (copyShown) _shownKey: true},
    );

/// Runs [read] normally (the server first, the phone's copy when it cannot be reached) and, when the server
/// refuses it while the screen is drawing a copy, marks the screen as showing the phone's copy.
Future<T> readWithCopyShown<T>(Future<T> Function() read) =>
    runZoned(read, zoneValues: {_shownKey: true});

/// How long a request may take before the app gives up. A NAS asleep for the night is slow to wake.
const Duration requestTimeout = Duration(seconds: 15);

/// The one way the app speaks to a Tippani server.
///
/// [base] is the server's API root (the address the reader typed, plus `/api`). [token] is a device
/// token, sent as `Authorization: Bearer`; without one only the routes that need no credential
/// (`/capabilities`, the pairing claim) work. The client is injected so a test never touches a network.
class ApiClient {
  ApiClient({
    required this.base,
    this.token,
    http.Client? client,
    this.timeout = requestTimeout,
  }) : _client = client ?? http.Client();

  final Uri base;
  final String? token;
  final Duration timeout;
  final http.Client _client;

  /// The address for [path], which may carry a query (`/admin/logs?level=error`). The query is kept as a
  /// query: handing the whole string to Uri as a path would percent-encode the `?` and ask for a route
  /// that does not exist.
  Uri _uri(String path) {
    final parsed = Uri.parse(path);
    final clean = parsed.path.startsWith('/')
        ? parsed.path.substring(1)
        : parsed.path;
    final prefix = base.path.endsWith('/') ? base.path : '${base.path}/';
    return base.replace(
      path: '$prefix$clean',
      query: parsed.hasQuery ? parsed.query : null,
    );
  }

  Map<String, String> get _headers => {
    'Accept': 'application/json',
    if (token != null && token!.isNotEmpty) 'Authorization': 'Bearer $token',
  };

  /// Asks the server what it is. No credential needed.
  Future<Capabilities> capabilities() async {
    final body = await getJson('/capabilities');
    final caps = Capabilities.fromJson(body);
    if (caps == null) {
      throw const ApiException(
        ApiFailure.badResponse,
        'not a Tippani capabilities answer',
      );
    }
    return caps;
  }

  /// POST [body] as JSON to [path] and decode the JSON answer (null for an empty one).
  ///
  /// [idempotencyKey] marks a write that may be sent twice (a queued change whose reply was lost): the server
  /// answers a repeated key with the first answer and makes nothing twice. A server that does not know the header
  /// ignores it.
  Future<Object?> postJson(
    String path,
    Map<String, Object?> body, {
    String? idempotencyKey,
  }) => _write(
    path,
    () => _client.post(
      _uri(path),
      headers: {
        ..._headers,
        'Content-Type': 'application/json',
        'Idempotency-Key': ?idempotencyKey,
      },
      body: jsonEncode(body),
    ),
  );

  /// PUT [body] as JSON to [path] and decode the JSON answer (null for an empty one).
  Future<Object?> putJson(String path, Map<String, Object?> body) => _write(
    path,
    () => _client.put(
      _uri(path),
      headers: {..._headers, 'Content-Type': 'application/json'},
      body: jsonEncode(body),
    ),
  );

  /// PATCH [body] as JSON to [path] and decode the JSON answer (null for an empty one).
  Future<Object?> patchJson(String path, Map<String, Object?> body) => _write(
    path,
    () => _client.patch(
      _uri(path),
      headers: {..._headers, 'Content-Type': 'application/json'},
      body: jsonEncode(body),
    ),
  );

  /// DELETE [path], with [body] as JSON when there is one. A 204 is an empty answer, so this returns null on
  /// success.
  Future<Object?> delete(String path, {Map<String, Object?>? body}) => _write(
    path,
    () => body == null
        ? _client.delete(_uri(path), headers: _headers)
        : _client.delete(
            _uri(path),
            headers: {..._headers, 'Content-Type': 'application/json'},
            body: jsonEncode(body),
          ),
  );

  /// One call [method] to [path], with [body] as JSON when there is one, answered as JSON, or null when the
  /// answer is empty or is not JSON. For the Audiobookshelf gateway, which passes Audiobookshelf's own answer on
  /// and Audiobookshelf answers many writes with a bare `OK`. Never read from or kept in the phone's copy.
  Future<Object?> relay(String method, String path, {Object? body}) async {
    final response = await _checked(() async {
      final req = http.Request(method, _uri(path))..headers.addAll(_headers);
      if (body != null) {
        req.headers['Content-Type'] = 'application/json';
        req.body = jsonEncode(body);
      }
      return http.Response.fromStream(await _client.send(req));
    });
    return _bodyOf(response);
  }

  /// Where a screen that only reads finds the server's last answer when the server cannot be reached; set by
  /// [AppController] on the clients it hands out. Null in a client made for a call that must be live.
  OfflineCache? offline;

  /// GET [path] and decode the JSON answer. For the paths [OfflineCache.isCacheablePath] allows, the answer is
  /// kept, and when the server cannot be reached (no network, or too slow) the kept one is returned instead:
  /// every other failure, a refusal included, is the server's word and is thrown.
  Future<Object?> getJson(String path) =>
      _getThrough(path, OfflineCache.isCacheablePath(path));

  /// GET [path] and decode the JSON answer, never from the phone's kept copy: for reading back what was just
  /// saved, where an old answer served in place of a timeout would look like the save was undone.
  Future<Object?> getJsonLive(String path) =>
      _send(() => _client.get(_uri(path), headers: _headers));

  /// [getJson] for a screen that has asked to show the server's last answer whatever the path (the account
  /// page: `/auth/me` is not kept for everyone, because the app learns it was unpaired from it).
  Future<Object?> getJsonKept(String path) => _getThrough(path, true);

  Future<Object?> _getThrough(String path, bool keep) async {
    final cache = offline;
    final mode = Zone.current[_modeKey];
    if (mode == ReadMode.keptOnly) {
      final kept = cache == null || !keep ? null : cache.readForDraw(path);
      if (kept == null) {
        throw const ApiException(ApiFailure.network, 'nothing kept for this');
      }
      return _readKept(kept.body);
    }
    final live = mode == ReadMode.live;
    Future<http.Response> ask() => _client.get(_uri(path), headers: _headers);
    if (cache == null || !keep) {
      return _send(ask);
    }
    try {
      final response = await _checked(ask);
      final (text, decoded) = await _decodeText(response);
      try {
        if (text.isNotEmpty) {
          await cache.write(path, text);
        } else {
          await cache.remove(
            path,
          ); // an empty answer is the answer now; an older one is not
        }
      } on Object {
        // a full or failing store must not break a read that worked
      }
      cache.markFresh();
      return decoded;
    } on ApiException catch (e) {
      final unreachable =
          e.failure == ApiFailure.network || e.failure == ApiFailure.timeout;
      if (unreachable && !live) {
        final kept = cache.read(path);
        if (kept != null) {
          cache.markServed(kept.at);
          return _readKept(kept.body);
        }
      }
      if (Zone.current[_shownKey] == true &&
          e.failure != ApiFailure.unauthorised) {
        // asked, and not answered while a copy is on the screen: the screen is out of date and says so, like any
        // other copy. A server that did answer, with a refusal, is not "cannot be reached": the note says so.
        final at = cache.read(path)?.at ?? DateTime.now();
        if (unreachable) {
          cache.markServed(at);
        } else {
          cache.markRefused(at, e.detail);
        }
      }
      rethrow;
    }
  }

  /// GET [path] and return the raw bytes (a picture).
  Future<Uint8List> getBytes(String path) async =>
      (await _checked(() => _client.get(_uri(path), headers: _headers)))
          .bodyBytes;

  /// [getBytes] with the answer's `Content-Type` (its media type alone, lower case; '' when none was sent): what a
  /// picture is when the server may send another kind than was asked for (a cover's small copy, ADR-0073).
  Future<({Uint8List bytes, String type})> getTypedBytes(String path) async {
    final r = await _checked(() => _client.get(_uri(path), headers: _headers));
    final type = (r.headers['content-type'] ?? '')
        .split(';')
        .first
        .trim()
        .toLowerCase();
    return (bytes: r.bodyBytes, type: type);
  }

  /// GET [path] as a stream of bytes, from byte [from] on (a `Range` request), for a file too big to hold in memory.
  /// The answer is 206 when the server honours the range and 200 with the whole file when it does not; the caller reads
  /// the status to know which. Every failure is an [ApiException], as for the other calls. Nothing is cached.
  Future<http.StreamedResponse> getStream(String path, {int from = 0}) async {
    if (Zone.current[_modeKey] == ReadMode.keptOnly) {
      throw const ApiException(ApiFailure.network, 'asked from the phone only');
    }
    final request = http.Request('GET', _uri(path))
      ..headers.addAll({
        ..._headers,
        'Accept': '*/*',
        if (from > 0) 'Range': 'bytes=$from-',
      });
    final http.StreamedResponse response;
    try {
      response = await _client.send(request).timeout(timeout);
    } on TimeoutException {
      throw const ApiException(
        ApiFailure.timeout,
        'the server did not answer in time',
      );
    } on SocketException catch (e) {
      throw ApiException(ApiFailure.network, e.message);
    } on HandshakeException catch (e) {
      throw ApiException(ApiFailure.network, e.message);
    } on http.ClientException catch (e) {
      throw ApiException(ApiFailure.network, e.message);
    }
    final status = response.statusCode;
    if (status == 200 || status == 206) return response;
    final failure = switch (status) {
      401 => ApiFailure.unauthorised,
      403 => ApiFailure.forbidden,
      429 => ApiFailure.rateLimited,
      _ => ApiFailure.server,
    };
    await response.stream.drain<void>();
    throw ApiException(failure, response.reasonPhrase ?? '', status);
  }

  /// POST one file to [path] as a multipart form, in the form field [field], and decode the JSON answer.
  Future<Object?> postFile(
    String path,
    String field,
    Uint8List bytes,
    String fileName, {
    Map<String, String> fields = const {},
  }) => sendFile('POST', path, field, bytes, fileName, fields: fields);

  /// Sends one file to [path] with [method] (POST or PUT) as a multipart form, in the form field [field], and
  /// decode the JSON answer.
  Future<Object?> sendFile(
    String method,
    String path,
    String field,
    Uint8List bytes,
    String fileName, {
    Map<String, String> fields = const {},
  }) => _write(path, () async {
    final req = http.MultipartRequest(method, _uri(path))
      ..headers.addAll(_headers)
      ..fields.addAll(fields)
      ..files.add(
        http.MultipartFile.fromBytes(field, bytes, filename: fileName),
      );
    return http.Response.fromStream(await _client.send(req));
  });

  Future<Object?> _send(Future<http.Response> Function() request) async =>
      _decode(await _checked(request));

  /// A change: when the server took it, what the phone kept of the screens it changes is no longer the latest word,
  /// so no screen draws it first (ADR-0032). It is still there to fall back on when the server cannot be reached.
  Future<Object?> _write(
    String path,
    Future<http.Response> Function() request,
  ) async {
    final answer = await _send(request);
    offline?.noteWrite(path);
    return answer;
  }

  /// An answer this long or longer is read on a worker isolate, not the one drawing the screens: a whole library's
  /// list is tens of megabytes of JSON, which takes seconds to read, and every frame in those seconds would be lost.
  /// A short answer is read where it is, since starting an isolate costs more than reading it.
  static int readAwayFrom = 256 * 1024;

  Future<Object?> _decode(http.Response response) async =>
      (await _decodeText(response)).$2;

  /// The answer's text and what its JSON says (null for an empty answer).
  Future<(String, Object?)> _decodeText(http.Response response) async {
    final bytes = response.bodyBytes;
    if (bytes.isEmpty) return ('', null);
    try {
      if (bytes.length < readAwayFrom) return _read(bytes);
      return await Isolate.run(() => _read(bytes));
    } on FormatException {
      throw ApiException(
        ApiFailure.badResponse,
        'the answer was not JSON',
        response.statusCode,
      );
    }
  }

  /// A kept answer read back, away from the screens when it is long (see [readAwayFrom]).
  static Future<Object?> _readKept(String body) async =>
      body.length < readAwayFrom
      ? jsonDecode(body)
      : await Isolate.run(() => jsonDecode(body));

  static (String, Object?) _read(Uint8List bytes) {
    final text = utf8.decode(bytes);
    return (text, jsonDecode(text));
  }

  /// Makes the request and turns every way it can fail into an [ApiException]. A good answer is returned as is.
  Future<http.Response> _checked(
    Future<http.Response> Function() request,
  ) async {
    if (Zone.current[_modeKey] == ReadMode.keptOnly) {
      throw const ApiException(ApiFailure.network, 'asked from the phone only');
    }
    final http.Response response;
    try {
      response = await request().timeout(timeout);
    } on TimeoutException {
      offline?.noteLink(ServerLink.unreachable);
      throw const ApiException(
        ApiFailure.timeout,
        'the server did not answer in time',
      );
    } on SocketException catch (e) {
      offline?.noteLink(ServerLink.unreachable);
      throw ApiException(ApiFailure.network, e.message);
    } on HandshakeException catch (e) {
      offline?.noteLink(ServerLink.unreachable);
      throw ApiException(ApiFailure.network, e.message);
    } on http.ClientException catch (e) {
      offline?.noteLink(ServerLink.unreachable);
      throw ApiException(ApiFailure.network, e.message);
    }
    final status = response.statusCode;
    // the server answered: with a failure of its own (5xx), or with anything else, a refusal included, which is the
    // server working (ADR-0122)
    offline?.noteLink(
      status >= 500 ? ServerLink.failing : ServerLink.answering,
    );
    if (status == 403) {
      throw ApiException(ApiFailure.forbidden, _errorText(response), status);
    }
    if (status == 401) {
      throw ApiException(ApiFailure.unauthorised, _errorText(response), status);
    }
    if (status == 429) {
      throw ApiException(ApiFailure.rateLimited, _errorText(response), status);
    }
    if (status < 200 || status >= 300) {
      throw ApiException(
        ApiFailure.server,
        _errorText(response),
        status,
        _bodyOf(response),
      );
    }
    return response;
  }

  Object? _bodyOf(http.Response response) {
    try {
      return jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      return null;
    }
  }

  /// The server's own words where it gave any: its errors are `{"error": "..."}`.
  String _errorText(http.Response response) {
    try {
      final body = jsonDecode(utf8.decode(response.bodyBytes));
      if (body is Map && body['error'] is String) {
        return body['error'] as String;
      }
    } on FormatException {
      // not JSON; fall through to the status line
    }
    return response.reasonPhrase ?? '';
  }

  void close() => _client.close();
}
