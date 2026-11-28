import 'package:flutter/services.dart';

/// Asks Android for permission to show the player's notification, on Android 13 and later. Playback and Android
/// Auto work without it; only the notification on the lock screen and shade is hidden.
class NotificationPermission {
  NotificationPermission([MethodChannel? channel])
    : _channel =
          channel ??
          const MethodChannel('io.github.aaronified.tippani/permissions');

  final MethodChannel _channel;
  bool _asked = false;

  /// True when notifications may be shown. Asks once per run, the first time a book is played; a phone with no
  /// such channel (a test) is treated as allowed.
  Future<bool> ensure() async {
    if (_asked) return true;
    _asked = true;
    try {
      return await _channel.invokeMethod<bool>('notifications') ?? true;
    } on MissingPluginException {
      return true;
    } on PlatformException {
      return false;
    }
  }
}
