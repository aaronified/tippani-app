import 'dart:io' show Platform;

import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

/// What came of asking KOReader to open a book.
enum KoreaderOpen { opened, notInstalled, failed }

/// Where KOReader is got, for a phone that has none (ADR-0099).
final Uri koreaderPage = Uri.parse('https://koreader.rocks/');

/// Opening a downloaded book in KOReader. An interface so a screen is tested against a stand-in and a phone that is not
/// Android's offers nothing.
abstract interface class KoreaderOpener {
  /// Whether this phone can hand a book to KOReader at all. False off Android, where the button is not drawn.
  bool get supported;

  /// Opens the file at [path] in KOReader.
  Future<KoreaderOpen> open(String path);

  /// Shows KOReader's own page, for the reader who has not installed it.
  Future<void> showPage();
}

/// The real thing: `KoreaderChannel.kt`, an Android VIEW intent addressed to org.koreader.launcher on a content:// address
/// the app's own FileProvider makes, with a read grant.
class ChannelKoreaderOpener implements KoreaderOpener {
  const ChannelKoreaderOpener();

  static const channel = MethodChannel('io.github.aaronified.tippani/koreader');

  @override
  bool get supported => Platform.isAndroid;

  @override
  Future<KoreaderOpen> open(String path) async {
    try {
      return switch (await channel.invokeMethod<String>('open', {
        'path': path,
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
    await launchUrl(koreaderPage, mode: LaunchMode.externalApplication);
  }
}
