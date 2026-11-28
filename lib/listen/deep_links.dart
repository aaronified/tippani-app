import 'dart:async';

import 'package:flutter/services.dart';

/// The `tippani://` links Android hands the app (the Kotlin half is MainActivity).
///
/// It is its own channel and not Flutter's deep-link route handling, because that would push the link as a
/// page of the app and fail on a route nobody defined. The manifest turns Flutter's handling off.
class DeepLinks {
  DeepLinks([MethodChannel? channel])
    : _channel =
          channel ?? const MethodChannel('io.github.aaronified.tippani/links');

  final MethodChannel _channel;
  final _controller = StreamController<Uri>.broadcast();
  bool _listening = false;

  /// Links that arrive while the app is open.
  Stream<Uri> get links => _controller.stream;

  /// Starts listening, and returns the link the app was opened with, if any.
  Future<Uri?> start() async {
    if (!_listening) {
      _listening = true;
      _channel.setMethodCallHandler((call) async {
        if (call.method == 'link') _emit(call.arguments);
        return null;
      });
    }
    try {
      return _parse(await _channel.invokeMethod<String>('initialLink'));
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  void _emit(Object? raw) {
    final u = _parse(raw);
    if (u != null) _controller.add(u);
  }

  static Uri? _parse(Object? raw) =>
      raw is String && raw.isNotEmpty ? Uri.tryParse(raw) : null;

  void dispose() {
    _channel.setMethodCallHandler(null);
    _controller.close();
  }
}
