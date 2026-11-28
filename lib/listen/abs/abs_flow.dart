import 'dart:convert';

import 'package:flutter/services.dart';

/// A browser sign-in the app has started and is waiting to hear back about.
///
/// The verifier and the session cookie are the secret half of the flow, so the flow is kept in the vault
/// and not in memory only: the phone may kill the app while the person is in the browser, and the code
/// still has to be exchangeable when the link brings them back.
class AbsPendingFlow {
  const AbsPendingFlow({
    required this.serverUrl,
    required this.state,
    required this.verifier,
    required this.cookie,
    required this.startedAt,
  });

  final String serverUrl, state, verifier, cookie;

  /// Milliseconds since the epoch.
  final int startedAt;

  /// A flow older than this is dropped: the person walked away.
  static const lifetime = Duration(minutes: 10);

  bool expired(DateTime now) =>
      now.millisecondsSinceEpoch - startedAt > lifetime.inMilliseconds;

  String toJson() => jsonEncode({
    'serverUrl': serverUrl,
    'state': state,
    'verifier': verifier,
    'cookie': cookie,
    'startedAt': startedAt,
  });

  static AbsPendingFlow? fromJson(String? text) {
    if (text == null || text.isEmpty) return null;
    try {
      final m = jsonDecode(text);
      if (m is! Map) return null;
      final url = m['serverUrl'], state = m['state'], v = m['verifier'];
      final cookie = m['cookie'], at = m['startedAt'];
      if (url is! String || state is! String || v is! String) return null;
      if (cookie is! String || at is! int) return null;
      if (url.isEmpty || state.isEmpty || v.isEmpty) return null;
      return AbsPendingFlow(
        serverUrl: url,
        state: state,
        verifier: v,
        cookie: cookie,
        startedAt: at,
      );
    } on FormatException {
      return null;
    }
  }
}

/// Where the one pending flow is kept.
abstract class AbsPendingStore {
  Future<AbsPendingFlow?> read();
  Future<void> write(AbsPendingFlow flow);
  Future<void> clear();
}

/// The flow in the Keystore vault, under an entry of its own.
class VaultAbsPendingStore implements AbsPendingStore {
  VaultAbsPendingStore([MethodChannel? channel])
    : _channel =
          channel ??
          const MethodChannel('io.github.aaronified.tippani/abs_vault');

  static const _entry = 'pending-flow';
  final MethodChannel _channel;

  @override
  Future<AbsPendingFlow?> read() async => AbsPendingFlow.fromJson(
    await _channel.invokeMethod<String>('get', {'account': _entry}),
  );

  @override
  Future<void> write(AbsPendingFlow flow) async {
    await _channel.invokeMethod<bool>('put', {
      'account': _entry,
      'value': flow.toJson(),
    });
  }

  @override
  Future<void> clear() async {
    await _channel.invokeMethod<bool>('clear', {'account': _entry});
  }
}

class MemoryAbsPendingStore implements AbsPendingStore {
  AbsPendingFlow? _flow;

  @override
  Future<AbsPendingFlow?> read() async => _flow;

  @override
  Future<void> write(AbsPendingFlow flow) async => _flow = flow;

  @override
  Future<void> clear() async => _flow = null;
}
