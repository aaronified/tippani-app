/// The calls the app makes to the Tippani server about the reader's Audiobookshelf (Tippani ADR-0938, ADR-0939).
///
/// The server holds the Audiobookshelf sign-in. The app connects, chooses libraries and starts a sync through the
/// routes here, and asks for a short-lived access token when it needs to fetch audio, downloads or covers straight
/// from Audiobookshelf. Nothing here is cached: a status or a token read back from the phone's kept copy would show a
/// connection that is gone, or hand out a token that has run out.
library;

import 'api_client.dart';
import 'capabilities.dart';
import 'gateway_connection.dart';

/// The server feature that says the gateway routes exist (API revision 15).
const String absGatewayFeature = 'abs-gateway';

/// Whether this server can be connected to Audiobookshelf from the app, and have the app browse and play through it.
bool serverHasAbsGateway(Capabilities? capabilities) =>
    capabilities?.has(absGatewayFeature) ?? false;

/// `GET /integrations/abs`: what is connected and what the last sync did.
class AbsConnection implements GatewayConnection {
  const AbsConnection({
    required this.connected,
    required this.offline,
    required this.address,
    required this.username,
    required this.needsLogin,
    required this.libraries,
    required this.lastRunAt,
    required this.lastOutcome,
    required this.lastMessage,
    required this.linked,
    required this.missing,
    required this.syncing,
  });

  @override
  final bool connected;

  /// The server is in offline mode and will not contact Audiobookshelf.
  @override
  final bool offline;
  @override
  final String address;
  @override
  final String username;

  /// Audiobookshelf stopped accepting the saved sign-in: the password is needed again.
  @override
  final bool needsLogin;

  /// The ids of the libraries chosen.
  final List<String> libraries;
  @override
  final String lastRunAt;
  @override
  final String lastOutcome;
  @override
  final String lastMessage;
  final int linked;
  final int missing;
  @override
  final bool syncing;

  static AbsConnection? fromJson(Object? json) {
    if (json is! Map) return null;
    String s(String k) => json[k] is String ? json[k] as String : '';
    int n(String k) => json[k] is num ? (json[k] as num).toInt() : 0;
    bool b(String k) => json[k] == true;
    final libs = json['libraries'];
    return AbsConnection(
      connected: b('connected'),
      offline: b('offline'),
      address: s('address'),
      username: s('username'),
      needsLogin: b('needs_login'),
      libraries: libs is List ? libs.whereType<String>().toList() : const [],
      lastRunAt: s('last_run_at'),
      lastOutcome: s('last_outcome'),
      lastMessage: s('last_message'),
      linked: n('linked'),
      missing: n('missing'),
      syncing: b('syncing'),
    );
  }
}

/// One library on Audiobookshelf, and whether the reader chose it.
class AbsLibraryChoice {
  const AbsLibraryChoice({
    required this.id,
    required this.name,
    required this.chosen,
  });

  final String id;
  final String name;
  final bool chosen;

  static List<AbsLibraryChoice> listFromJson(Object? json) {
    final raw = json is Map ? json['libraries'] : null;
    if (raw is! List) return const [];
    return [
      for (final l in raw)
        if (l is Map && l['id'] is String)
          AbsLibraryChoice(
            id: l['id'] as String,
            name: l['name'] is String ? l['name'] as String : '',
            chosen: l['chosen'] == true,
          ),
    ];
  }
}

/// `GET /integrations/abs/token`: where Audiobookshelf is, and a token for the bytes. Never the refresh token.
class AbsGatewayToken {
  const AbsGatewayToken({
    required this.address,
    required this.accessToken,
    required this.expiresAt,
  });

  final String address;
  final String accessToken;

  /// When the token runs out, or null when the server could not tell.
  final DateTime? expiresAt;

  /// Whether to ask for a new one: it has run out or has under a minute left. A token with no known expiry is kept
  /// until Audiobookshelf refuses it.
  bool needsRefresh(DateTime now) =>
      expiresAt != null &&
      expiresAt!.difference(now) < const Duration(minutes: 1);

  static AbsGatewayToken? fromJson(Object? json) {
    if (json is! Map) return null;
    final address = json['address'];
    final token = json['access_token'];
    if (address is! String || token is! String || token.isEmpty) return null;
    final at = json['expires_at'];
    return AbsGatewayToken(
      address: address,
      accessToken: token,
      expiresAt: at is String ? DateTime.tryParse(at) : null,
    );
  }
}

/// The server's routes for the reader's Audiobookshelf. The client is the signed-in [ApiClient]; a refusal comes back as
/// the [ApiException] the client throws, with the server's own words.
class AbsGatewayApi {
  const AbsGatewayApi(this._client);

  final ApiClient _client;

  Future<AbsConnection> status() async {
    final c = AbsConnection.fromJson(
      await _client.getJsonLive('/integrations/abs'),
    );
    if (c == null) throw const FormatException('no Audiobookshelf status');
    return c;
  }

  /// Signs the server in to Audiobookshelf. The password is used once by the server and not kept.
  Future<AbsConnection> connect({
    required String address,
    required String username,
    required String password,
  }) async {
    final c = AbsConnection.fromJson(
      await _client.putJson('/integrations/abs', {
        'address': address,
        'username': username,
        'password': password,
      }),
    );
    if (c == null) throw const FormatException('no Audiobookshelf status');
    return c;
  }

  /// Removes the connection. The books and their progress stay.
  Future<void> disconnect() async {
    await _client.delete('/integrations/abs');
  }

  Future<List<AbsLibraryChoice>> libraries() async =>
      AbsLibraryChoice.listFromJson(
        await _client.getJsonLive('/integrations/abs/libraries'),
      );

  /// Chooses the libraries to bring in. Does not start a sync by itself.
  Future<AbsConnection> chooseLibraries(List<String> ids) async {
    final c = AbsConnection.fromJson(
      await _client.putJson('/integrations/abs/libraries', {'libraries': ids}),
    );
    if (c == null) throw const FormatException('no Audiobookshelf status');
    return c;
  }

  /// Queues a sync as a server job and returns at once with the job's id.
  Future<int?> syncNow() async {
    final j = await _client.postJson('/integrations/abs/sync', const {});
    return j is Map && j['job_id'] is int ? j['job_id'] as int : null;
  }

  Future<AbsGatewayToken> token() async {
    final t = AbsGatewayToken.fromJson(
      await _client.getJsonLive('/integrations/abs/token'),
    );
    if (t == null) throw const FormatException('no Audiobookshelf token');
    return t;
  }
}
