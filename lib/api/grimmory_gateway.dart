/// The calls the app makes to the Tippani server about the reader's Grimmory (Tippani ADR-0954 to ADR-0958).
///
/// The server holds the Grimmory sign-in, pulls its books, file types, covers, ratings and notes, and can send ratings and
/// reading state back. The app connects, chooses libraries, starts a sync and sets the two ratings settings through the
/// routes here. Nothing is cached: a status read back from the phone's kept copy would show a connection that is gone.
library;

import 'abs_gateway.dart' show AbsLibraryChoice;
import 'api_client.dart';
import 'capabilities.dart';
import 'gateway_connection.dart';

/// The server feature that says the Grimmory routes exist.
const String grimmoryFeature = 'grimmory-sync';

/// Whether this server can be connected to Grimmory from the app.
bool serverHasGrimmory(Capabilities? capabilities) =>
    capabilities?.has(grimmoryFeature) ?? false;

/// The server feature that says it can hand out a book's file from Grimmory (Tippani ADR-0968).
const String grimmoryFilesFeature = 'grimmory-files';

/// The server feature that says it can make a read-only login on Grimmory's database and read from it (Tippani ADR-0964).
const String grimmoryDatabaseFeature = 'grimmory-database';

/// Whether this server can read Grimmory's database.
bool serverHasGrimmoryDatabase(Capabilities? capabilities) =>
    capabilities?.has(grimmoryDatabaseFeature) ?? false;

/// What the database setup form starts with for the port and the name: MariaDB's usual port and Grimmory's own database
/// name. The address is the reader's to give, as for any arr app; the screen starts it as the host of the Grimmory
/// address, and nothing here names a container. All three are sent with every setup.
const int grimmoryDatabasePort = 3306;
const String grimmoryDatabaseName = 'grimmory';

/// The three states of the database setup, as the server says them (`db_state`).
const String grimmoryDbNotSetUp = 'not_set_up';
const String grimmoryDbReady = 'ready';
const String grimmoryDbFailed = 'failed';

/// One library on Grimmory, and whether the reader chose it. The same shape as an Audiobookshelf library.
typedef GrimmoryLibraryChoice = AbsLibraryChoice;

/// `GET /integrations/grimmory`: what is connected, what the last sync did, and the two ratings settings.
class GrimmoryConnection implements GatewayConnection {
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
    this.dbState = '',
    this.dbWords = '',
    this.dbHost = '',
    this.dbPort = 0,
    this.dbName = '',
    this.dbUser = '',
    this.words = '',
  });

  @override
  final bool connected;

  /// The server is in offline mode and will not contact Grimmory.
  @override
  final bool offline;
  @override
  final String address;
  @override
  final String username;

  /// Grimmory stopped accepting the saved sign-in: the password is needed again.
  @override
  final bool needsLogin;

  /// The ids of the libraries chosen.
  final List<String> libraries;
  @override
  final String lastRunAt;
  @override
  final String lastOutcome;

  /// The last sync's own words: what it did, or why it stopped, or why sending was switched off.
  @override
  final String lastMessage;
  final int linked;
  final int missing;
  @override
  final bool syncing;

  /// How many stars Grimmory's own rating counts to: 0 (not said), 5 or 10.
  final int ratingScale;

  /// The server's words about which Grimmory rating a book inherits at this scale.
  final String ratingWords;

  /// Whether the server sends the reader's reading state and book ratings to Grimmory at each sync.
  final bool push;

  /// The server's words about what the switch does in its present state.
  final String pushWords;

  /// The database setup: '' (the server does not say), [grimmoryDbNotSetUp], [grimmoryDbReady] or [grimmoryDbFailed].
  final String dbState;

  /// The server's words about it: what a failed setup could not do (kept until the reader tries again or dismisses it), or
  /// how the database is being read. Never carries a password.
  final String dbWords;

  /// Where the database is read from and as whom, once it is ready.
  final String dbHost;
  final int dbPort;
  final String dbName;
  final String dbUser;

  /// One sentence on what the last request did to the read-only login ("... was removed from your database"), where the
  /// answer has one.
  final String words;

  GrimmoryConnection withSettings({bool? push}) => GrimmoryConnection(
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
    ratingScale: ratingScale,
    ratingWords: ratingWords,
    push: push ?? this.push,
    pushWords: pushWords,
    dbState: dbState,
    dbWords: dbWords,
    dbHost: dbHost,
    dbPort: dbPort,
    dbName: dbName,
    dbUser: dbUser,
    words: words,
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
      dbState: s('db_state'),
      dbWords: s('db_words'),
      dbHost: s('db_host'),
      dbPort: n('db_port'),
      dbName: s('db_name'),
      dbUser: s('db_user'),
      words: s('words'),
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

  /// Removes the connection. The books, ratings and notes stay. Answers with the server's words about the read-only
  /// database login it made, which stays in Grimmory's database when the connection goes (empty when there is none).
  Future<String> disconnect() async {
    final j = await _client.delete('/integrations/grimmory');
    return j is Map && j['db_words'] is String
        ? (j['db_words'] as String).trim()
        : '';
  }

  /// Makes the server set up its read-only login on Grimmory's database. The administrator login is used once, by the
  /// server, in memory, and is not kept anywhere; a setup that does not work answers with the server's words and the
  /// status then says `failed` until the reader tries again or dismisses it.
  Future<GrimmoryConnection> setUpDatabase({
    required String host,
    required int port,
    required String name,
    required String adminUser,
    required String adminPassword,
  }) async {
    final c = GrimmoryConnection.fromJson(
      await _client.putJson('/integrations/grimmory/database', {
        'host': host,
        'port': port,
        'name': name,
        'admin_user': adminUser,
        'admin_password': adminPassword,
      }),
    );
    if (c == null) throw const FormatException('no Grimmory status');
    return c;
  }

  /// Stops the server using the database login. With the administrator login given again the server also removes the
  /// user from the database; without it, the user stays there and the answer's `words` say how to remove it. With nothing
  /// to forget it dismisses a failed setup's message. Null when the server answered with nothing to read.
  Future<GrimmoryConnection?> turnOffDatabase({
    String? adminUser,
    String? adminPassword,
  }) async {
    final given = adminUser != null && adminUser.trim().isNotEmpty;
    return GrimmoryConnection.fromJson(
      await _client.delete(
        '/integrations/grimmory/database',
        body: given
            ? {'admin_user': adminUser.trim(), 'admin_password': adminPassword}
            : null,
      ),
    );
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

  /// Sets whether the server sends to Grimmory. Grimmory counts out of 10, so the scale is not sent any more (ADR-0082).
  /// Answers with the status.
  Future<GrimmoryConnection> saveSettings({bool? push}) async {
    final c = GrimmoryConnection.fromJson(
      await _client.patchJson('/integrations/grimmory', {'push': ?push}),
    );
    if (c == null) throw const FormatException('no Grimmory status');
    return c;
  }
}
