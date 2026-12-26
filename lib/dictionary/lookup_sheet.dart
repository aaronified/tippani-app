import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/l10n.dart';
import '../text/language_names.dart';
import '../theme/icon_sizes.dart';
import '../theme/tabler.dart';
import 'dictionary_service.dart';
import 'entry.dart';
import 'saved_words.dart';
import 'wiki_lookup.dart';
import '../widgets/fitting_segments.dart';
import '../widgets/app_chip.dart';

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
  final _history = <(String, String?)>[];
  late String _word = widget.word;

  /// The language of the book or quote, and the one the reader asked for instead.
  late final String _stated = baseLanguage(widget.language).isEmpty
      ? 'en'
      : baseLanguage(widget.language);
  String? _chosen;
  String get _lang => _chosen ?? wordLanguage(_word, _stated);

  /// The other languages with a dictionary on this phone, offered when a word is not found.
  List<String> _others = const [];
  Future<DictResult>? _result;
  Future<WikiResult>? _wikiResult;

  /// 0 the dictionary, 1 Wikipedia, 2 Fandom.
  int _tab = 0;
  final _taps = <TapGestureRecognizer>[];

  /// Whether the Wikipedia and Fandom tabs show: only when the server offers the lookup (ADR-0097).
  late final bool _wikiTabs = widget.wiki?.isOffered ?? false;

  /// Whether there is a server to ask Wikipedia through; without one a missing word does not send the reader there.
  late final bool _canAskWiki = _wikiTabs && widget.wiki!.api() != null;

  @override
  void initState() {
    super.initState();
    widget.saved.load();
    widget.saved.addListener(_changed);
    widget.service.addListener(_packsChanged);
    widget.service.downloads.addListener(_changed);
    _look();
  }

  @override
  void dispose() {
    widget.saved.removeListener(_changed);
    widget.service.removeListener(_packsChanged);
    widget.service.downloads.removeListener(_changed);
    for (final t in _taps) {
      t.dispose();
    }
    super.dispose();
  }

  void _changed() {
    if (!mounted) return;
    setState(() {});
    _findOthers();
  }

  /// A dictionary was downloaded or removed, here or from Settings over this sheet: the word is looked up again.
  void _packsChanged() {
    if (!mounted) return;
    setState(() {
      _result = widget.service.lookup(_word, _lang);
    });
    _findOthers();
  }

  /// English comes with the app; the rest are the packs that were downloaded.
  Future<void> _findOthers() async {
    final have = {'en', ...await widget.service.downloads.installed()};
    final others = have.toList()..sort();
    if (mounted && !listEquals(others, _others)) {
      setState(() => _others = others);
    }
  }

  void _look() {
    _findOthers();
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
      _history.add((_word, _chosen));
      _word = w;
      _look();
    });
  }

  void _lookIn(String language) {
    setState(() {
      _history.add((_word, _chosen));
      _chosen = language;
      _look();
    });
  }

  void _back() {
    setState(() {
      final (word, chosen) = _history.removeLast();
      _word = word;
      _chosen = chosen;
      _look();
    });
  }

  Future<void> _download(DictResult r) async {
    final offer = r.offer;
    if (offer == null) return;
    // forgetting what was read of the pack looks the word up again
    if (await widget.service.downloads.download(offer.code)) {
      widget.service.forget(offer.code);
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

  /// What is said when no entry is shown. A download is pointed at only when there is one to offer, never at an empty
  /// list; otherwise the language looked in is said, where the app has a name for it. Where Wiktionary could not be
  /// reached, that is said too: the word may well have an entry there.
  String _noneWords(BuildContext context, DictResult r) {
    final named = languageName(r.language);
    final known = named != r.language;
    if (r.unreachable) {
      if (r.noPack) {
        return context.tr(
          r.offer != null
              ? 'app.dictionary.unreachable_no_pack'
              : 'app.dictionary.unreachable',
        );
      }
      return known
          ? context.tr('app.dictionary.unreachable_in', {'language': named})
          : context.tr('app.dictionary.unreachable');
    }
    if (r.noPack && r.offer != null) {
      return context.tr('app.dictionary.none_here_no_pack');
    }
    return known
        ? context.tr('app.dictionary.none_in', {'language': named})
        : context.tr('app.dictionary.none_here');
  }

  /// What a word not found leaves to try: another language's dictionary, Wikipedia where the server offers it, and the
  /// dictionaries to download. [offered] is true when the sheet already offers this language's download.
  Widget _elsewhere(BuildContext context, {required bool offered}) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final code in _others)
        if (code != _lang)
          OutlinedButton.icon(
            key: ValueKey('look-in-$code'),
            icon: const Icon(Ti.language),
            label: Text(
              context.tr('app.dictionary.look_in', {
                'language': languageName(code),
              }),
            ),
            onPressed: () => _lookIn(code),
          ),
      if (_canAskWiki)
        OutlinedButton.icon(
          key: const ValueKey('look-on-wikipedia'),
          icon: const Icon(Ti.search),
          label: Text(context.tr('app.dictionary.look_on_wikipedia')),
          onPressed: () => _pick(1),
        ),
      if (!offered && widget.onManage != null)
        OutlinedButton.icon(
          key: const ValueKey('more-dictionaries'),
          icon: const Icon(Ti.download),
          label: Text(context.tr('app.dictionaries.title')),
          onPressed: widget.onManage,
        ),
    ],
  );

  Widget _entry(BuildContext context, DictEntry e) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    // the word stands at the top of the sheet, so a heading that only repeats it (in small letters too, for a word that
    // opened a sentence) is left out; another form of it ("run" for "ran", a name's capital) is said
    final repeats = e.headword == _word || e.headword == _word.toLowerCase();
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            children: [
              if (!repeats)
                Text(
                  e.headword,
                  style: text.titleLarge?.copyWith(fontWeight: FontWeight.w700),
                ),
              if (e.partOfSpeech.isNotEmpty)
                AppChip(
                  label: Text(partOfSpeechName(e.partOfSpeech)),
                  compact: true,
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

  /// The language, the star that keeps the word and the search of the book.
  Widget _actions(
    BuildContext context, {
    required Future<DictResult>? r,
    required SavedWord? kept,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        AppChip.action(
          controlKey: const ValueKey('dictionary-language'),
          label: Text(
            // a code the app has no name for stands in capitals, as a code
            languageName(_lang) == _lang
                ? _lang.toUpperCase()
                : languageName(_lang),
          ),
          avatar: const Icon(Ti.language, size: IconSizes.inline),
          onPressed: widget.onManage,
        ),
        IconButton(
          key: const ValueKey('save-word'),
          tooltip: context.tr(
            kept != null ? 'app.dictionary.unsave' : 'app.dictionary.save',
          ),
          icon: Icon(
            kept != null ? Ti.starFilled : Ti.star,
            color: kept != null ? scheme.primary : null,
          ),
          onPressed: () async {
            final found = await r;
            if (kept != null) {
              await widget.saved.remove(kept);
            } else {
              await widget.saved.save(
                _lang,
                _word,
                entry: found != null && found.found
                    ? found.entries.first
                    : null,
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
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    // a word kept before under the book's language, not its script's, is still the kept one
    final kept =
        widget.saved.find(_lang, _word) ??
        (_chosen == null ? widget.saved.find(_stated, _word) : null);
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
                // the word and its buttons share a line while both fit; a word too long for that has the whole width, and
                // the buttons go under it
                child: LayoutBuilder(
                  builder: (context, room) {
                    final heading = text.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    );
                    final line = TextPainter(
                      text: TextSpan(text: _word, style: heading),
                      textScaler: MediaQuery.textScalerOf(context),
                      textDirection: Directionality.of(context),
                      maxLines: 1,
                    )..layout(maxWidth: room.maxWidth);
                    final fits = !line.didExceedMaxLines;
                    line.dispose();
                    return SizedBox(
                      width: room.maxWidth,
                      child: Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        children: [
                          // the word looked up is the thing read here: as large as a heading where it fits a line, and a
                          // longer one steps down and wraps rather than losing its end
                          Text(_word, style: fits ? heading : text.titleMedium),
                          _actions(context, r: _result, kept: kept),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        if (_wikiTabs)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: FittingSegments<int>(
              tick: true,
              values: const [0, 1, 2],
              label: (v) => context.tr(switch (v) {
                0 => 'app.dictionary.tab_dictionary',
                1 => 'app.dictionary.tab_wikipedia',
                _ => 'app.dictionary.tab_fandom',
              }),
              selected: _tab,
              onChanged: _pick,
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
                              _noneWords(context, r),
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
                        if (!r.found)
                          Padding(
                            padding: const EdgeInsets.only(top: 12),
                            child: _elsewhere(
                              context,
                              offered: r.offer != null,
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
