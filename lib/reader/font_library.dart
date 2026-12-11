/// The fonts a reader has added, kept on the server and mirrored on this phone (Tippani ADR-0969 on the server).
///
/// The server holds one list for the account, so a font added on the web is on the phone and the other way round; this
/// object reads that list when the phone connects and when the reader opens, keeps each file in the app's folder, and
/// registers it with Flutter under `user:<family>` so the app can print the name in its own face. The book engine is told
/// the same list as `@font-face` rules over the loopback ([ReaderServer.offerFont]).
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../api/api_client.dart';

/// One font file of the account's.
class UserFont {
  const UserFont({
    required this.id,
    required this.family,
    required this.style,
    required this.weight,
    required this.format,
    required this.size,
    required this.sha256,
  });

  final int id;
  final String family;

  /// `normal` or `italic`.
  final String style;
  final int weight;

  /// `ttf`, `otf`, `woff` or `woff2`.
  final String format;
  final int size;
  final String sha256;

  /// The family name Flutter knows it under.
  String get flutterFamily => 'user:$family';

  String get fileName => '$id-${sha256.substring(0, 12)}.$format';

  static UserFont? fromJson(Object? j) {
    if (j is! Map) return null;
    final id = j['id'], family = j['family'], sha = j['sha256'];
    if (id is! num || family is! String || family.isEmpty) return null;
    if (sha is! String || sha.length < 12) return null;
    return UserFont(
      id: id.toInt(),
      family: family,
      style: j['style'] == 'italic' ? 'italic' : 'normal',
      weight: j['weight'] is num ? (j['weight'] as num).toInt() : 400,
      format: (j['format'] as String? ?? 'ttf').toLowerCase(),
      size: j['size'] is num ? (j['size'] as num).toInt() : 0,
      sha256: sha,
    );
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'family': family,
    'style': style,
    'weight': weight,
    'format': format,
    'size': size,
    'sha256': sha256,
  };
}

typedef FontRegistrar = Future<void> Function(
  String family,
  List<Uint8List> files,
);

Future<void> _registerWithFlutter(String family, List<Uint8List> files) async {
  final loader = FontLoader(family);
  for (final f in files) {
    loader.addFont(Future.value(ByteData.sublistView(f)));
  }
  await loader.load();
}

class FontLibrary extends ChangeNotifier {
  FontLibrary({
    required this.api,
    required this.folder,
    FontRegistrar? register,
  }) : _register = register ?? _registerWithFlutter,
       _loaded = false;

  /// A library with nothing behind it, for before the app has set one up and for a test that has no fonts.
  FontLibrary.none()
    : api = (() => null),
      folder = (() async => throw StateError('no font folder')),
      _register = _registerWithFlutter,
      _loaded = true;

  /// The app's one library, set up by the harness.
  static FontLibrary instance = FontLibrary.none();

  /// A client for the paired server, or null when there is none. The library closes it.
  final ApiClient? Function() api;
  final Future<Directory> Function() folder;
  final FontRegistrar _register;

  List<UserFont> fonts = const [];
  Object? lastError;
  bool _loaded;
  final _registered = <String>{};

  Future<File> _index() async => File('${(await folder()).path}/index.json');

  Future<File> fileOf(UserFont f) async =>
      File('${(await folder()).path}/${f.fileName}');

  /// Reads what this phone already holds, so the list is there with no connection.
  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final f = await _index();
      if (await f.exists()) {
        final j = jsonDecode(await f.readAsString());
        if (j is List) {
          fonts = [
            for (final e in j)
              if (UserFont.fromJson(e) != null) UserFont.fromJson(e)!,
          ];
        }
      }
    } on Object {
      fonts = const [];
    }
    await _registerAll();
    notifyListeners();
  }

  Future<void> _registerAll() async {
    final byFamily = <String, List<UserFont>>{};
    for (final f in fonts) {
      byFamily.putIfAbsent(f.family, () => []).add(f);
    }
    for (final e in byFamily.entries) {
      final key = e.value.map((f) => f.fileName).join('|');
      if (_registered.contains('${e.key}#$key')) continue;
      final files = <Uint8List>[];
      for (final f in e.value) {
        final file = await fileOf(f);
        // woff and woff2 are for the book engine only: Flutter reads ttf and otf
        if ((f.format == 'ttf' || f.format == 'otf') && await file.exists()) {
          files.add(await file.readAsBytes());
        }
      }
      if (files.isEmpty) continue;
      try {
        await _register('user:${e.key}', files);
        _registered.add('${e.key}#$key');
      } on Object {
        // a file that is not a font is left out of the app's own drawing
      }
    }
  }

  /// Asks the server for the list and fetches what this phone lacks; with no connection the phone keeps what it has.
  Future<void> refresh() async {
    await load();
    final client = api();
    if (client == null) return;
    try {
      final j = await client.getJson('/fonts');
      final raw = j is Map ? j['fonts'] : null;
      if (raw is! List) return;
      final next = [
        for (final e in raw)
          if (UserFont.fromJson(e) != null) UserFont.fromJson(e)!,
      ];
      final dir = await folder();
      await dir.create(recursive: true);
      for (final f in next) {
        final file = await fileOf(f);
        if (await file.exists()) continue;
        final bytes = await client.getBytes('/fonts/${f.id}/file');
        await file.writeAsBytes(bytes);
      }
      // a file the server no longer lists is removed from the phone
      final keep = {for (final f in next) f.fileName, 'index.json'};
      await for (final e in dir.list()) {
        if (e is File && !keep.contains(e.uri.pathSegments.last)) {
          try {
            await e.delete();
          } on Object {
            // left for the next refresh
          }
        }
      }
      fonts = next;
      await (await _index()).writeAsString(
        jsonEncode([for (final f in next) f.toJson()]),
      );
      lastError = null;
      await _registerAll();
      notifyListeners();
    } on Object catch (e) {
      lastError = e;
      notifyListeners();
    } finally {
      client.close();
    }
  }

  /// Sends a font file to the server (family, style and weight are guessed there from the file name when not given) and
  /// takes the new list. Throws what the server said when it refuses.
  Future<void> add(
    Uint8List bytes,
    String fileName, {
    String? family,
    String? style,
    int? weight,
  }) async {
    final client = api();
    if (client == null) throw StateError('not connected');
    try {
      await client.postFile(
        '/fonts',
        'file',
        bytes,
        fileName,
        fields: {
          if (family != null && family.isNotEmpty) 'family': family,
          'style': ?style,
          'weight': ?(weight == null ? null : '$weight'),
        },
      );
    } finally {
      client.close();
    }
    await refresh();
  }

  Future<void> remove(UserFont f) async {
    final client = api();
    if (client == null) throw StateError('not connected');
    try {
      await client.delete('/fonts/${f.id}');
    } finally {
      client.close();
    }
    await refresh();
  }

  /// The families, one entry each, in the order the server lists them.
  List<String> get families => [
    for (final f in fonts)
      if (fonts.firstWhere((o) => o.family == f.family) == f) f.family,
  ];

  /// What the book engine is told, one `@font-face` per file, from the loopback's address.
  List<Map<String, Object?>> faces(String origin) => [
    for (final f in fonts)
      {
        'family': f.family,
        'style': f.style,
        'weight': f.weight,
        'url': '$origin/ufont/${f.id}.${f.format}',
        'format': f.format,
      },
  ];
}
