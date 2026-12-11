/// Reads a dictionary pack: the fluenough format 1 (`manifest.json`, entry shards `e0000.jsonl.gz`, a search index
/// `i0000.tsv.gz`), from the app's assets or from the folder a download kept it in (Tippani ADR-0094).
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import 'entry.dart';

/// Where a pack's files are read from.
abstract class PackSource {
  /// The bytes of [file] in the pack, or null when it is not there.
  Future<Uint8List?> read(String file);
}

class DirectoryPackSource implements PackSource {
  const DirectoryPackSource(this.dir);

  final Directory dir;

  @override
  Future<Uint8List?> read(String file) async {
    final f = File('${dir.path}/$file');
    return await f.exists() ? f.readAsBytes() : null;
  }
}

/// The key a word is searched under: lower case, and the marks of Latin letters taken off ("Häuser" is "hauser").
String searchKey(String word) {
  final lower = word.trim().toLowerCase();
  final b = StringBuffer();
  for (final r in lower.runes) {
    b.write(_plain[String.fromCharCode(r)] ?? String.fromCharCode(r));
  }
  return b.toString();
}

const _plain = <String, String>{
  'à': 'a',
  'á': 'a',
  'â': 'a',
  'ã': 'a',
  'ä': 'a',
  'å': 'a',
  'ā': 'a',
  'ă': 'a',
  'ą': 'a',
  'ç': 'c',
  'ć': 'c',
  'č': 'c',
  'ď': 'd',
  'đ': 'd',
  'è': 'e',
  'é': 'e',
  'ê': 'e',
  'ë': 'e',
  'ē': 'e',
  'ė': 'e',
  'ę': 'e',
  'ě': 'e',
  'ğ': 'g',
  'ì': 'i',
  'í': 'i',
  'î': 'i',
  'ï': 'i',
  'ī': 'i',
  'ı': 'i',
  'ł': 'l',
  'ń': 'n',
  'ñ': 'n',
  'ň': 'n',
  'ò': 'o',
  'ó': 'o',
  'ô': 'o',
  'õ': 'o',
  'ö': 'o',
  'ø': 'o',
  'ō': 'o',
  'ő': 'o',
  'ř': 'r',
  'ś': 's',
  'š': 's',
  'ş': 's',
  'ť': 't',
  'ţ': 't',
  'ù': 'u',
  'ú': 'u',
  'û': 'u',
  'ü': 'u',
  'ū': 'u',
  'ů': 'u',
  'ű': 'u',
  'ý': 'y',
  'ÿ': 'y',
  'ź': 'z',
  'ż': 'z',
  'ž': 'z',
};

class DictPack {
  DictPack._(this.language, this.name, this._source, this._m);

  final String language;
  final String name;
  final PackSource _source;
  final Map<String, Object?> _m;

  /// The newest pack format this reader understands.
  static const supportedFormat = 1;

  static Future<DictPack?> open(PackSource source) async {
    final raw = await source.read('manifest.json');
    if (raw == null) return null;
    final Object? j;
    try {
      j = jsonDecode(utf8.decode(raw));
    } on Object {
      return null;
    }
    if (j is! Map) return null;
    final m = j.cast<String, Object?>();
    final format = m['format'];
    if (format is! num || format > supportedFormat) return null;
    final lang = m['language'];
    if (lang is! String || lang.isEmpty) return null;
    return DictPack._(lang, m['name'] as String? ?? lang, source, m);
  }

  List<Map<String, Object?>> _list(String k) => [
    if (_m[k] is List)
      for (final e in _m[k] as List)
        if (e is Map) e.cast<String, Object?>(),
  ];

  /// The words in the pack, for a count on a screen.
  int get entryCount {
    final c = _m['counts'];
    return c is Map && c['entries'] is num ? (c['entries'] as num).toInt() : 0;
  }

  /// The Wiktionary page address template (`{title}`), for the credit line.
  String get pageUrl {
    final s = _m['sources'];
    final w = s is Map ? s['w'] : null;
    return w is Map && w['page_url'] is String ? w['page_url'] as String : '';
  }

  final _shards = <String, List<String>>{};
  final _indexes = <String, Map<String, List<List<int>>>>{};

  Future<List<String>> _lines(String file) async {
    final cached = _shards[file];
    if (cached != null) return cached;
    final bytes = await _source.read(file);
    if (bytes == null) return const [];
    final lines = const LineSplitter().convert(utf8.decode(gzip.decode(bytes)));
    if (_shards.length > 6) _shards.remove(_shards.keys.first);
    return _shards[file] = lines;
  }

  Future<Map<String, List<List<int>>>> _index(String file) async {
    final cached = _indexes[file];
    if (cached != null) return cached;
    final bytes = await _source.read(file);
    final out = <String, List<List<int>>>{};
    if (bytes != null) {
      for (final line in const LineSplitter().convert(
        utf8.decode(gzip.decode(bytes)),
      )) {
        final cols = line.split('\t');
        if (cols.isEmpty || cols.first.isEmpty) continue;
        List<int> ids(int i) => i < cols.length && cols[i].isNotEmpty
            ? [
                for (final n in cols[i].split(','))
                  if (int.tryParse(n) != null) int.parse(n),
              ]
            : const [];
        out[cols.first] = [ids(1), ids(2)];
      }
    }
    if (_indexes.length > 2) _indexes.remove(_indexes.keys.first);
    return _indexes[file] = out;
  }

  /// The entries for [word]: the words spelled so first, then those it is an inflected form of ("ging" finds "gehen").
  Future<List<DictEntry>> lookup(String word, {int limit = 8}) async {
    final key = searchKey(word);
    if (key.isEmpty) return const [];
    final files = _list('index');
    String? file;
    for (final f in files) {
      if ((f['first'] as String? ?? '').compareTo(key) <= 0) {
        file = f['f'] as String?;
      }
    }
    if (file == null) return const [];
    final hit = (await _index(file))[key];
    if (hit == null) return const [];
    final ids = [...hit[0], ...hit[1]];
    final out = <DictEntry>[];
    final seen = <int>{};
    final shards = _list('entries');
    for (final id in ids) {
      if (!seen.add(id) || out.length >= limit) continue;
      Map<String, Object?>? shard;
      for (final s in shards) {
        final n = (s['n'] as num).toInt();
        if (id >= n && id < n + (s['count'] as num).toInt()) {
          shard = s;
          break;
        }
      }
      if (shard == null) continue;
      final lines = await _lines(shard['f'] as String);
      final at = id - (shard['n'] as num).toInt();
      if (at >= lines.length) continue;
      final e = DictEntry.fromPack(
        jsonDecode(lines[at]),
        language,
        pageUrl: pageUrl,
      );
      if (e != null) out.add(e);
    }
    return out;
  }

  /// Checks every file of the pack against the checksum in its manifest; the names of those that are missing or do not match.
  Future<List<String>> verify() async {
    final bad = <String>[];
    for (final k in const ['entries', 'index', 'gloss']) {
      for (final f in _list(k)) {
        final name = f['f'] as String;
        final bytes = await _source.read(name);
        if (bytes == null || sha256.convert(bytes).toString() != f['sha256']) {
          bad.add(name);
        }
      }
    }
    return bad;
  }
}
