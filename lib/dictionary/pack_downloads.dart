/// The dictionary packs a reader can download, from the fluenough repository's `decks-live` branch, and the ones on this phone
/// (Tippani ADR-0094). A download is checked file by file against the checksums in the catalogue, kept alive in the background
/// and resumed through a lost connection like every other download here (ADR-0092).
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../harness/transfers.dart';

/// A pack the catalogue offers.
class PackOffer {
  const PackOffer({
    required this.code,
    required this.name,
    required this.bytes,
    required this.words,
    required this.files,
  });

  final String code;
  final String name;
  final int bytes;
  final int words;
  final List<({String path, int bytes, String sha256})> files;
}

class PackDownloads extends ChangeNotifier {
  PackDownloads({
    required this.folder,
    http.Client Function()? client,
    this.base = 'https://raw.githubusercontent.com/aaronified/fluenough/decks-live/dictionaries',
    this.respite = const Respite(),
  }) : _client = client ?? http.Client.new;

  /// Where the packs are kept, one folder per language code.
  final Future<Directory> Function() folder;
  final http.Client Function() _client;
  final String base;
  final Respite respite;

  List<PackOffer>? _catalogue;

  /// Fraction done by language code, for the packs coming now.
  final progress = <String, double>{};

  /// A failure by language code, in a word: `offline`, `checksum`, `unavailable`.
  final failed = <String, String>{};

  Future<List<PackOffer>> catalogue({bool refresh = false}) async {
    if (_catalogue != null && !refresh) return _catalogue!;
    final c = _client();
    try {
      final r = await c
          .get(Uri.parse('$base/index.json'))
          .timeout(const Duration(seconds: 20));
      if (r.statusCode != 200) return _catalogue ?? const [];
      final j = jsonDecode(utf8.decode(r.bodyBytes));
      final langs = j is Map ? j['languages'] : null;
      if (langs is! Map) return const [];
      final out = <PackOffer>[];
      for (final e in langs.entries) {
        final v = e.value;
        if (v is! Map || (v['state'] != 'complete' && v['state'] != null)) {
          continue;
        }
        final files = [
          if (v['files'] is List)
            for (final f in v['files'] as List)
              if (f is Map && f['path'] is String && f['sha256'] is String)
                (
                  path: f['path'] as String,
                  bytes: (f['bytes'] as num?)?.toInt() ?? 0,
                  sha256: f['sha256'] as String,
                ),
        ];
        if (files.isEmpty) continue;
        out.add(
          PackOffer(
            code: '${e.key}',
            name: v['name'] as String? ?? '${e.key}',
            bytes:
                (v['bytes'] as num?)?.toInt() ??
                files.fold(0, (a, f) => a + f.bytes),
            words: (v['words'] as num?)?.toInt() ?? 0,
            files: files,
          ),
        );
      }
      out.sort((a, b) => a.name.compareTo(b.name));
      return _catalogue = out;
    } on Object {
      return _catalogue ?? const [];
    } finally {
      c.close();
    }
  }

  Future<Directory> dirOf(String code) async =>
      Directory('${(await folder()).path}/$code');

  /// The language codes whose pack is on this phone and whole (its manifest is the last file kept).
  Future<Set<String>> installed() async {
    final root = await folder();
    if (!await root.exists()) return {};
    return {
      await for (final e in root.list())
        if (e is Directory && await File('${e.path}/ready.json').exists())
          e.uri.pathSegments.where((s) => s.isNotEmpty).last,
    };
  }

  bool downloading(String code) => progress.containsKey(code);

  /// Downloads the pack for [code]; true when it is whole and checked. A file already kept with the right checksum is not fetched again.
  Future<bool> download(String code) async {
    if (downloading(code)) return false;
    final offer = (await catalogue()).where((o) => o.code == code).firstOrNull;
    if (offer == null) {
      failed[code] = 'unavailable';
      notifyListeners();
      return false;
    }
    progress[code] = 0;
    failed.remove(code);
    notifyListeners();
    final dir = await dirOf(code);
    await dir.create(recursive: true);
    final total = offer.files.fold<int>(
      0,
      (a, f) => a + (f.bytes > 0 ? f.bytes : 1),
    );
    var done = 0;
    try {
      await Transfers.instance.run(
        offer.name,
        () => withRespite((alive) async {
          for (final f in offer.files) {
            final name = f.path.split('/').last;
            final file = File('${dir.path}/$name');
            if (await file.exists() &&
                sha256.convert(await file.readAsBytes()).toString() ==
                    f.sha256) {
              continue;
            }
            final c = _client();
            try {
              final r = await c
                  .get(Uri.parse('$base/${f.path}'))
                  .timeout(const Duration(seconds: 60));
              if (r.statusCode != 200) {
                throw HttpException('HTTP ${r.statusCode}');
              }
              alive();
              if (sha256.convert(r.bodyBytes).toString() != f.sha256) {
                throw const _Checksum();
              }
              await file.writeAsBytes(r.bodyBytes);
            } finally {
              c.close();
            }
            done += f.bytes > 0 ? f.bytes : 1;
            progress[code] = (done / total).clamp(0, 1).toDouble();
            notifyListeners();
          }
        }, respite: respite),
      );
      await File('${dir.path}/ready.json')
          .writeAsString(jsonEncode({'code': code, 'version': 1}));
      return true;
    } on _Checksum {
      failed[code] = 'checksum';
      return false;
    } on Object {
      failed[code] = 'offline';
      return false;
    } finally {
      progress.remove(code);
      notifyListeners();
    }
  }

  Future<void> remove(String code) async {
    final dir = await dirOf(code);
    if (await dir.exists()) await dir.delete(recursive: true);
    notifyListeners();
  }
}

class _Checksum implements Exception {
  const _Checksum();
}
