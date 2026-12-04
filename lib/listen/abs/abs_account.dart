import 'package:flutter/foundation.dart';

import 'abs_client.dart';
import 'gateway_abs_client.dart';

/// Whether Audiobookshelf can be used from this phone, and a client for it.
///
/// Audiobookshelf is set up on the Tippani server and nowhere else (ADR-0046, ADR-0059). This phone holds no sign-in of
/// its own: it asks the server whether Audiobookshelf is connected ([AbsGateway]) and, when it is, every call goes
/// through the server. This object turns that answer into the one question every screen asks, [available], and
/// notifies when the answer changes so the screens rebuild.
class AbsAccount extends ChangeNotifier {
  AbsAccount({required this.gateway, required this._account});

  /// The route through the Tippani server (ADR-0053).
  final AbsGateway gateway;

  final String Function() _account;

  bool _loaded = false;

  /// Whether the server has been asked at least once.
  bool get loaded => _loaded;

  /// The Tippani account in use. Switching account switches the answer.
  String get account => _account();

  /// Audiobookshelf can be used now: the server has its gateway and its Audiobookshelf connection is connected, not
  /// asking for the password, and not offline. Every screen that shows or hides a listening feature asks this, and
  /// rebuilds when this object notifies.
  bool get available => gateway.active;

  /// Reads the answer for the account in use. Call again when the account changes.
  Future<void> load() async {
    _loaded = true;
    gateway
      ..onChanged = notifyListeners
      ..reset()
      ..refresh().ignore();
    notifyListeners();
  }

  /// The Audiobookshelf settings screen connected or disconnected: choose again now, so the change takes effect
  /// without restarting the app.
  Future<void> gatewayChanged() async {
    gateway.onChanged = notifyListeners;
    await gateway.refresh(force: true);
  }

  /// A client for Audiobookshelf, or null when it is not available. Never waits: an old or missing answer starts a
  /// quiet re-read and the last answer is used meanwhile.
  AbsClient? client() => gateway.client();
}
