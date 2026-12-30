/// The one door the phone's own lookups go out through (ADR-0156).
///
/// NOTHING THAT COULD HOLD A SECRET GETS OUT OF HERE IN WORDS. A TMDB key travels in the address and cookies and keys
/// in headers, so an error carries a kind and a status and never an address, a header or a body, and nothing here logs.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

/// What went wrong with one request.
enum LookupFailure {
  /// No answer at all: no network, a name that did not resolve, a refused connection.
  offline,
  timeout,

  /// The answer was a status that is not an answer.
  status,

  /// More bytes than the request allows.
  tooLarge,

  /// An answer that cannot be read.
  unreadable,

  /// The source refused the key.
  auth,

  /// The source's free allowance is used up (Google Books' 429).
  quota,
}

class LookupError implements Exception {
  const LookupError(this.failure, {this.status});

  final LookupFailure failure;
  final int? status;

  /// Whether the phone never reached the source, as against being refused by it.
  bool get unreached =>
      failure == LookupFailure.offline || failure == LookupFailure.timeout;

  @override
  String toString() =>
      'LookupError(${failure.name}${status == null ? '' : ' $status'})';
}

/// One answer: the status, the body (never longer than asked for) and the two headers anything reads.
class LookupAnswer {
  const LookupAnswer({
    required this.status,
    required this.bytes,
    this.contentType = '',
    this.contentLength,
    this.retryAfter = const Duration(seconds: 1),
  });

  final int status;
  final Uint8List bytes;
  final String contentType;
  final int? contentLength;

  /// How long a busy source says to wait before it is asked again (`Retry-After`); a second where it does not say. A
  /// wait longer than [maxRetryWait] is not waited for.
  final Duration retryAfter;

  static const maxRetryWait = Duration(seconds: 5);

  /// Whether the source is busy rather than refusing: worth asking again.
  bool get busy => status == 429 || status == 503;

  String get text => utf8.decode(bytes, allowMalformed: true);

  /// The body as JSON; [LookupFailure.unreadable] when it is not.
  Object? get json {
    try {
      return jsonDecode(utf8.decode(bytes));
    } on FormatException {
      throw const LookupError(LookupFailure.unreadable);
    }
  }
}

class LookupHttp {
  LookupHttp(this._client, {this.timeout = const Duration(seconds: 10)});

  final http.Client _client;
  final Duration timeout;

  /// A plain app name: nothing about the reader, the account or the server goes out.
  static const userAgent = 'Tippani/1.0';

  /// What the server sends Amazon, Google's results page and Letterboxd, which answer a program with a wall.
  static const browserAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/122.0 Safari/537.36';

  static const maxJson = 4 << 20;
  static const maxPage = 3 << 20;
  static const maxImage = 10 << 20;

  /// Headers that must not follow a redirect to another host.
  static const _secret = {'cookie', 'authorization', 'client-id'};

  Future<LookupAnswer> get(
    Uri url, {
    Map<String, String> headers = const {},
    int maxBytes = maxJson,
    bool cut = false,
    int redirects = 5,
    bool Function(Uri)? allow,
    bool patient = false,
  }) => _patiently(
    patient,
    () => _send(
      'GET',
      url,
      headers: headers,
      maxBytes: maxBytes,
      cut: cut,
      redirects: redirects,
      allow: allow,
    ),
  );

  Future<LookupAnswer> head(Uri url) =>
      _send('HEAD', url, maxBytes: 0, cut: true);

  /// A POST is never redirected: its body holds a key.
  Future<LookupAnswer> post(
    Uri url, {
    required String body,
    Map<String, String> headers = const {},
    bool patient = false,
  }) => _patiently(
    patient,
    () => _send('POST', url, headers: headers, body: body, redirects: 0),
  );

  /// With [patient], a busy answer is asked again up to twice, after the wait the source asks for. One asking for more
  /// than [LookupAnswer.maxRetryWait] stands at once: asking sooner than asked would only be refused twice more.
  Future<LookupAnswer> _patiently(
    bool patient,
    Future<LookupAnswer> Function() ask,
  ) async {
    for (var tried = 0; ; tried++) {
      final answer = await ask();
      if (!patient ||
          !answer.busy ||
          tried == 2 ||
          answer.retryAfter > LookupAnswer.maxRetryWait) {
        return answer;
      }
      await Future<void>.delayed(answer.retryAfter);
    }
  }

  static Duration _retryAfter(String? header) {
    final said = header?.trim() ?? '';
    var wait = const Duration(seconds: 1);
    final seconds = int.tryParse(said);
    if (seconds != null && seconds >= 0) {
      // bounded, so that no number of seconds overflows a Duration
      wait = Duration(seconds: seconds > 86400 ? 86400 : seconds);
    } else if (said.isNotEmpty) {
      try {
        wait = HttpDate.parse(said).difference(DateTime.now());
      } on Exception {
        // not a date either: the second stands
      }
    }
    return wait.isNegative ? Duration.zero : wait;
  }

  Future<LookupAnswer> _send(
    String method,
    Uri url, {
    Map<String, String> headers = const {},
    String? body,
    int maxBytes = maxJson,
    bool cut = false,
    int redirects = 0,
    bool Function(Uri)? allow,
  }) async {
    var at = url;
    var send = {'User-Agent': userAgent, ...headers};
    for (var hop = 0; ; hop++) {
      if (allow != null && !allow(at)) {
        throw const LookupError(LookupFailure.unreadable);
      }
      final http.StreamedResponse answer;
      try {
        final request = http.Request(method, at)
          ..followRedirects = false
          ..headers.addAll(send);
        if (body != null) request.bodyBytes = utf8.encode(body);
        answer = await _client.send(request).timeout(timeout);
      } on TimeoutException {
        throw const LookupError(LookupFailure.timeout);
      } on Object {
        // the exception's own words hold the address, so they go no further
        throw const LookupError(LookupFailure.offline);
      }
      final status = answer.statusCode;
      final to = answer.headers['location'];
      if (const {301, 302, 303, 307, 308}.contains(status) && to != null) {
        if (hop >= redirects) {
          throw LookupError(LookupFailure.status, status: status);
        }
        unawaited(answer.stream.drain<void>().catchError((Object _) {}));
        final Uri next;
        try {
          next = at.resolve(to);
        } on FormatException {
          throw const LookupError(LookupFailure.unreadable);
        }
        if (next.scheme != 'https' && next.scheme != at.scheme) {
          throw const LookupError(LookupFailure.unreadable);
        }
        if (next.host != at.host) {
          send = {
            for (final e in send.entries)
              if (!_secret.contains(e.key.toLowerCase())) e.key: e.value,
          };
        }
        at = next;
        continue;
      }
      return LookupAnswer(
        status: status,
        bytes: method == 'HEAD'
            ? Uint8List(0)
            : await _read(answer, maxBytes, cut),
        contentType: answer.headers['content-type'] ?? '',
        contentLength:
            int.tryParse(answer.headers['content-length'] ?? '') ??
            answer.contentLength,
        retryAfter: _retryAfter(answer.headers['retry-after']),
      );
    }
  }

  /// The body up to [max] bytes: a longer one is cut there when [cut] (a page read for what is in it), else refused.
  Future<Uint8List> _read(
    http.StreamedResponse answer,
    int max,
    bool cut,
  ) async {
    final out = BytesBuilder(copy: false);
    try {
      await for (final chunk in answer.stream.timeout(timeout)) {
        if (out.length + chunk.length > max) {
          if (!cut) throw const LookupError(LookupFailure.tooLarge);
          out.add(chunk.sublist(0, max - out.length));
          break;
        }
        out.add(chunk);
      }
    } on LookupError {
      rethrow;
    } on TimeoutException {
      throw const LookupError(LookupFailure.timeout);
    } on SocketException {
      throw const LookupError(LookupFailure.offline);
    } on Object {
      throw const LookupError(LookupFailure.offline);
    }
    return out.takeBytes();
  }
}
