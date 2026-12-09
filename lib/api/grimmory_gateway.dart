/// The calls the app makes to the Tippani server about the reader's Grimmory (Tippani ADR-0954 to ADR-0958).
///
/// The server holds the Grimmory sign-in, pulls its books, file types, covers, ratings and notes, and can send ratings and
/// reading state back. The app connects, chooses libraries, starts a sync and sets the two ratings settings through the
/// routes here. Nothing is cached: a status read back from the phone's kept copy would show a connection that is gone.
library;

import 'abs_gateway.dart' show AbsLibraryChoice;
import 'api_client.dart';
import 'capabilities.dart';

/// The server feature that says the Grimmory routes exist.
const String grimmoryFeature = 'grimmory-sync';

/// Whether this server can be connected to Grimmory from the app.
bool serverHasGrimmory(Capabilities? capabilities) =>
    capabilities?.has(grimmoryFeature) ?? false;

/// One library on Grimmory, and whether the reader chose it. The same shape as an Audiobookshelf library.
typedef GrimmoryLibraryChoice = AbsLibraryChoice;

/// `GET /integrations/grimmory`: what is connected, what the last sync did, and the two ratings settings.
class GrimmoryConnection {
  const GrimmoryConnection({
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
    required this.ratingScale,
    required this.ratingWords,
    required this.push,
    required this.pushWords,
  });

  final bool connected;

  /// The server is in offline mode and will not contact Grimmory.
  final bool offline;
  final String address;
  final String username;

  /// Grimmory stopped accepting the saved sign-in: the password is needed again.
  final bool needsLogin;

  /// The ids of the libraries chosen.
  final List<String> libraries;
  final String lastRunAt;
  final String lastOutcome;

  /// The last sync's own words: what it did, or why it stopped, or why sending was switched off.
  final String lastMessage;
  final int linked;
  final int missing;
  final bool syncing;

  /// How many stars Grimmory's own rating counts to: 0 (not said), 5 or 10.
  final int ratingScale;

  /// The server's words about which Grimmory rating a book inherits at this scale.
  final String ratingWords;

  /// Whether the server sends the reader's reading state and book ratings to Grimmory at each sync.
  final bool push;

  /// The server's words about what the switch does in its present state.
  final String pushWords;

  GrimmoryConnection withSettings({int? ratingScale, bool? push}) =>
      GrimmoryConnection(
        connected: connected,
        offline: offline,
        address: address,
        username: username,
        needsLogin: needsLogin,
        libraries: libraries,
        lastRunAt: lastRunAt,
        lastOutcome: lastOutcome,
        lastMessage: lastMessage,
        linked: linked,
        missing: missing,
        syncing: syncing,
        ratingScale: ratingScale ?? this.ratingScale,
        ratingWords: ratingWords,
        push: push ?? this.push,
        pushWords: pushWords,
      );

  static GrimmoryConnection? fromJson(Object? json) {
    if (json is! Map) return null;
    String s(String k) => json[k] is String ? json[k] as String : '';
    int n(String k) => json[k] is num ? (json[k] as num).toInt() : 0;
    bool b(String k) => json[k] == true;
    final libs = json['libraries'];
    return GrimmoryConnection(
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
      ratingScale: n('rating_scale'),
      ratingWords: s('rating_words'),
      push: b('push'),
      pushWords: s('push_words'),
    );
  }
}

/// The server's routes for the reader's Grimmory. The client is the signed-in [ApiClient]; a refusal comes back as the
/// [ApiException] the client throws, with the server's own words.
class GrimmoryGatewayApi {
  const GrimmoryGatewayApi(this._client);

  final ApiClient _client;

  Future<GrimmoryConnection> status() async {
    final c = GrimmoryConnection.fromJson(
      await _client.getJsonLive('/integrations/grimmory'),
    );
    if (c == null) throw const FormatException('no Grimmory status');
    return c;
  }

  /// Signs the server in to Grimmory. The password is used once by the server and not kept.
  Future<GrimmoryConnection> connect({
    required String address,
    required String username,
    required String password,
  }) async {
    final c = GrimmoryConnection.fromJson(
      await _client.putJson('/integrations/grimmory', {
        'address': address,
        'username': username,
        'password': password,
      }),
    );
    if (c == null) throw const FormatException('no Grimmory status');
    return c;
  }

  /// Removes the connection. The books, ratings and notes stay.
  Future<void> disconnect() async {
    await _client.delete('/integrations/grimmory');
  }

  Future<List<GrimmoryLibraryChoice>> libraries() async =>
      AbsLibraryChoice.listFromJson(
        await _client.getJsonLive('/integrations/grimmory/libraries'),
      );

  /// Chooses the libraries to bring in. Does not start a sync by itself.
  Future<GrimmoryConnection> chooseLibraries(List<String> ids) async {
    final c = GrimmoryConnection.fromJson(
      await _client.putJson('/integrations/grimmory/libraries', {
        'libraries': ids,
      }),
    );
    if (c == null) throw const FormatException('no Grimmory status');
    return c;
  }

  /// Queues a sync as a server job and returns at once with the job's id.
  Future<int?> syncNow() async {
    final j = await _client.postJson('/integrations/grimmory/sync', const {});
    return j is Map && j['job_id'] is int ? j['job_id'] as int : null;
  }

  /// Sets how many stars Grimmory counts to (0, 5 or 10) and/or whether the server sends to Grimmory. A key left out keeps
  /// its setting. Answers with the status, which carries the server's words for both.
  Future<GrimmoryConnection> saveSettings({
    int? ratingScale,
    bool? push,
  }) async {
    final c = GrimmoryConnection.fromJson(
      await _client.patchJson('/integrations/grimmory', {
        'rating_scale': ?ratingScale,
        'push': ?push,
      }),
    );
    if (c == null) throw const FormatException('no Grimmory status');
    return c;
  }
}
