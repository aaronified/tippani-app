/// Looking a word up: the bundled English pack, a pack downloaded for another language, or Wiktionary itself when the phone
/// has no pack for it (Tippani ADR-0094).
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'entry.dart';
import 'pack.dart';
import 'pack_downloads.dart';
import 'wiktionary_live.dart';

/// The pack that comes in the app's assets (`assets/dictionary/<code>/`).
class AssetPackSource implements PackSource {
  const AssetPackSource(this.prefix, {this.load});

  final String prefix;
  final Future<ByteData> Function(String key)? load;

  @override
  Future<Uint8List?> read(String file) async {
    try {
      final d = await (load ?? rootBundle.load)('$prefix$file');
      return d.buffer.asUint8List(d.offsetInBytes, d.lengthInBytes);
    } on Object {
      return null;
    }
  }
}

/// What a lookup found and what else could be done about it.
class DictResult {
  const DictResult({
    required this.word,
    required this.language,
    this.entries = const [],
    this.offer,
    this.noPack = false,
    this.unreachable = false,
  });

  final String word;
  final String language;
  final List<DictEntry> entries;

  /// A pack to download for this language, when the entries came from Wiktionary or are missing and one exists.
  final PackOffer? offer;

  /// Nothing was found, and the phone has no pack for the language to say it is not in there.
  final bool noPack;

  /// Wiktionary was to be asked and could not be reached, so "not found" is not known.
  final bool unreachable;

  bool get found => entries.isNotEmpty;
}

/// The language code a book or a person means: `en-GB` and `EN` are `en`.
String baseLanguage(String code) {
  final c = code.trim().toLowerCase().replaceAll('_', '-');
  return c.isEmpty ? '' : c.split('-').first;
}

class DictionaryService extends ChangeNotifier {
  DictionaryService({
    required this.downloads,
    PackSource? bundledEnglish,
    WiktionaryLive? live,
    this.allowLive = true,
  }) : _bundled =
           bundledEnglish ?? const AssetPackSource('assets/dictionary/en/'),
       _live = live ?? WiktionaryLive();

  final PackDownloads downloads;
  final PackSource _bundled;
  final WiktionaryLive _live;

  /// Whether Wiktionary may be asked when no pack has the word.
  bool allowLive;

  final _packs = <String, DictPack?>{};

  /// The app's one service, set up by the harness.
  static DictionaryService? instance;

  Future<DictPack?> _pack(String lang) async {
    if (_packs.containsKey(lang) && _packs[lang] != null) return _packs[lang];
    DictPack? p;
    if (lang == 'en') {
      p = await DictPack.open(_bundled);
    } else {
      final dir = await downloads.dirOf(lang);
      if (await downloads.installed().then((s) => s.contains(lang))) {
        p = await DictPack.open(DirectoryPackSource(dir));
      }
    }
    return _packs[lang] = p;
  }

  /// Forgets what was read of a language's pack, after one was downloaded or removed.
  void forget(String lang) {
    _packs.remove(lang);
    notifyListeners();
  }

  Future<DictResult> lookup(String word, String language) async {
    final lang = baseLanguage(language).isEmpty ? 'en' : baseLanguage(language);
    final w = word.trim();
    final pack = await _pack(lang);
    if (pack != null) {
      var entries = await pack.lookup(w);
      if (entries.isEmpty && w.contains(' ')) {
        entries = await pack.lookup(w.split(RegExp(r'\s+')).first);
      }
      if (entries.isNotEmpty) {
        return DictResult(word: w, language: lang, entries: entries);
      }
    }
    final live = allowLive ? await _live.lookup(w, lang) : const <DictEntry>[];
    final entries = live ?? const <DictEntry>[];
    PackOffer? offer;
    if (pack == null) {
      offer = (await downloads.catalogue())
          .where((o) => o.code == lang)
          .firstOrNull;
    }
    return DictResult(
      word: w,
      language: lang,
      entries: entries,
      offer: offer,
      noPack: entries.isEmpty && pack == null,
      unreachable: live == null,
    );
  }
}
