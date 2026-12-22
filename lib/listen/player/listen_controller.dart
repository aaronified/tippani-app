import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../speech/speech_check.dart';
import 'bookmark_clip.dart';
import 'download_state.dart';
import 'listen_backend.dart';
import 'notification_permission.dart';
import 'player_state.dart';

/// What the player screens use: the native player's state, and the buttons that drive it.
///
/// The player itself is native (a service that outlives the app and runs with no Flutter engine, which is what
/// Android Auto needs). This object only mirrors its snapshots and sends commands, so it holds no playback
/// logic of its own.
class ListenController extends ChangeNotifier {
  ListenController(
    this._backend, {
    DateTime Function()? now,
    NotificationPermission? notifications,
  }) : _now = now ?? DateTime.now,
       _notifications = notifications ?? NotificationPermission() {
    _sub = _backend.states.listen(_onState, onError: (_) {});
    _downloadSub = _backend.downloadStates.listen(
      _onDownloads,
      onError: (_) {},
    );
    _bookmarkSub = _backend.bookmarkStates.listen(
      _onBookmarks,
      onError: (_) {},
    );
  }

  final ListenBackend _backend;
  final NotificationPermission _notifications;
  final DateTime Function() _now;
  StreamSubscription<Object?>? _sub;
  StreamSubscription<Object?>? _downloadSub;
  StreamSubscription<Object?>? _bookmarkSub;
  List<BookmarkClip> _bookmarks = const [];
  List<DownloadItem> _downloads = const [];
  PlayerState? _state;
  Map<String, String> _posters = const {};
  String _postersFor = '';
  bool _disposed = false;

  /// The item the player holds, or null when nothing is loaded.
  PlayerState? get state => _state;
  bool get hasItem => _state != null;
  bool get playing => _state?.playing ?? false;

  /// The position in the whole book right now, in seconds.
  double get position => _state?.positionAt(_now()) ?? 0;

  /// The books on this phone for offline listening, finished or not.
  List<DownloadItem> get downloads => _downloads;

  /// The download of [itemId], or null when there is none.
  DownloadItem? downloadOf(String itemId) {
    for (final d in _downloads) {
      if (d.itemId == itemId) return d;
    }
    return null;
  }

  /// The poster of [itemId] when the phone already has it (a downloaded book, or the one being continued), else null.
  /// The native side is the one source; this is what it last said.
  String? posterOf(String itemId) => _posters[itemId];

  Future<void> _readPosters() async {
    try {
      final raw = await _backend.call('posters');
      if (_disposed || raw is! Map) return;
      final next = {for (final e in raw.entries) '${e.key}': '${e.value}'};
      if (mapEquals(next, _posters)) return;
      _posters = next;
      notifyListeners();
    } on PlatformException {
      // none
    } on MissingPluginException {
      // a test, or a build without posters
    }
  }

  /// The audiobook bookmarks on this phone, with their clips and words.
  List<BookmarkClip> get bookmarks => _bookmarks;

  /// How many are still waiting for their words.
  int get waitingForWords => _bookmarks.where((b) => b.waitingForWords).length;

  void _onBookmarks(Object? raw) {
    if (_disposed) return;
    _bookmarks = BookmarkClip.listFrom(raw);
    notifyListeners();
  }

  Future<void> refreshBookmarks() async {
    try {
      _onBookmarks(await _backend.call('bookmarks'));
    } on PlatformException {
      // none
    } on MissingPluginException {
      // a test, or a build without clips
    }
  }

  /// Asks the native side to put words to the waiting clips now, under its own gates (battery, playback,
  /// heat). Says how many it did and why it stopped.
  Future<TranscribeOutcome> transcribePending() async {
    try {
      return TranscribeOutcome.fromMap(
        await _backend.call('transcribePending'),
      );
    } on PlatformException {
      return const TranscribeOutcome(refused: 'no_engine');
    } on MissingPluginException {
      return const TranscribeOutcome(refused: 'no_engine');
    }
  }

  Future<void> transcribeNow(String uuid) =>
      _do('transcribeNow', {'uuid': uuid});

  /// Tells the native side the one-quote file for [uuid] is in Pending imports.
  Future<void> markQueued(String uuid) => _do('markQueued', {'uuid': uuid});

  /// Keeps the portion the reader chose (seconds in the whole book) on the row.
  /// [moved] says the Audiobookshelf bookmark now sits at [start] with its title, so the native title step leaves it be.
  Future<void> setPortion(
    String uuid,
    double start,
    double end, {
    bool moved = false,
  }) => _do('setPortion', {
    'uuid': uuid,
    'start': start,
    'end': end,
    if (moved) 'moved': true,
  });

  /// Keeps the words as the reader corrected them: [texts] is the new text of each sentence in order (the times stay), or
  /// [transcript] alone for a clip with no sentences.
  Future<void> setTranscript(
    String uuid, {
    List<String>? texts,
    String? transcript,
  }) => _do('setTranscript', {
    'uuid': uuid,
    'texts': ?texts,
    'transcript': ?transcript,
  });

  /// Keeps the name the reader gives one of a clip's voices ([speaker] is its id, "S1"). An empty [name] takes it away.
  Future<void> setSpeakerName(String uuid, String speaker, String name) =>
      _do('setSpeakerName', {'uuid': uuid, 'speaker': speaker, 'name': name});

  /// Plays [from] to [to] (seconds in the whole book) of a bookmark's own clip, so the words under it can be checked by
  /// ear. The book is paused first. False when the clip cannot be played.
  Future<bool> playClip(String uuid, double from, double to) async {
    try {
      if (playing) await pause();
      return await _backend.call('playClip', {
            'uuid': uuid,
            'from': from,
            'to': to,
          }) ==
          true;
    } on Object {
      return false;
    }
  }

  Future<void> stopClip() => _do('stopClip');

  /// Deletes the clip and its words. The Audiobookshelf bookmark stays.
  Future<void> deleteClip(String uuid) => _do('deleteClip', {'uuid': uuid});

  /// What the phone can do about words: `ondevice`, `online_only` or `none`.
  Future<String> speechAvailability() async {
    try {
      final r = await _backend.call('speechAvailability');
      return r is String ? r : 'none';
    } on PlatformException {
      return 'none';
    } on MissingPluginException {
      return 'none';
    }
  }

  /// What the phone's speech service and its on-device model for [language] (a BCP-47 tag or ABS's word; English when
  /// null) look like, for the Speech check screen.
  Future<PhoneSpeechStatus> speechStatus([String? language]) async {
    try {
      return PhoneSpeechStatus.fromMap(
        await _backend.call('speechStatus', {'language': language}),
      );
    } on PlatformException {
      return PhoneSpeechStatus.unknown;
    } on MissingPluginException {
      return PhoneSpeechStatus.unknown;
    }
  }

  /// Runs the phone's recogniser on the saved speech sample: [online] false is the on-device route, true the phone's
  /// default recogniser, online. Never throws; a failure is the outcome's `error`.
  Future<SpeechTestOutcome> speechTest({required bool online}) async {
    try {
      return SpeechTestOutcome.fromMap(
        await _backend.call('speechTest', {
          'route': online ? 'online' : 'device',
        }),
      );
    } on PlatformException {
      return const SpeechTestOutcome(error: 'unsupported');
    } on MissingPluginException {
      return const SpeechTestOutcome(error: 'no_recogniser');
    }
  }

  /// Where Tippani's own speech model is kept (`dir`, in the app's private files) and the free bytes there (`freeBytes`).
  /// Null when the native side does not answer.
  Future<Map<Object?, Object?>?> speechModelStorage() async {
    try {
      final r = await _backend.call('speechModelStorage');
      return r is Map ? r : null;
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  /// Runs Tippani's own model, [id], on the saved speech sample through the same transcriber a clip uses. Null when the
  /// native side does not answer; otherwise `text`, `error`, `seconds` (decoding), `loadSeconds`, `peakMb`, `sentences`.
  Future<Map<Object?, Object?>?> ownSpeechTest(String id) async {
    try {
      final r = await _backend.call('ownSpeechTest', {'model': id});
      return r is Map ? r : null;
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  /// Opens Android's settings page for this app, where the microphone permission is switched. False when it would not open.
  Future<bool> openAppSettings() async {
    try {
      return await _backend.call('openAppSettings') == true;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// Opens the phone's voice settings, where the speech model for a language is downloaded. False when it would not open.
  Future<bool> openVoiceSettings() async {
    try {
      return await _backend.call('openVoiceSettings') == true;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  void _onDownloads(Object? raw) {
    if (_disposed) return;
    _downloads = DownloadItem.listFrom(raw);
    notifyListeners();
    unawaited(_readPosters());
  }

  void _onState(Object? raw) {
    if (_disposed) return;
    final s = PlayerState.fromMap(raw);
    _state = s?.stamped(_now());
    notifyListeners();
    // a new book, or its poster arriving: ask again
    final key = '${s?.itemId}|${s?.coverUrl}';
    if (s != null && key != _postersFor) {
      _postersFor = key;
      unawaited(_readPosters());
    }
  }

  /// Asks the native side for what it is doing now (the app opened while it plays).
  Future<void> refresh() async {
    try {
      _onState(await _backend.call('snapshot'));
    } on PlatformException {
      // no native player: nothing is loaded
    } on MissingPluginException {
      // a test, or a build without the player
    }
  }

  Future<void> _do(String method, [Map<String, Object?>? args]) async {
    try {
      await _backend.call(method, args);
    } on PlatformException {
      // the native side says why in the next snapshot's error field
    } on MissingPluginException {
      // nothing to drive
    }
  }

  /// Asks the native side for the downloads now (the app opened while some run).
  Future<void> refreshDownloads() async {
    try {
      _onDownloads(await _backend.call('downloads'));
    } on PlatformException {
      // none
    } on MissingPluginException {
      // a test, or a build without downloads
    }
  }

  /// Asks the native side to fetch the poster and details of finished downloads that lack them.
  Future<void> backfillDownloads() async {
    try {
      await _backend.call('backfillDownloads');
    } on PlatformException {
      // none
    } on MissingPluginException {
      // a test, or a build without downloads
    }
  }

  Future<void> download(String itemId) => _do('download', {'itemId': itemId});
  Future<void> cancelDownload(String itemId) =>
      _do('cancelDownload', {'itemId': itemId});
  Future<void> deleteDownload(String itemId) =>
      _do('deleteDownload', {'itemId': itemId});

  /// Tells the native side which Tippani account's downloads, bookmarks and clips it is keeping.
  Future<void> setAccount(String account) =>
      _do('setAccount', {'account': account});

  /// Starts [itemId], at [startSeconds] when given, otherwise where the server last left it.
  Future<void> play({
    required String itemId,
    required String title,
    required String author,
    String? coverUrl,
    double? startSeconds,
    bool paused = false,
  }) async {
    // the first play asks to show the notification; the book does not wait for the answer
    unawaited(_notifications.ensure());
    await _do('play', {
      'itemId': itemId,
      'title': title,
      'author': author,
      'coverUrl': ?coverUrl,
      'startSeconds': ?startSeconds,
      if (paused) 'paused': true,
    });
  }

  Future<void> pause() => _do('pause');
  Future<void> resume() => _do('resume');
  Future<void> toggle() => playing ? pause() : resume();
  Future<void> stop() async {
    await _do('stop');
    _state = null;
    notifyListeners();
  }

  /// Closes the player (ADR-0081): the position is saved and the session ended as for [stop], then the book is unloaded
  /// on the native side, so the mini player, the lock screen controls and Android Auto's player end. The book is still
  /// the last one, for the Continue tile, but nothing brings it back until a book is played again.
  Future<void> close() async {
    await _do('close');
    _state = null;
    notifyListeners();
  }

  /// Moves to [seconds] in the whole book.
  Future<void> seek(double seconds) => _do('seek', {'seconds': seconds});

  /// Moves by [seconds], back when negative.
  Future<void> jump(double seconds) => _do('jump', {'seconds': seconds});

  /// To the next chapter ([direction] 1) or the previous ([direction] -1). The native side applies the
  /// "within four seconds of the start goes to the previous chapter" rule.
  Future<void> skipChapter(int direction) =>
      _do('skipChapter', {'direction': direction});

  Future<void> setSpeed(double speed) => _do('setSpeed', {'speed': speed});

  Future<void> setSleepTimer({int? minutes, bool endOfChapter = false}) =>
      _do('setSleepTimer', {'minutes': ?minutes, 'endOfChapter': endOfChapter});

  Future<void> adjustSleepTimer(int deltaMinutes) =>
      _do('adjustSleepTimer', {'deltaMinutes': deltaMinutes});

  Future<void> cancelSleepTimer() => _do('cancelSleepTimer');

  Future<void> setSettings(Map<String, Object?> settings) =>
      _do('setSettings', settings);

  /// Adds a bookmark at the current second. Kept on the phone first and sent when the server can be reached.
  /// Returns the second it was made at and its title, or null when nothing is loaded.
  Future<({int time, String title})?> addBookmark([String? title]) async {
    try {
      final r = await _backend.call('addBookmark', {'title': ?title});
      if (r is Map && r['time'] is num) {
        return (time: (r['time'] as num).toInt(), title: '${r['title'] ?? ''}');
      }
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
    return null;
  }

  @override
  void dispose() {
    _disposed = true;
    _sub?.cancel();
    _downloadSub?.cancel();
    _bookmarkSub?.cancel();
    super.dispose();
  }
}
