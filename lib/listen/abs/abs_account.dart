import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../../settings/server_url.dart';
import 'abs_client.dart';
import 'abs_flow.dart';
import 'abs_models.dart';
import 'abs_token_store.dart';
import 'gateway_abs_client.dart';
import 'pkce.dart';

/// Why the app will not even try to sign in to an address.
enum AbsRefusal {
  /// The address cannot be one.
  badAddress,

  /// Plain `http` to a host that is not on a private network: a password or code would cross the open
  /// internet in the clear.
  cleartext,
}

class AbsRefused implements Exception {
  const AbsRefused(this.why);
  final AbsRefusal why;
  @override
  String toString() => 'AbsRefused(${why.name})';
}

/// The Audiobookshelf server a Tippani account is signed in to: its address, who is signed in, and the
/// sign-in itself, by password or through the browser.
///
/// The tokens are kept in the vault ([AbsTokenStore]) and nowhere else. This object holds the address and the
/// user's name for the screens, and hands out a client that keeps the vault current when a token rotates.
class AbsAccount extends ChangeNotifier {
  AbsAccount({
    required this._tokens,
    required this._pending,
    required this._account,
    this.refresh,
    this.gateway,
    http.Client? httpClient,
    DateTime Function()? now,
    Pkce Function()? pkce,
  }) : _http = httpClient,
       _now = now ?? DateTime.now,
       _pkce = pkce ?? Pkce.generate;

  /// The address ABS is told to send the person back to. Only ABS's allowed-redirect list needs it.
  static const redirectUri = 'tippani://oauth/abs';

  /// Where a refresh is done when the native player service owns it (the account, and the access token that
  /// was refused). With none, the client refreshes for itself and writes the pair to the vault.
  final Future<AbsConnection> Function(String account, String stale)? refresh;

  /// The route through the Tippani server (ADR-0053). When it is on, [client] hands out a client that asks the server;
  /// when it is off, or not given, the phone's own sign-in is used as before.
  final AbsGateway? gateway;

  final AbsTokenStore _tokens;
  final AbsPendingStore _pending;
  final String Function() _account;
  final http.Client? _http;
  final DateTime Function() _now;
  final Pkce Function() _pkce;

  AbsConnection? _connection;
  bool _loaded = false;
  bool _busy = false;

  /// Whether the vault has been read yet.
  bool get loaded => _loaded;

  /// A sign-in or a sign-out is under way.
  bool get busy => _busy;

  /// This phone has its own direct Audiobookshelf sign-in. Only the direct sign-in screens and the code that
  /// handles its tokens ask this; "can Audiobookshelf be used at all" is [available] (ADR-0058).
  bool get signedIn => _connection != null;

  /// Audiobookshelf can be used: the phone has its own direct sign-in ([signedIn]) or the Tippani server's gateway is
  /// usable ([viaGateway], from the same kept status [client] chooses by). Every screen that shows or hides a
  /// listening feature asks this, never [signedIn], and rebuilds when this object notifies. It is the notion that
  /// stays when the phone's own sign-in is removed (ADR-0048).
  bool get available => signedIn || viaGateway;
  String? get serverUrl => _connection?.serverUrl;
  String? get username => _connection?.tokens.username;
  bool get isRoot => _connection?.tokens.isRoot ?? false;

  /// The account the vault entry is for. Switching Tippani account switches the entry.
  String get account => _account();

  /// Reads the sign-in for the account in use. Call again when the account changes.
  Future<void> load() async {
    try {
      _connection = await _tokens.read(account);
    } on Object {
      // a vault that cannot be read is the same as no sign-in: the person signs in again
      _connection = null;
    }
    _loaded = true;
    gateway
      ?..onChanged = notifyListeners
      ..reset()
      ..refresh().ignore();
    notifyListeners();
  }

  /// Whether calls now go through the Tippani server rather than this phone's own sign-in.
  bool get viaGateway => gateway?.active ?? false;

  /// The Audiobookshelf settings screen connected or disconnected: choose the route again now, so the change takes
  /// effect without restarting the app.
  Future<void> gatewayChanged() async {
    final g = gateway;
    if (g == null) return;
    g.onChanged = notifyListeners;
    await g.refresh(force: true);
  }

  AbsClient _client(String url, {AbsTokens? tokens}) => AbsClient(
    url,
    client: _http,
    tokens: tokens,
    onTokens: (t) async {
      final c = _connection;
      if (c == null || c.serverUrl != url) return;
      _connection = c.withTokens(t);
      await _tokens.write(account, _connection!);
    },
  );

  /// A client for the server the account is signed in to, or null when it is not. Through the Tippani server when
  /// that route is on ([gateway]); otherwise the phone's own sign-in, unchanged.
  AbsClient? client() {
    final g = gateway?.client();
    if (g != null) return g;
    final c = _connection;
    if (c == null) return null;
    final owner = refresh;
    if (owner == null) return _client(c.serverUrl, tokens: c.tokens);
    return AbsClient(
      c.serverUrl,
      client: _http,
      tokens: c.tokens,
      refresher: (stale) async {
        final fresh = await owner(account, stale.access);
        _connection = fresh;
        return fresh.tokens;
      },
    );
  }

  /// The address as the app will use it. Throws [AbsRefused] for one it will not talk to.
  static String checkedAddress(String typed) {
    final url = normaliseServerUrl(typed);
    if (url == null) throw const AbsRefused(AbsRefusal.badAddress);
    if (isRiskyCleartext(url)) throw const AbsRefused(AbsRefusal.cleartext);
    return url;
  }

  /// Asks the server what it is and how a person may sign in. Sends no credential.
  Future<({String url, AbsStatus status})> check(String typed) async {
    final url = checkedAddress(typed);
    final c = _client(url);
    try {
      return (url: url, status: await c.status());
    } finally {
      c.close();
    }
  }

  Future<void> _adopt(String url, AbsTokens t) async {
    _connection = AbsConnection(serverUrl: url, tokens: t);
    await _tokens.write(account, _connection!);
    await _pending.clear();
  }

  Future<T> _guard<T>(Future<T> Function() run) async {
    _busy = true;
    notifyListeners();
    try {
      return await run();
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  /// Signs in with a username and password. One attempt: ABS counts failed logins in one bucket for every
  /// client, so nothing here retries.
  Future<void> signInWithPassword(
    String typedAddress,
    String username,
    String password,
  ) => _guard(() async {
    final url = checkedAddress(typedAddress);
    final c = _client(url);
    try {
      await _adopt(url, await c.loginWithPassword(username, password));
    } finally {
      c.close();
    }
  });

  /// Starts a browser sign-in and returns the address to open. The flow is kept until the link comes back
  /// or ten minutes pass.
  Future<Uri> beginBrowserSignIn(String typedAddress) => _guard(() async {
    final url = checkedAddress(typedAddress);
    final pair = _pkce();
    final c = _client(url);
    try {
      final start = await c.startOpenId(
        redirectUri: redirectUri,
        state: pair.state,
        challenge: pair.challenge,
      );
      await _pending.write(
        AbsPendingFlow(
          serverUrl: url,
          state: pair.state,
          verifier: pair.verifier,
          cookie: start.cookie,
          startedAt: _now().millisecondsSinceEpoch,
        ),
      );
      return start.authorizeUrl;
    } finally {
      c.close();
    }
  });

  /// Whether this link is the one this feature handles at all, whatever it carries.
  static bool isReturnLink(Uri link) =>
      link.scheme == 'tippani' && link.host == 'oauth' && link.path == '/abs';

  /// Takes the link the browser sent the person back with. It is used only while a flow this app started is
  /// pending, not yet expired, and only when its `state` is the one that was sent; anything else is ignored
  /// and returns false, because another app can claim the same scheme and send a code of its own.
  Future<bool> handleReturnLink(Uri link) async {
    if (!isReturnLink(link)) return false;
    final flow = await _pending.read();
    if (flow == null) return false;
    if (flow.expired(_now())) {
      await _pending.clear();
      return false;
    }
    final code = link.queryParameters['code'];
    final state = link.queryParameters['state'];
    if (state == null || state != flow.state) return false;
    if (code == null || code.isEmpty) {
      // the identity provider said no: the flow is over
      await _pending.clear();
      return false;
    }
    await _guard(() async {
      final c = _client(flow.serverUrl);
      try {
        final t = await c.finishOpenId(
          code: code,
          state: state,
          verifier: flow.verifier,
          cookie: flow.cookie,
        );
        await _adopt(flow.serverUrl, t);
      } on AbsException {
        // a code can be used once, so the flow is spent whether or not it worked
        await _pending.clear();
        rethrow;
      } finally {
        c.close();
      }
    });
    return true;
  }

  /// Whether a browser sign-in is waiting for its link.
  Future<bool> awaitingReturn() async {
    final f = await _pending.read();
    return f != null && !f.expired(_now());
  }

  /// Forgets the sign-in on this phone. The server's own session is left to expire.
  Future<void> signOut() => _guard(() async {
    await _tokens.clear(account);
    await _pending.clear();
    _connection = null;
  });
}
