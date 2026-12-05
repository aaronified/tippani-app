import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart' show databaseFactory, getDatabasesPath;
import 'package:sqflite_common_ffi/sqflite_ffi.dart' show databaseFactoryFfi;

import 'app.dart';
import 'app_controller.dart';
import 'harness/app_log.dart';
import 'harness/harness.dart';
import 'library/library_store.dart';
import 'listen/mirror/edition_store.dart';
import 'settings/server_mirror.dart';
import 'settings/settings_store.dart';
import 'listen/speech/speech_licences.dart';
import 'theme/tabler_licence.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  final settings = SettingsStore(
    prefs,
    SecureTokenVault(),
    mirror: NativeServerMirror(),
  );
  final controller = AppController(settings, log: appLog);
  // THE PHONE'S OWN LIBRARY, opened before anything else needs it: it is what lets the app work with no
  // server, and a server only ever adds to it.
  // Android's own SQLite has no FTS5, so the databases are opened through the SQLite bundled with the app. The folder
  // is still the one sqflite used, so a library made before this opens where it is.
  final databases = await getDatabasesPath();
  databaseFactory = databaseFactoryFfi;
  final library = await SqliteLibraryStore.open('$databases/library.db');
  // THE FORMS OF EACH WORK (audiobook, file) in a file of their own beside the library
  final editions = await SqliteEditionStore.open('$databases/editions.db');
  final harness = Harness.open(
    settings,
    controller,
    library: library,
    editions: editions,
  );
  await harness.start();
  registerTablerLicence();
  registerSpeechLicences();
  runApp(TippaniApp(controller: controller, harness: harness));
}
