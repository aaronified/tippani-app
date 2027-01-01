/// What the Audiobookshelf page and the Grimmory page both read of a connection the server holds: enough to connect,
/// choose libraries and follow a sync the same way on both (`lib/screens/gateway_page.dart`).
abstract interface class GatewayConnection {
  bool get connected;

  /// The server is in offline mode and will not contact the other server.
  bool get offline;
  String get address;
  String get username;

  /// The saved sign-in is no longer accepted: the password is needed again.
  bool get needsLogin;
  String get lastRunAt;
  String get lastOutcome;
  String get lastMessage;
  bool get syncing;
}
