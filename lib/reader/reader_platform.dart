import 'package:flutter/services.dart';

/// What the reader asks of the phone itself, so a test can stand in for it.
abstract class ReaderPlatform {
  /// Hands [text] to the phone's own translation service (the one Android offers in its text menu, usually Google
  /// Translate). False when the phone has none.
  Future<bool> translate(String text);

  /// Keeps the screen on while a book is open and being read, and lets it sleep again when told [on] is false.
  Future<void> keepAwake(bool on);
}

/// The Android half is `MainActivity.kt`: ACTION_PROCESS_TEXT for translation, FLAG_KEEP_SCREEN_ON for the screen.
/// Nothing is sent by the app itself; the text goes to whichever service the person picks.
class AndroidReaderPlatform implements ReaderPlatform {
  static const _channel = MethodChannel('io.github.aaronified.tippani/reader');

  @override
  Future<bool> translate(String text) async {
    try {
      return await _channel.invokeMethod<bool>('translate', {'text': text}) ??
          false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  @override
  Future<void> keepAwake(bool on) async {
    try {
      await _channel.invokeMethod<void>('keepAwake', {'on': on});
    } on PlatformException {
      // a screen that sleeps is the phone's ordinary behaviour
    } on MissingPluginException {
      // the same, where there is no phone (a test)
    }
  }
}
