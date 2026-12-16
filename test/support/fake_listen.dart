import 'dart:async';

import 'package:tippani/listen/player/listen_backend.dart';

/// The native player, in memory: records every call, answers a few, and lets a test push snapshots.
class FakeListenBackend implements ListenBackend {
  final calls = <(String, Map<String, Object?>?)>[];
  final _states = StreamController<Object?>.broadcast();
  final _downloads = StreamController<Object?>.broadcast();
  final _bookmarks = StreamController<Object?>.broadcast();

  /// What `bookmarks` answers.
  Object? bookmarkList;

  /// What `transcribePending` answers.
  Object? transcribeResult = {'done': 0, 'left': 0, 'refused': null};

  /// What `speechAvailability` answers.
  String speech = 'ondevice';

  /// What `speechStatus` answers.
  Object? speechStatusMap = {
    'availability': 'ondevice',
    'service': 'Google',
    'language': 'en-US',
    'modelInstalled': false,
  };

  /// What `speechTest` answers, by route (`device` or `online`); when [speechGate] is set the answer waits for it.
  final speechTestMaps = <String, Object?>{
    'device': {'text': null, 'error': 'no_speech', 'seconds': 1.0},
    'online': {'text': null, 'error': 'no_speech', 'seconds': 1.0},
  };
  Completer<void>? speechGate;

  /// What `downloads` answers.
  Object? downloadList;

  /// What `posters` answers: item id to a file on the phone. The call is not recorded; it follows every state.
  Object? posterMap = <String, String>{};

  /// When set, the native player reports this as playing the moment it is asked to `play`, as the real one does.
  Object? reportOnPlay;

  /// What `snapshot` answers.
  Object? snapshot;

  /// What `addBookmark` answers.
  Map<String, Object?> bookmark = {
    'time': 31,
    'title': 'Marked',
    'createdAt': 1,
  };

  /// What `refreshTokens` answers (the vault JSON).

  @override
  Future<Object?> call(String method, [Map<String, Object?>? args]) async {
    if (method == 'posters') return posterMap;
    calls.add((method, args));
    if (method == 'play' && reportOnPlay != null) push(reportOnPlay);
    switch (method) {
      case 'snapshot':
        return snapshot;
      case 'downloads':
        return downloadList;
      case 'bookmarks':
        return bookmarkList;
      case 'transcribePending':
        return transcribeResult;
      case 'speechAvailability':
        return speech;
      case 'speechStatus':
        return speechStatusMap;
      case 'speechTest':
        await speechGate?.future;
        return speechTestMaps[args?['route']];
      case 'addBookmark':
        return bookmark;
    }
    return true;
  }

  void push(Object? state) => _states.add(state);
  void pushDownloads(Object? list) => _downloads.add(list);
  void pushBookmarks(Object? list) => _bookmarks.add(list);

  List<String> get methods => [for (final c in calls) c.$1];

  @override
  Stream<Object?> get states => _states.stream;

  @override
  Stream<Object?> get downloadStates => _downloads.stream;

  @override
  Stream<Object?> get bookmarkStates => _bookmarks.stream;
}

/// A snapshot as the native side would send it.
Map<String, Object?> snapshotOf({
  String itemId = 'li-1',
  bool playing = true,
  double position = 30.5,
  double duration = 1147.6,
  int chapterIndex = 0,
  double speed = 1,
  bool bookmarkedNow = false,
}) => {
  'itemId': itemId,
  'title': 'Sapiens',
  'author': 'Yuval Noah Harari',
  'coverUrl': '',
  'playing': playing,
  'buffering': false,
  'positionSeconds': position,
  'durationSeconds': duration,
  'chapterIndex': chapterIndex,
  'chapters': [
    {'title': 'One', 'start': 0.0, 'end': 600.5},
    {'title': 'Two', 'start': 600.5, 'end': 1147.6},
  ],
  'speed': speed,
  'sleepRemainingSeconds': null,
  'sleepEndOfChapter': false,
  'syncFailed': false,
  'playMethod': 'direct',
  'error': null,
  'bookmarkedNow': bookmarkedNow,
};
