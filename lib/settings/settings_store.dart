import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'server_mirror.dart';

/// Where the device token is kept. A token is a credential, so it goes in the platform's secure
/// storage and never in the plain preferences the server address lives in.
abstract class TokenVault {
  Future<String?> read();
  Future<void> write(String token);
  Future<void> clear();
}

/// The real vault: Android Keystore-backed storage.
class SecureTokenVault implements TokenVault {
  SecureTokenVault([FlutterSecureStorage? storage])
    : _storage = storage ?? const FlutterSecureStorage();

  static const _key = 'device_token';
  final FlutterSecureStorage _storage;

  @override
  Future<String?> read() => _storage.read(key: _key);

  @override
  Future<void> write(String token) => _storage.write(key: _key, value: token);

  @override
  Future<void> clear() => _storage.delete(key: _key);
}

/// A vault in memory, for tests.
class MemoryTokenVault implements TokenVault {
  String? _token;

  @override
  Future<String?> read() async => _token;

  @override
  Future<void> write(String token) async => _token = token;

  @override
  Future<void> clear() async => _token = null;
}

/// What the app remembers between runs: which server, and the credential for it.
class SettingsStore {
  SettingsStore(
    this._prefs,
    this._vault, {
    this._mirror = const NoServerMirror(),
  });

  static const _serverKey = 'server_url';
  final SharedPreferences _prefs;
  final TokenVault _vault;

  /// The player's own copy of the address and token (ADR-0047). Every method here that changes either keeps it in
  /// step, and every one that clears the token clears it first.
  final ServerMirror _mirror;

  String? get serverUrl => _prefs.getString(_serverKey);

  Future<void> setServerUrl(String url) async {
    final was = serverUrl;
    await _prefs.setString(_serverKey, url);
    // A token is only good for the server that issued it: another address leaves the player with none until the
    // phone pairs with that one.
    if (was != null && _trim(was) != _trim(url)) {
      await _clearMirror();
    } else {
      await syncServerMirror();
    }
  }

  static String _trim(String url) => url.trim().replaceAll(RegExp(r'/+$'), '');

  /// Gives the player the address and token this phone holds now, or clears its copy when the phone holds either not.
  /// Called when the app starts, so a copy lost or left over (a restore, a crash between two writes) is put right.
  Future<void> syncServerMirror() async {
    final url = serverUrl;
    final token = await _vault.read();
    try {
      if (url == null || url.isEmpty || token == null || token.isEmpty) {
        await _mirror.clear();
      } else {
        await _mirror.set(_trim(url), token);
      }
    } on PlatformException {
      // the player has no copy then; it uses the direct path
    } on MissingPluginException {
      // not on Android
    }
  }

  Future<void> _clearMirror() async {
    try {
      await _mirror.clear();
    } on PlatformException {
      // the native side failed; the token is still removed here
    } on MissingPluginException {
      // not on Android
    }
  }

  /// A small piece of text the app keeps for itself (a copy of the account's preferences, say).
  String? read(String key) => _prefs.getString(key);

  Future<void> write(String key, String value) => _prefs.setString(key, value);

  Future<void> remove(String key) => _prefs.remove(key);

  /// Every key kept, so a family of them (the offline copy's) can be forgotten whole.
  Set<String> get keys => _prefs.getKeys();

  static const _seenKey = 'last_seen_version';

  /// The app version this phone last showed "what is new" for, or null on a first install.
  String? get lastSeenVersion => _prefs.getString(_seenKey);

  Future<void> setLastSeenVersion(String version) =>
      _prefs.setString(_seenKey, version);

  static const _keepAllKey = 'keep_all_offline';

  /// Whether every cover (at full size) and every work's details are kept on the phone as soon as a sync can fetch
  /// them. On unless the reader turns it off; off keeps shelf-sized covers and details a few dozen a sync.
  bool get keepAllOffline => _prefs.getBool(_keepAllKey) ?? true;

  Future<void> setKeepAllOffline(bool on) => _prefs.setBool(_keepAllKey, on);

  static const _quizKey = 'quiz_answers';

  /// The quiz answers made and not yet taken by the server (JSON), kept so they survive the app closing.
  String? get quizAnswers => _prefs.getString(_quizKey);

  Future<void> setQuizAnswers(String json) =>
      json.isEmpty ? _prefs.remove(_quizKey) : _prefs.setString(_quizKey, json);

  static const _userKey = 'paired_user';

  /// Who this phone is paired as, for display. The server's answer at pairing; never a credential.
  String? get username => _prefs.getString(_userKey);

  Future<void> setUsername(String name) => _prefs.setString(_userKey, name);

  Future<String?> token() => _vault.read();

  Future<void> setToken(String token) async {
    await _vault.write(token);
    await syncServerMirror();
  }

  /// Forgets who this phone is paired as and the credential, and keeps the server: the reader unpairs but
  /// can pair again with a new code without typing the address.
  Future<void> forgetToken() async {
    await _clearMirror();
    await _prefs.remove(_userKey);
    await _vault.clear();
  }

  /// Forgets the server and its credential together: a token is only good for the server that issued
  /// it, so keeping one without the other leaves a stranded secret.
  Future<void> forgetServer() async {
    await _clearMirror();
    await _prefs.remove(_serverKey);
    await _prefs.remove(_userKey);
    await _vault.clear();
  }
}
