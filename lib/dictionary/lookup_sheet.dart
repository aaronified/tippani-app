import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/l10n.dart';
import '../text/language_names.dart';
import '../theme/tabler.dart';
import 'dictionary_service.dart';
import 'entry.dart';
import 'saved_words.dart';
import 'wiki_lookup.dart';

/// What a word means, from the dictionary of the book's language (Tippani ADR-0094). A word inside a definition is looked up in
/// the same sheet and Back returns to the last one; a star keeps the word; the credit line is Wiktionary's licence asking.
class DictionarySheet extends StatefulWidget {
  const DictionarySheet({
    super.key,
    required this.word,
    required this.language,
    required this.service,
    required this.saved,
    this.workId,
    this.workTitle = '',
    this.onSearchBook,
    this.onManage,
    this.openLink,
    this.wiki,
  });

  final String word;
  final String language;
  final DictionaryService service;
  final SavedWords saved;
  final int? workId;
  final String workTitle;

  /// Closes the sheet and searches the book for the word.
  final void Function(String word)? onSearchBook;

  /// Opens where dictionaries are downloaded and removed.
  final VoidCallback? onManage;
  final Future<void> Function(Uri url)? openLink;

  /// Wikipedia and Fandom beside the dictionary; without it the sheet is the dictionary alone.
  final WikiLookup? wiki;

  @override
  State<DictionarySheet> createState() => _DictionarySheetState();
}

class _DictionarySheetState extends State<DictionarySheet> {
  final _history = <String>[];
  late String _word = widget.word;
  late final String _lang = baseLanguage(widget.language).isEmpty
      ? 'en'
      : baseLanguage(widget.language);
  Future<DictResult>? _result;
  Future<WikiResult>? _wikiResult;

  /// 0 the dictionary, 1 Wikipedia, 2 Fandom.
  int _tab = 0;
  final _taps = <TapGestureRecognizer>[];

  @override
  void initState() {
    super.initState();
    widget.saved.load();
    widget.saved.addListener(_changed);
    widget.service.downloads.addListener(_changed);
    _look();
  }

  @override
  void dispose() {
    widget.saved.removeListener(_changed);
    widget.service.downloads.removeListener(_changed);
    for (final t in _taps) {
      t.dispose();
    }
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  void _look() {
    _result = widget.service.lookup(_word, _lang);
    _wikiResult = null;
    _tab = 0;
  }

  void _pick(int tab) {
    setState(() {
      _tab = tab;
      if (tab != 0) {
        _wikiResult ??= widget.wiki!.lookup(
          _word,
          _lang,
          workId: widget.workId,
        );
      }
    });
  }

  Widget _wikiBody(BuildContext context, bool fandom) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return FutureBuilder<WikiResult>(
      future: _wikiResult,
      builder: (context, snap) {
        if (!snap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final page = fandom ? snap.data!.fandom : snap.data!.wikipedia;
        if (page == null) {
          return Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              context.tr(
                fandom
                    ? 'app.dictionary.no_fandom'
                    : 'app.dictionary.no_wikipedia',
              ),
              key: const ValueKey('wiki-none'),
            ),
          );
        }
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
          children: [
            Text(
              page.title,
              style: text.titleLarge?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Text(page.extract, style: text.bodyLarge),
            if (page.url.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: InkWell(
                  key: const ValueKey('wiki-credit'),
                  onTap: () => _open(Uri.parse(page.url)),
                  child: Text(
                    context.tr(
                      fandom
                          ? 'app.dictionary.credit_fandom'
                          : 'app.dictionary.credit_wikipedia',
                    ),
                    style: text.bodySmall?.copyWith(
                      color: scheme.primary,
                      decoration: TextDecoration.underline,
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  void _go(String word) {
    final w = word.replaceAll(
      RegExp(r'^[^\p{L}\p{N}]+|[^\p{L}\p{N}]+$', unicode: true),
      '',
    );
    if (w.isEmpty || w == _word) return;
    setState(() {
      _history.add(_word);
      _word = w;
      _look();
    });
  }

  void _back() {
    setState(() {
      _word = _history.removeLast();
      _look();
    });
  }

  Future<void> _download(DictResult r) async {
    final offer = r.offer;
    if (offer == null) return;
    final ok = await widget.service.downloads.download(offer.code);
    if (ok) {
      widget.service.forget(offer.code);
      if (mounted) setState(_look);
    }
  }

  /// The words of a definition as separate taps, each looked up in this sheet.
  List<InlineSpan> _words(String text, TextStyle? style) {
    final out = <InlineSpan>[];
    for (final m in RegExp(
      r'(\p{L}[\p{L}\p{M}\p{N}\x27’-]*)|([^\p{L}]+)',
      unicode: true,
    ).allMatches(text)) {
      final w = m.group(1);
      if (w == null) {
        out.add(TextSpan(text: m.group(0), style: style));
      } else {
        final t = TapGestureRecognizer()..onTap = () => _go(w);
        _taps.add(t);
        out.add(TextSpan(text: w, style: style, recognizer: t));
      }
    }
    return out;
  }

  Widget _entry(BuildContext context, DictEntry e) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            children: [
              Text(
                e.headword,
                style: text.titleLarge?.copyWith(fontWeight: FontWeight.w700),
              ),
              if (e.partOfSpeech.isNotEmpty)
                Chip(
                  label: Text(partOfSpeechName(e.partOfSpeech)),
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                ),
              if (e.gender.isNotEmpty)
                Text(
                  e.gender,
                  style: text.bodyMedium?.copyWith(color: scheme.outline),
                ),
              if (e.ipa.isNotEmpty)
                Text(
                  '/${e.ipa}/',
                  style: text.bodyMedium?.copyWith(color: scheme.outline),
                ),
            ],
          ),
          const SizedBox(height: 6),
          for (var i = 0; i < e.senses.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 26,
                    child: Text(
                      '${i + 1}.',
                      style: text.bodyMedium?.copyWith(color: scheme.outline),
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text.rich(
                          TextSpan(
                            children: [
                              if (e.senses[i].tags.isNotEmpty)
                                TextSpan(
                                  text: '${e.senses[i].tags.join(', ')}  ',
                                  style: text.bodySmall?.copyWith(
                                    color: scheme.outline,
                                    fontStyle: FontStyle.italic,
                                  ),
                                ),
                              ..._words(e.senses[i].gloss, text.bodyLarge),
                            ],
                          ),
                        ),
                        for (final ex in e.senses[i].examples.take(2))
                          Padding(
                            padding: const EdgeInsets.only(top: 3),
                            child: Text(
                              ex.translation.isEmpty
                                  ? ex.text
                                  : '${ex.text} — ${ex.translation}',
                              style: text.bodyMedium?.copyWith(
                                color: scheme.outline,
                                fontStyle: FontStyle.italic,
                              ),
                            ),
                          ),
                        if (e.senses[i].synonyms.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 3),
                            child: Text(
                              '${context.tr('app.dictionary.synonyms')}: ${e.senses[i].synonyms.join(', ')}',
                              style: text.bodySmall?.copyWith(
                                color: scheme.outline,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          if (e.etymology.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                readableNote(e.etymology),
                style: text.bodySmall?.copyWith(color: scheme.outline),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _open(Uri u) =>
      (widget.openLink ??
      (u) async => launchUrl(u, mode: LaunchMode.externalApplication))(u);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final saved = widget.saved.isSaved(_lang, _word);
    return Column(
      children: [
        // the word starts on the page's 16, as the entries under it do; the back arrow, when there is one, sits in
        // that room with its own padding
        Padding(
          padding: EdgeInsetsDirectional.fromSTEB(
            _history.isEmpty ? 16 : 4,
            0,
            8,
            0,
          ),
          child: Row(
            children: [
              if (_history.isNotEmpty)
                IconButton(
                  tooltip: context.tr('app.dictionary.back'),
                  icon: const Icon(Ti.arrowLeft),
                  onPressed: _back,
                ),
              Expanded(
                // the word looked up is the thing read here, so a long one wraps rather than losing its end
                child: Text(_word, style: text.titleMedium),
              ),
              ActionChip(
                key: const ValueKey('dictionary-language'),
                label: Text(_lang.toUpperCase()),
                avatar: const Icon(Ti.language, size: 18),
                onPressed: widget.onManage,
              ),
              IconButton(
                key: const ValueKey('save-word'),
                tooltip: context.tr(
                  saved ? 'app.dictionary.unsave' : 'app.dictionary.save',
                ),
                icon: Icon(
                  saved ? Ti.starFilled : Ti.star,
                  color: saved ? scheme.primary : null,
                ),
                onPressed: () async {
                  final r = await _result;
                  if (saved) {
                    final w = widget.saved.find(_lang, _word);
                    if (w != null) await widget.saved.remove(w);
                  } else {
                    await widget.saved.save(
                      _lang,
                      _word,
                      entry: r != null && r.found ? r.entries.first : null,
                      workId: widget.workId,
                      workTitle: widget.workTitle,
                    );
                  }
                },
              ),
              if (widget.onSearchBook != null)
                IconButton(
                  tooltip: context.tr('app.dictionary.search_book'),
                  icon: const Icon(Ti.search),
                  onPressed: () => widget.onSearchBook!(_word),
                ),
            ],
          ),
        ),
        const Divider(height: 1),
        if (widget.wiki != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: SegmentedButton<int>(
              segments: [
                ButtonSegment(
                  value: 0,
                  label: Text(context.tr('app.dictionary.tab_dictionary')),
                ),
                ButtonSegment(
                  value: 1,
                  label: Text(context.tr('app.dictionary.tab_wikipedia')),
                ),
                ButtonSegment(
                  value: 2,
                  label: Text(context.tr('app.dictionary.tab_fandom')),
                ),
              ],
              selected: {_tab},
              onSelectionChanged: (v) => _pick(v.first),
            ),
          ),
        Expanded(
          child: _tab != 0
              ? _wikiBody(context, _tab == 2)
              : FutureBuilder<DictResult>(
                  future: _result,
                  builder: (context, snap) {
                    if (!snap.hasData) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    final r = snap.data!;
                    final busy =
                        r.offer != null &&
                        widget.service.downloads.downloading(r.offer!.code);
                    return ListView(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
                      children: [
                        if (!r.found)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: Text(
                              context.tr(
                                // only point at a download when there is one to offer, never at an empty list
                                r.noPack && r.offer != null
                                    ? 'app.dictionary.none_here_no_pack'
                                    : 'app.dictionary.none_here',
                              ),
                              key: const ValueKey('dictionary-none'),
                            ),
                          ),
                        for (final e in r.entries) _entry(context, e),
                        if (r.offer != null)
                          Card(
                            child: ListTile(
                              key: const ValueKey('download-pack'),
                              leading: busy
                                  ? SizedBox(
                                      width: 24,
                                      height: 24,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        value: widget
                                            .service
                                            .downloads
                                            .progress[r.offer!.code],
                                      ),
                                    )
                                  : const Icon(Ti.download),
                              title: Text(
                                context.tr('app.dictionary.download', {
                                  'language': r.offer!.name,
                                }),
                              ),
                              subtitle: Text(
                                context.tr('app.dictionary.download_sub', {
                                  'size': (r.offer!.bytes / 1048576)
                                      .toStringAsFixed(1),
                                  'words': '${r.offer!.words}',
                                }),
                              ),
                              onTap: busy ? null : () => _download(r),
                            ),
                          ),
                        if (widget.service.downloads.failed[r.offer?.code ?? '']
                            case final why?)
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Text(
                              context.tr('app.dictionary.failed_$why'),
                              style: TextStyle(color: scheme.error),
                            ),
                          ),
                        if (r.entries.isNotEmpty &&
                            r.entries.first.pageUrl.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: InkWell(
                              key: const ValueKey('wiktionary-credit'),
                              onTap: () =>
                                  _open(Uri.parse(r.entries.first.pageUrl)),
                              child: Text(
                                context.tr('app.dictionary.credit'),
                                style: text.bodySmall?.copyWith(
                                  color: scheme.primary,
                                  decoration: TextDecoration.underline,
                                ),
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
        ),
      ],
    );
  }
}

/// A dictionary's note as a person reads it: Wiktionary writes a note of several parts as a wiki list ("* As an English
/// surname ... * As a French surname ..."), and its asterisks are markup, not words. Each part goes on its own line
/// behind a bullet; a note with one part loses its asterisk.
String readableNote(String note) {
  final parts = note
      .split(RegExp(r'(?:^|\s)\*+\s+'))
      .map((p) => p.trim())
      .where((p) => p.isNotEmpty)
      .toList();
  if (parts.length < 2) return parts.isEmpty ? note.trim() : parts.single;
  return parts.map((p) => '• $p').join('\n');
}
