import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../l10n/l10n.dart';
import '../../settings/preference_scope.dart';
import '../speech/speech_check.dart';
import 'listen_controller.dart';

/// The player's own settings, kept for the account in use (ADR-0034), with the defaults the Audiobookshelf app
/// has. Changing one tells the native player, which applies the jump amounts, the rewind and the fade.
class ListenPrefs extends ChangeNotifier {
  ListenPrefs({this._prefs, PreferenceScope? scope, this._player, this._words})
    : _scope = scope ?? PreferenceScope.instance {
    _words?.addListener(_wordsChanged);
  }

  /// The jump amounts the official app offers, in seconds.
  static const jumpChoices = [5, 10, 15, 30, 60, 120, 300];

  SharedPreferences? _prefs;
  final PreferenceScope _scope;
  final ListenController? _player;

  /// The app's words, for what the native side writes in the app's language. Null in a test about something else.
  final L10n? _words;

  /// Set once [load] has read the settings: before that there is only the defaults, not to be pushed over the
  /// ones the native player holds.
  bool _loaded = false;

  int jumpBack = 10;
  int jumpForward = 10;
  bool chapterTrack = false;
  bool totalTrack = true;
  bool scaleBySpeed = true;
  bool disableAutoRewind = false;
  bool disableFade = false;

  /// Android Auto: which of the four buttons take its two slots (the rest go to its overflow), and what its seek bar
  /// follows: the chapter being played, or the whole book.
  static const carButtons = ['back', 'forward', 'speed', 'bookmark'];
  String carBack = 'back';
  String carForward = 'bookmark';
  String carSeek = 'chapter';

  /// Downloads: only on an unmetered network (default), the most storage books may take, and whether a book is
  /// deleted from the phone once it is finished.
  bool wifiOnly = true;
  int storageGb = 5;
  bool deleteAfterFinishing = false;

  /// Bookmarks: how much of the book around a press is kept (seconds), and whether the phone's speech service may
  /// send audio away when it has no on-device recogniser (off unless chosen).
  int windowBefore = 90;
  int windowAfter = 30;
  bool allowOnlineSpeech = false;

  /// The last test of each speech route, as the Speech check screen shows it on opening.
  final Map<SpeechRoute, SpeechCheckResult> speechResults = {};

  /// The home-screen widgets with no background and white marks (the cover stays in colour).
  bool widgetMonochrome = false;

  /// The windows the settings offer, in seconds.
  static const windowChoices = [10, 30, 60, 90, 120, 180];

  /// The ceilings the settings offer, in gigabytes.
  static const storageChoices = [1, 2, 5, 10, 20, 50];

  String _k(String name) => _scope.key(PrefKeys.listen(name));

  /// Reads the settings of the account in use. Call again when the account changes.
  Future<void> load() async {
    final p = _prefs ??= await SharedPreferences.getInstance();
    jumpBack = p.getInt(_k('jump_back')) ?? 10;
    jumpForward = p.getInt(_k('jump_forward')) ?? 10;
    chapterTrack = p.getBool(_k('chapter_track')) ?? false;
    totalTrack = p.getBool(_k('total_track')) ?? true;
    scaleBySpeed = p.getBool(_k('scale_by_speed')) ?? true;
    disableAutoRewind = p.getBool(_k('disable_auto_rewind')) ?? false;
    disableFade = p.getBool(_k('disable_fade')) ?? false;
    carBack = _button(p.getString(_k('car_back')), 'back');
    carForward = _button(p.getString(_k('car_forward')), 'bookmark');
    if (carBack == carForward) {
      carForward = carBack == 'bookmark' ? 'back' : 'bookmark';
    }
    carSeek = p.getString(_k('car_seek')) == 'book' ? 'book' : 'chapter';
    wifiOnly = p.getBool(_k('wifi_only')) ?? true;
    storageGb = p.getInt(_k('storage_gb')) ?? 5;
    deleteAfterFinishing = p.getBool(_k('delete_after_finishing')) ?? false;
    windowBefore = p.getInt(_k('window_before')) ?? 90;
    windowAfter = p.getInt(_k('window_after')) ?? 30;
    allowOnlineSpeech = p.getBool(_k('allow_online_speech')) ?? false;
    widgetMonochrome = p.getBool(_k('widget_monochrome')) ?? false;
    speechResults.clear();
    for (final r in SpeechRoute.values) {
      final kept = SpeechCheckResult.fromJson(
        p.getString(_k('speech_check_${r.name}')),
      );
      if (kept != null) speechResults[r] = kept;
    }
    _loaded = true;
    notifyListeners();
    await _push();
  }

  void _wordsChanged() {
    if (_loaded) unawaited(_push());
  }

  @override
  void dispose() {
    _words?.removeListener(_wordsChanged);
    super.dispose();
  }

  static String _button(String? v, String fallback) =>
      carButtons.contains(v) ? v! : fallback;

  Future<void> _push() => _player?.setSettings(native()) ?? Future.value();

  /// What the native player is told.
  Map<String, Object?> native() => {
    'jumpBackSeconds': jumpBack,
    'jumpForwardSeconds': jumpForward,
    'disableAutoRewind': disableAutoRewind,
    'disableFade': disableFade,
    'chapterTrack': chapterTrack,
    'carBack': carBack,
    'carForward': carForward,
    'carSeek': carSeek,
    'wifiOnly': wifiOnly,
    'storageCeilingBytes': storageGb * 1024 * 1024 * 1024,
    'deleteAfterFinishing': deleteAfterFinishing,
    'bookmarkWindowBeforeSeconds': windowBefore,
    'bookmarkWindowAfterSeconds': windowAfter,
    'allowOnlineSpeech': allowOnlineSpeech,
    'widgetMonochrome': widgetMonochrome,
    // for the date a press from the notification or a widget is named by, which only the native side writes
    'monthNames': [
      for (var m = 1; m <= 12; m++) (_words?.tr ?? tx)('vocab.month.$m.label'),
    ].join('|'),
  };

  Future<void> _save(String name, Object value) async {
    final p = _prefs ??= await SharedPreferences.getInstance();
    switch (value) {
      case final int i:
        await p.setInt(_k(name), i);
      case final bool b:
        await p.setBool(_k(name), b);
      case final String t:
        await p.setString(_k(name), t);
    }
    notifyListeners();
    await _push();
  }

  Future<void> setJumpBack(int s) {
    jumpBack = s;
    return _save('jump_back', s);
  }

  Future<void> setJumpForward(int s) {
    jumpForward = s;
    return _save('jump_forward', s);
  }

  /// The two bars: at least one stays on, as in the official app.
  Future<void> setChapterTrack(bool on) {
    chapterTrack = on;
    if (!on && !totalTrack) totalTrack = true;
    return _saveBars();
  }

  Future<void> setTotalTrack(bool on) {
    totalTrack = on;
    if (!on && !chapterTrack) chapterTrack = true;
    return _saveBars();
  }

  Future<void> _saveBars() async {
    final p = _prefs ??= await SharedPreferences.getInstance();
    await p.setBool(_k('chapter_track'), chapterTrack);
    await p.setBool(_k('total_track'), totalTrack);
    notifyListeners();
    await _push();
  }

  /// The two Android Auto slots hold two different buttons: choosing the one the other slot has swaps them.
  Future<void> setCarBack(String button) async {
    if (button == carForward) carForward = carBack;
    carBack = button;
    await _save('car_forward', carForward);
    await _save('car_back', carBack);
  }

  Future<void> setCarForward(String button) async {
    if (button == carBack) carBack = carForward;
    carForward = button;
    await _save('car_back', carBack);
    await _save('car_forward', carForward);
  }

  Future<void> setCarSeek(String seek) {
    carSeek = seek == 'book' ? 'book' : 'chapter';
    return _save('car_seek', carSeek);
  }

  Future<void> setScaleBySpeed(bool on) {
    scaleBySpeed = on;
    return _save('scale_by_speed', on);
  }

  Future<void> setDisableAutoRewind(bool on) {
    disableAutoRewind = on;
    return _save('disable_auto_rewind', on);
  }

  Future<void> setDisableFade(bool on) {
    disableFade = on;
    return _save('disable_fade', on);
  }

  Future<void> setWifiOnly(bool on) {
    wifiOnly = on;
    return _save('wifi_only', on);
  }

  Future<void> setStorageGb(int gb) {
    storageGb = gb;
    return _save('storage_gb', gb);
  }

  Future<void> setDeleteAfterFinishing(bool on) {
    deleteAfterFinishing = on;
    return _save('delete_after_finishing', on);
  }

  Future<void> setWindowBefore(int s) {
    windowBefore = s;
    return _save('window_before', s);
  }

  Future<void> setWindowAfter(int s) {
    windowAfter = s;
    return _save('window_after', s);
  }

  Future<void> setAllowOnlineSpeech(bool on) {
    allowOnlineSpeech = on;
    return _save('allow_online_speech', on);
  }

  Future<void> setWidgetMonochrome(bool on) {
    widgetMonochrome = on;
    return _save('widget_monochrome', on);
  }

  /// Keeps the result of a test of [route] (replacing the last one) so it shows again after the app is closed.
  Future<void> setSpeechResult(
    SpeechRoute route,
    SpeechCheckResult result,
  ) async {
    speechResults[route] = result;
    final p = _prefs ??= await SharedPreferences.getInstance();
    await p.setString(_k('speech_check_${route.name}'), result.toJson());
    notifyListeners();
  }

  /// Forgets the kept result of [route], for a model that was removed: its last "Works" no longer says anything.
  Future<void> clearSpeechResult(SpeechRoute route) async {
    if (speechResults.remove(route) == null) return;
    final p = _prefs ??= await SharedPreferences.getInstance();
    await p.remove(_k('speech_check_${route.name}'));
    notifyListeners();
  }
}
