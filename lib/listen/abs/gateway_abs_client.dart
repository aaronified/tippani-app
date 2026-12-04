import 'dart:async';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../../api/abs_gateway.dart';
import '../../api/api_client.dart';
import '../../api/capabilities.dart';
import 'abs_client.dart';
import 'abs_models.dart';

/// Runs one call with the signed-in Tippani [ApiClient] (the paired phone's own; a refused device token unpairs the
/// phone, as everywhere). Throws an [ApiException] when the phone is not paired.
typedef AbsApiRun = Future<T> Function<T>(
  Future<T> Function(ApiClient client) run,
);

/// The words of an [AbsFailure] for a failure of the Tippani server's gateway. The server answers `{error}` in plain
/// words and the screens already handle an [AbsException], so this maps the one onto the other and keeps the words
/// as the detail.
///
/// - 409 is the server saying Audiobookshelf is not connected or needs the password again: [AbsFailure.unauthorised],
///   which every screen already shows as "sign in again".
/// - 502 is Audiobookshelf not answering through the server, or refusing it: [AbsFailure.server].
AbsException absExceptionFor(ApiException e) {
  final failure = switch (e.failure) {
    ApiFailure.network => AbsFailure.network,
    ApiFailure.timeout => AbsFailure.timeout,
    ApiFailure.unauthorised => AbsFailure.unauthorised,
    ApiFailure.forbidden => AbsFailure.forbidden,
    ApiFailure.rateLimited => AbsFailure.rateLimited,
    ApiFailure.badResponse => AbsFailure.badResponse,
    ApiFailure.server => switch (e.status) {
      409 => AbsFailure.unauthorised,
      404 => AbsFailure.notFound,
      final s? when s >= 500 => AbsFailure.server,
      _ => AbsFailure.badResponse,
    },
  };
  return AbsException(failure, e.detail);
}

/// Whether the phone should reach Audiobookshelf through the Tippani server, and the short-lived token for the bytes
/// that still go straight to Audiobookshelf (ADR-0053).
///
/// The choice is the server's `abs-gateway` feature AND a connection that is on and not asking for the password
/// again (and not in offline mode, when the server will not contact Audiobookshelf). It is read from the server and kept
/// for [statusTtl], so a call does not cost a status request; [refresh] reads it again at once (when the settings
/// screen connects or disconnects). [client] answers from what is kept and never waits, so the first call after the
/// app starts takes the old direct path while the first answer is on its way.
///
/// The token is kept in memory until a minute before it runs out and is never written anywhere.
class AbsGateway {
  AbsGateway({
    required this.run,
    required this.capabilities,
    this.httpClient,
    this.statusTtl = const Duration(seconds: 60),
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final AbsApiRun run;

  /// What the server said it can do, or null when it has not been asked yet.
  final Capabilities? Function() capabilities;

  /// The client for the byte calls that go to Audiobookshelf. Shared, so it is not closed with a [GatewayAbsClient].
  final http.Client? httpClient;
  final Duration statusTtl;
  final DateTime Function() _now;

  /// Called when the choice flips between the gateway and the direct path.
  void Function()? onChanged;

  bool _use = false;
  String? _address;
  DateTime? _decidedAt;
  Future<void>? _deciding;
  AbsGatewayToken? _token;
  Future<AbsGatewayToken>? _fetching;

  /// Whether calls go through the server now, as last read.
  bool get active => _use;

  /// Where Audiobookshelf is, as the server last said.
  String? get address => _address;

  /// A client for the gateway, or null when the direct path is the one to use. Never waits: an old or missing answer
  /// starts a quiet re-read and the last answer is used meanwhile.
  GatewayAbsClient? client() {
    final at = _decidedAt;
    if (at == null || _now().difference(at) >= statusTtl) {
      unawaited(refresh());
    }
    return _use ? GatewayAbsClient(this, client: httpClient) : null;
  }

  /// Reads the choice from the server now. A server that cannot be asked, or that has no gateway, is the direct path.
  /// Two calls at once share one read; [force] asks again even when an answer is fresh.
  Future<void> refresh({bool force = false}) {
    if (force) _token = null;
    final running = _deciding;
    if (running != null) return running;
    final at = _decidedAt;
    if (!force && at != null && _now().difference(at) < statusTtl) {
      return Future.value();
    }
    final f = _decide();
    _deciding = f;
    return f.whenComplete(() => _deciding = null);
  }

  /// Forgets the answer and the token (another Tippani account, or the server changed).
  void reset() {
    _use = false;
    _address = null;
    _decidedAt = null;
    _token = null;
  }

  Future<void> _decide() async {
    var use = false;
    String? address;
    try {
      if (serverHasAbsGateway(capabilities())) {
        final s = await run((c) => AbsGatewayApi(c).status());
        use = s.connected && !s.needsLogin && !s.offline;
        address = s.address.isEmpty ? null : s.address;
      }
    } on Object {
      // cannot be asked now: the direct path stays the way until the next read
      use = false;
    }
    final changed = use != _use;
    _use = use;
    _address = use ? address : null;
    _decidedAt = _now();
    if (!use) _token = null;
    if (changed) onChanged?.call();
  }

  /// A call came back 409: the server says Audiobookshelf needs signing in. Choose again without waiting.
  void noteNeedsLogin() => unawaited(refresh(force: true));

  /// A token with at least a minute left. [renew] throws the kept one away first (Audiobookshelf refused it).
  Future<AbsGatewayToken> token({bool renew = false}) {
    final kept = _token;
    if (!renew && kept != null && !kept.needsRefresh(_now())) {
      return Future.value(kept);
    }
    final running = _fetching;
    if (running != null) return running;
    final f = () async {
      try {
        final t = await run((c) => AbsGatewayApi(c).token());
        _token = t;
        _address = t.address.isEmpty ? _address : t.address;
        return t;
      } on ApiException catch (e) {
        if (e.status == 409) noteNeedsLogin();
        throw absExceptionFor(e);
      } on FormatException {
        throw const AbsException(AbsFailure.badResponse, 'no token');
      }
    }();
    _fetching = f;
    return f.whenComplete(() => _fetching = null);
  }

  /// The token as kept, with no check and no request, or null.
  AbsGatewayToken? get keptToken => _token;
}

/// A drop-in for [AbsClient] whose control calls go to the Tippani server and whose byte calls go to Audiobookshelf.
///
/// Browse, play sessions, bookmarks and progress ask the server at `/integrations/abs/api/...` with the same path,
/// query and body Audiobookshelf takes, and the answer is Audiobookshelf's own JSON, so every parser in [AbsClient]
/// is used unchanged. The audio, the covers and the downloads are fetched from Audiobookshelf itself at the address the
/// server gives, with the short-lived token from [AbsGateway]; that token is refreshed when it is about to run out
/// and once more when Audiobookshelf refuses it. The phone's own Audiobookshelf tokens are never used here, so none
/// can reach the Tippani server.
class GatewayAbsClient extends AbsClient {
  GatewayAbsClient(AbsGateway gateway, {http.Client? client})
    : this._(gateway, client, client ?? http.Client());

  GatewayAbsClient._(this._gateway, http.Client? given, this._abs)
    : _owned = given == null,
      super(_gateway.address ?? '', client: _abs);

  final AbsGateway _gateway;
  final http.Client _abs;
  final bool _owned;

  @override
  AbsTokens? get tokens => null;

  /// The gateway holds the sign-in, so there is nothing for the phone to be signed out of.
  @override
  bool get signedIn => true;

  String get _address =>
      (_gateway.address ?? '').replaceAll(RegExp(r'/+$'), '');

  @override
  Future<Object?> authed(
    String method,
    String path, {
    Map<String, String>? query,
    Object? body,
  }) async {
    final target = Uri(
      path: '/integrations/abs$path',
      queryParameters: query == null || query.isEmpty ? null : query,
    ).toString();
    try {
      return await _gateway.run((c) => c.relay(method, target, body: body));
    } on ApiException catch (e) {
      if (e.status == 409) _gateway.noteNeedsLogin();
      throw absExceptionFor(e);
    }
  }

  @override
  Uri coverUri(String itemId, {int width = 400, int? stamp}) =>
      Uri.parse('$_address/api/items/$itemId/cover').replace(
        queryParameters: {
          'width': '$width',
          'format': 'webp',
          if (stamp != null) 'ts': '$stamp',
        },
      );

  @override
  Uri streamUri(String contentUrl) => Uri.parse('$_address$contentUrl');

  /// The headers that let a player fetch audio from Audiobookshelf, with a token that has time left.
  Future<Map<String, String>> authHeaders() async => {
    'Authorization': 'Bearer ${(await _gateway.token()).accessToken}',
  };

  /// The headers from the token already kept. Call [authHeaders] first when none has been fetched yet.
  @override
  Map<String, String> streamHeaders() {
    final t = _gateway.keptToken;
    if (t == null) {
      throw const AbsException(AbsFailure.unauthorised, 'no token fetched yet');
    }
    return {'Authorization': 'Bearer ${t.accessToken}'};
  }

  /// A GET straight from Audiobookshelf with the short-lived token. A 401 gets a new token and one more try.
  Future<http.Response> getFromAbs(Uri url) async {
    Future<http.Response> once(AbsGatewayToken t) => _abs
        .get(url, headers: {'Authorization': 'Bearer ${t.accessToken}'})
        .timeout(timeout);
    try {
      var r = await once(await _gateway.token());
      if (r.statusCode == 401) {
        r = await once(await _gateway.token(renew: true));
      }
      return r;
    } on TimeoutException {
      throw const AbsException(AbsFailure.timeout);
    } on http.ClientException catch (e) {
      throw AbsException(AbsFailure.network, e.message);
    }
  }

  @override
  Future<Uint8List?> coverBytes(String itemId, {int width = 400}) async {
    try {
      final r = await getFromAbs(coverUri(itemId, width: width));
      if (r.statusCode == 200 && r.bodyBytes.isNotEmpty) return r.bodyBytes;
    } on Object {
      // no cover this time: the next opening asks again
    }
    return null;
  }

  @override
  Future<AbsTokens> refreshNow() async {
    final t = await _gateway.token(renew: true);
    return AbsTokens(
      access: t.accessToken,
      refresh: '',
      userId: '',
      username: '',
    );
  }

  @override
  Future<AbsStatus> status() => throw UnsupportedError('use the server');

  @override
  Future<AbsTokens> loginWithPassword(String username, String password) =>
      throw UnsupportedError('the server holds the sign-in');

  @override
  Future<AbsTokens> finishOpenId({
    required String code,
    required String state,
    required String verifier,
    required String cookie,
  }) => throw UnsupportedError('the server holds the sign-in');

  @override
  Future<AbsOpenIdStart> startOpenId({
    required String redirectUri,
    required String state,
    required String challenge,
  }) => throw UnsupportedError('the server holds the sign-in');

  @override
  void close() {
    if (_owned) _abs.close();
  }
}
