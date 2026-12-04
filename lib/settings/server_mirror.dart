import 'package:flutter/services.dart';

/// The player's own copy of the server address and the device token (ADR-0047, ADR-0056).
///
/// The native player service and Android Auto call the server's Audiobookshelf gateway with no Dart running, so they
/// keep their own encrypted copy. [SettingsStore] is the only caller: it sets the copy when the app pairs, when the
/// token changes and when the app starts, and clears it on every path that clears the token.
abstract class ServerMirror {
  Future<void> set(String address, String token);
  Future<void> clear();
}

/// The Kotlin `TippaniServer`, over the `tippani_server` channel. Its value is stored in the Android Keystore-backed
/// store the Audiobookshelf sign-in used.
class NativeServerMirror implements ServerMirror {
  NativeServerMirror([MethodChannel? channel])
    : _channel =
          channel ??
          const MethodChannel('io.github.aaronified.tippani/tippani_server');

  final MethodChannel _channel;

  @override
  Future<void> set(String address, String token) async {
    await _channel.invokeMethod<bool>('setServer', {
      'address': address,
      'token': token,
    });
  }

  @override
  Future<void> clear() async {
    await _channel.invokeMethod<bool>('clearServer');
  }
}

/// No native side: tests, and anything that is not Android.
class NoServerMirror implements ServerMirror {
  const NoServerMirror();

  @override
  Future<void> set(String address, String token) async {}

  @override
  Future<void> clear() async {}
}
