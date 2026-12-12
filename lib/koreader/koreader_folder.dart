import 'dart:io' show Platform;

import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// One file in the folder: its name and what it holds.
class KoFolderFile {
  const KoFolderFile(this.name, this.bytes);

  final String name;
  final Uint8List bytes;
}

/// The folder the reader chose: what to call it on the screen, and the address Android gave for it.
class KoFolderChoice {
  const KoFolderChoice({required this.uri, required this.name});

  final String uri, name;
}

/// The chosen folder can no longer be read: it was deleted, or the permission to it was taken back. The reader chooses
/// again.
class KoFolderUnreadable implements Exception {
  const KoFolderUnreadable();
}

/// The local folder the KOReader plugin writes its sidecars into (ADR-0099). An interface so a screen is tested against a
/// folder in memory, and a phone that is not Android's offers nothing.
abstract interface class KoreaderFolder {
  bool get supported;

  /// The folder kept from before, or null when none was chosen.
  Future<KoFolderChoice?> chosen();

  /// Android's own folder picker; null when the reader backs out. The choice is kept.
  Future<KoFolderChoice?> choose();

  /// Lets go of the folder: the choice is forgotten and Android's permission to it given back.
  Future<void> forget();

  /// Every `.json` file in the folder. Throws [KoFolderUnreadable] when it cannot be read.
  Future<List<KoFolderFile>> read();
}

/// The real thing: `KoreaderChannel.kt`, which asks for a folder with Android's document-tree picker and keeps the
/// permission to read it, so the app needs no storage permission. THE PICKER IS NOT `file_picker`'s: its directory picker
/// answers with a path, and a path outside the app's own storage cannot be read on Android 11 and later without the
/// all-files permission this app does not ask for.
class ChannelKoreaderFolder implements KoreaderFolder {
  const ChannelKoreaderFolder(this._prefs);

  final Future<SharedPreferences> Function() _prefs;

  static const channel = MethodChannel('io.github.aaronified.tippani/koreader');
  static const _uriKey = 'koreader.folder.uri';
  static const _nameKey = 'koreader.folder.name';

  @override
  bool get supported => Platform.isAndroid;

  @override
  Future<KoFolderChoice?> chosen() async {
    final p = await _prefs();
    final uri = p.getString(_uriKey);
    if (uri == null || uri.isEmpty) return null;
    return KoFolderChoice(uri: uri, name: p.getString(_nameKey) ?? '');
  }

  @override
  Future<KoFolderChoice?> choose() async {
    final Map<Object?, Object?>? got;
    try {
      got = await channel.invokeMapMethod<Object?, Object?>('pickFolder');
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
    final uri = got?['uri'];
    if (uri is! String || uri.isEmpty) return null;
    final old = await chosen();
    if (old != null && old.uri != uri) await _release(old.uri);
    final name = got?['name'] is String ? got!['name'] as String : '';
    final p = await _prefs();
    await p.setString(_uriKey, uri);
    await p.setString(_nameKey, name);
    return KoFolderChoice(uri: uri, name: name);
  }

  Future<void> _release(String uri) async {
    try {
      await channel.invokeMethod<bool>('forgetFolder', {'uri': uri});
    } on PlatformException {
      // already gone
    } on MissingPluginException {
      // nothing to give back
    }
  }

  @override
  Future<void> forget() async {
    final old = await chosen();
    final p = await _prefs();
    await p.remove(_uriKey);
    await p.remove(_nameKey);
    if (old != null) await _release(old.uri);
  }

  @override
  Future<List<KoFolderFile>> read() async {
    final c = await chosen();
    if (c == null) throw const KoFolderUnreadable();
    try {
      final got = await channel.invokeListMethod<Object?>('readFolder', {
        'uri': c.uri,
      });
      return [
        for (final f in got ?? const <Object?>[])
          if (f is Map && f['name'] is String && f['bytes'] is Uint8List)
            KoFolderFile(f['name'] as String, f['bytes'] as Uint8List),
      ];
    } on PlatformException {
      throw const KoFolderUnreadable();
    } on MissingPluginException {
      throw const KoFolderUnreadable();
    }
  }
}
