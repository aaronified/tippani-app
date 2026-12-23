import 'package:flutter/foundation.dart';
import 'package:tippani/account/preferences.dart';

/// The account's preferences, in memory, for screen tests.
class FakePreferences extends ChangeNotifier implements PreferencesSource {
  FakePreferences([Map<String, Object?> raw = const {}])
    : _prefs = ServerPrefs(raw);

  ServerPrefs _prefs;

  @override
  ServerPrefs get prefs => _prefs;

  @override
  Future<void> refresh() async {}

  @override
  Future<String?> save(Map<String, Object?> patch) async {
    _prefs = ServerPrefs({..._prefs.raw, ...patch});
    notifyListeners();
    return null;
  }

  @override
  Future<String?> reset() async {
    _prefs = ServerPrefs.empty;
    notifyListeners();
    return null;
  }
}
