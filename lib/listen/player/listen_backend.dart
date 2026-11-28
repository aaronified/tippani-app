import 'package:flutter/services.dart';

/// The line to the native player service: calls to it, and the snapshots it sends back.
/// The Kotlin half is `ListenChannel.kt`; the contract is in lib/listen/README.md.
abstract class ListenBackend {
  /// Calls [method] on the native side. Throws [PlatformException] when the native side refuses.
  Future<Object?> call(String method, [Map<String, Object?>? args]);

  /// Snapshots, as the native side sends them.
  Stream<Object?> get states;

  /// The list of downloads, as the native side sends it on every change.
  Stream<Object?> get downloadStates;

  /// The list of audiobook bookmarks (clips and their words), as the native side sends it on every change.
  Stream<Object?> get bookmarkStates;
}

class ChannelListenBackend implements ListenBackend {
  ChannelListenBackend({
    MethodChannel? method,
    EventChannel? events,
    EventChannel? downloads,
    EventChannel? bookmarks,
  }) : _method =
           method ?? const MethodChannel('io.github.aaronified.tippani/listen'),
       _events =
           events ??
           const EventChannel('io.github.aaronified.tippani/listen_state'),
       _downloads =
           downloads ??
           const EventChannel('io.github.aaronified.tippani/listen_downloads'),
       _bookmarks =
           bookmarks ??
           const EventChannel('io.github.aaronified.tippani/listen_bookmarks');

  final MethodChannel _method;
  final EventChannel _events;
  final EventChannel _downloads;
  final EventChannel _bookmarks;

  @override
  Future<Object?> call(String method, [Map<String, Object?>? args]) =>
      _method.invokeMethod<Object?>(method, args);

  @override
  Stream<Object?> get states => _events.receiveBroadcastStream();

  @override
  Stream<Object?> get downloadStates => _downloads.receiveBroadcastStream();

  @override
  Stream<Object?> get bookmarkStates => _bookmarks.receiveBroadcastStream();
}
