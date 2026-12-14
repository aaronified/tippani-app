import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

/// What came of asking KOReader to open a book.
enum KoreaderOpen { opened, notInstalled, failed }

/// The two apps a book can be opened in (ADR-0103). Both are other people's apps, so [name] is a proper noun and is
/// never translated.
enum EbookReader {
  koreader('KOReader', 'org.koreader.launcher', 'https://koreader.rocks/'),
  readest('Readest', 'com.bilingify.readest', 'https://readest.com/');

  const EbookReader(this.name, this.package, this.page);

  /// What the screens call it.
  final String name;

  /// Its Android package, which the VIEW intent is addressed to.
  final String package;

  /// Where it is got, for a phone that has none.
  final String page;
}

/// Opening a downloaded book in the reader the reader chose. An interface so a screen is tested against a stand-in and a phone that is not
/// Android's offers nothing.
abstract interface class KoreaderOpener {
  /// Whether this phone can hand a book to a reader at all. False off Android, where the button is not drawn.
  bool get supported;

  /// Which app a book is opened in; changes when [choose] is called.
  ValueListenable<EbookReader> get reader;

  /// Chooses the app, and keeps the choice.
  Future<void> choose(EbookReader which);

  /// Opens the file at [path] in the chosen app.
  Future<KoreaderOpen> open(String path);

  /// Shows the chosen app's own page, for the reader who has not installed it.
  Future<void> showPage();
}

/// The real thing: `KoreaderChannel.kt`, an Android VIEW intent addressed to the chosen app on a content:// address the
/// app's own FileProvider makes, with a read grant.
class ChannelKoreaderOpener implements KoreaderOpener {
  ChannelKoreaderOpener(this._prefs) {
    _prefs().then((p) {
      final saved = p.getString(_key);
      for (final r in EbookReader.values) {
        if (r.name == saved) _reader.value = r;
      }
    });
  }

  final Future<SharedPreferences> Function() _prefs;
  final _reader = ValueNotifier(EbookReader.koreader);

  static const channel = MethodChannel('io.github.aaronified.tippani/koreader');
  static const _key = 'reader.app';

  @override
  bool get supported => Platform.isAndroid;

  @override
  ValueListenable<EbookReader> get reader => _reader;

  @override
  Future<void> choose(EbookReader which) async {
    _reader.value = which;
    await (await _prefs()).setString(_key, which.name);
  }

  @override
  Future<KoreaderOpen> open(String path) async {
    try {
      return switch (await channel.invokeMethod<String>('open', {
        'path': path,
        'package': _reader.value.package,
      })) {
        'opened' => KoreaderOpen.opened,
        'notInstalled' => KoreaderOpen.notInstalled,
        _ => KoreaderOpen.failed,
      };
    } on PlatformException {
      return KoreaderOpen.failed;
    } on MissingPluginException {
      return KoreaderOpen.failed;
    }
  }

  @override
  Future<void> showPage() async {
    await launchUrl(
      Uri.parse(_reader.value.page),
      mode: LaunchMode.externalApplication,
    );
  }
}
