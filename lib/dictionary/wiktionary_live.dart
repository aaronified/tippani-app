/// A word looked up on Wiktionary itself, for a language whose pack is not on the phone (Tippani ADR-0094). The request goes
/// to Wiktionary's own definition service with the word and nothing else: no account, no book, no device.
library;

import 'dart:convert';

import 'package:http/http.dart' as http;

import 'entry.dart';

class WiktionaryLive {
  WiktionaryLive({
    http.Client Function()? client,
    this.host = 'en.wiktionary.org',
  }) : _client = client ?? http.Client.new;

  final http.Client Function() _client;
  final String host;

  /// The entries for [word] in the language with this code: empty when Wiktionary has none, null when it could not be
  /// asked (no connection, or an answer that is neither a definition nor "not found").
  Future<List<DictEntry>?> lookup(String word, String language) async {
    final w = word.trim();
    if (w.isEmpty) return const [];
    final client = _client();
    try {
      final r = await client
          .get(
            Uri.https(
              host,
              '/api/rest_v1/page/definition/${Uri.encodeComponent(w)}',
            ),
            headers: const {
              'Accept': 'application/json',
              'User-Agent': 'Tippani/1 (a reader app)',
            },
          )
          .timeout(const Duration(seconds: 12));
      // 404 is a word it does not have; 400 a title it cannot have
      if (r.statusCode == 404 || r.statusCode == 400) return const [];
      if (r.statusCode != 200) return null;
      final j = jsonDecode(utf8.decode(r.bodyBytes));
      if (j is! Map) return null;
      final sections = j[language];
      if (sections is! List) return const [];
      final page = 'https://$host/wiki/${Uri.encodeComponent(w)}';
      return [
        for (final s in sections)
          if (s is Map)
            ...[_entry(s, w, language, page)].whereType<DictEntry>(),
      ];
    } on Object {
      return null;
    } finally {
      client.close();
    }
  }

  static DictEntry? _entry(Map s, String word, String language, String page) {
    final defs = [
      if (s['definitions'] is List)
        for (final d in s['definitions'] as List)
          if (d is Map && _text(d['definition']).isNotEmpty)
            DictSense(
              _text(d['definition']),
              examples: [
                if (d['examples'] is List)
                  for (final e in d['examples'] as List)
                    if (_text(e).isNotEmpty) DictExample(_text(e)),
              ].take(2).toList(),
            ),
    ];
    if (defs.isEmpty) return null;
    return DictEntry(
      headword: word,
      partOfSpeech: _pos(s['partOfSpeech']),
      language: language,
      senses: defs.take(8).toList(),
      source: 'wiktionary',
      pageUrl: page,
    );
  }

  static String _pos(Object? v) {
    final p = (v is String ? v : '').toLowerCase();
    return switch (p) {
      'adjective' => 'adj',
      'adverb' => 'adv',
      'preposition' => 'prep',
      'conjunction' => 'conj',
      'pronoun' => 'pron',
      'interjection' => 'intj',
      _ => p,
    };
  }

  /// Wiktionary sends its definitions as small pieces of HTML: tags are dropped and the common entities read.
  static String _text(Object? v) {
    if (v is! String) return '';
    return v
        .replaceAll(RegExp(r'<[^>]*>'), '')
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll('&nbsp;', ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }
}
