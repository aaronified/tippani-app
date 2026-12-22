/// Keeping a download alive when the app is not in front, and not giving up the first time the connection drops.
///
/// Android stops a process whose app has left the screen unless something tells it a transfer is running. [Transfers.hold]
/// is that: a foreground service (`TransferService.kt`) with a notification, started when the first transfer begins and
/// stopped when the last ends, so every download in the app (an update, a book file, a speech model) goes on with the
/// screen off or the app in the background.
///
/// [withRespite] is the other half. A lost connection is not a failed download: it waits, tries again, and only fails
/// when nothing at all has come in for [Respite.patience] (the owner: "if connection is lost, it should periodically
/// reconnect and only fail once it sees no respite").
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

/// The phone's side of keeping a transfer alive, so a test can stand in for it.
abstract class KeepAlive {
  Future<void> start(String label);
  Future<void> stop();
}

class AndroidKeepAlive implements KeepAlive {
  static const _channel = MethodChannel(
    'io.github.aaronified.tippani/transfers',
  );

  @override
  Future<void> start(String label) => _call('start', {'label': label});

  @override
  Future<void> stop() => _call('stop', const {});

  Future<void> _call(String method, Map<String, Object?> args) async {
    try {
      await _channel.invokeMethod<void>(method, args);
    } on PlatformException {
      // a download that is not kept alive still runs while the app is in front
    } on MissingPluginException {
      // the same, where there is no phone (a test)
    }
  }
}

class Transfers {
  Transfers({KeepAlive? keepAlive}) : _alive = keepAlive ?? AndroidKeepAlive();

  /// The app's one counter: two downloads at once share one notification.
  static Transfers instance = Transfers();

  final KeepAlive _alive;
  int _active = 0;

  /// How many transfers are being held now.
  int get active => _active;

  /// Runs [job] with the app kept alive for as long as it takes.
  Future<T> run<T>(String label, Future<T> Function() job) async {
    if (_active++ == 0) await _alive.start(label);
    try {
      return await job();
    } finally {
      if (--_active == 0) await _alive.stop();
    }
  }
}

/// How long and how often a download tries again.
class Respite {
  const Respite({
    this.patience = const Duration(minutes: 10),
    this.firstWait = const Duration(seconds: 3),
    this.longestWait = const Duration(seconds: 30),
  });

  /// With nothing received for this long, the download fails.
  final Duration patience;
  final Duration firstWait;
  final Duration longestWait;
}

/// A failure worth waiting out: the connection is gone or slow, or the server is briefly unwell. A refusal (a 4xx) is not.
bool isTransient(Object e) =>
    e is SocketException ||
    e is TimeoutException ||
    e is HandshakeException ||
    e is TlsException ||
    (e is HttpException && _serverSide(e.message)) ||
    e.runtimeType.toString() == 'ClientException';

bool _serverSide(String m) {
  final code = RegExp(r'HTTP (\d{3})').firstMatch(m);
  if (code == null) return true; // a connection closed part-way says no code
  final n = int.parse(code.group(1)!);
  return n >= 500 || n == 408 || n == 429;
}

/// Runs [attempt] until it finishes. [attempt] calls the function it is given each time bytes arrive; a transient failure
/// waits (3 s, doubling to 30 s) and tries again, and the wait for giving up restarts at every sign of progress.
/// Throws the last failure once [Respite.patience] has gone by with no progress, or at once for a failure that is not
/// transient. [sleep] and [now] are for a test to replace.
Future<T> withRespite<T>(
  Future<T> Function(void Function() progress) attempt, {
  Respite respite = const Respite(),
  Future<void> Function(Duration)? sleep,
  DateTime Function()? now,
  bool Function()? cancelled,
}) async {
  final wait = sleep ?? Future<void>.delayed;
  final clock = now ?? DateTime.now;
  var lastSign = clock();
  var pause = respite.firstWait;
  while (true) {
    try {
      return await attempt(() {
        lastSign = clock();
        pause = respite.firstWait;
      });
    } on Object catch (e) {
      if (!isTransient(e)) rethrow;
      if (cancelled?.call() ?? false) rethrow;
      if (clock().difference(lastSign) >= respite.patience) rethrow;
      await wait(pause);
      pause = pause * 2 > respite.longestWait ? respite.longestWait : pause * 2;
    }
  }
}
