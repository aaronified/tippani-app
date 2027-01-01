import 'package:flutter/material.dart';

import '../library/quote_text.dart' show placeWords;
import '../text/language_names.dart';
import '../text/text_direction.dart';
import '../theme/app_theme.dart';
import '../share/share_subject.dart';
import 'share_screen.dart' show openShare;
import '../library/models.dart';
import '../library/work_order.dart';
import '../speech/speaker.dart';
import '../l10n/l10n.dart';
import '../theme/tabler.dart';
import '../theme/material_surface.dart';
import '../theme/icon_sizes.dart';
import '../widgets/chip_wrap.dart';
import '../widgets/message_bar.dart';
import '../widgets/app_chip.dart';
import 'library_widgets.dart';

/// A work's quotes as one document to read straight through, by chapter, in reading order. The reader sets
/// the text size and whether translations and their own notes show, and can send the whole thing as text.
class WorkReadScreen extends StatefulWidget {
  const WorkReadScreen({
    super.key,
    required this.work,
    required this.quotes,
    this.speaker,
  });

  final Work work;

  /// In reading order.
  final List<Quote> quotes;
  final Speaker? speaker;

  @override
  State<WorkReadScreen> createState() => _WorkReadScreenState();
}

class _WorkReadScreenState extends State<WorkReadScreen> {
  double _size = 18;
  bool _translations = true;
  bool _notes = false;
  bool _reading = false;
  late final Speaker _speaker = widget.speaker ?? PlatformSpeaker();

  @override
  void dispose() {
    _reading = false;
    _speaker.stop();
    super.dispose();
  }

  /// Reads every quote in turn, in reading order, until the end or until stopped.
  Future<void> _toggleReading() async {
    if (_reading) {
      setState(() => _reading = false);
      await _speaker.stop();
      return;
    }
    setState(() => _reading = true);
    final couldNotRead = context.tr('app.work_read.the_work_could_not_be_read');
    String? problem;
    try {
      for (final q in widget.quotes) {
        if (!_reading) break;
        final language = q.language.isNotEmpty
            ? q.language
            : widget.work.language;
        if (!await _speaker.speak(q.text, language)) {
          problem = tx('app.quote.no_voice_for', {
            'language': languageName(language),
          });
          break;
        }
      }
    } on Object {
      problem = couldNotRead;
    }
    if (!mounted) return;
    setState(() => _reading = false);
    if (problem != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(problem)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final groups = groupByChapter(widget.quotes);
    return Scaffold(
      // the page runs under its top (ADR-0119), which is one floating surface (ADR-0121): the bar, and in it the text
      // size and what shows
      extendBodyBehindAppBar: true,
      body: AboveTheMessage(
        child: UnderTopBar(
          bar: TopBarUnit(
            children: [
              ShellBarRow(
                title: Text(widget.work.title),
                actions: [
                  IconButton(
                    tooltip: _reading
                        ? context.tr('speech.stop.aria')
                        : context.tr('speech.play.aria'),
                    icon: Icon(_reading ? Ti.playerStop : Ti.volume),
                    onPressed: widget.quotes.isEmpty ? null : _toggleReading,
                  ),
                  IconButton(
                    tooltip: context.tr('app.work_read.share_all'),
                    icon: const Icon(Ti.share2),
                    onPressed: () => openShare(
                      context,
                      QuotesShare(
                        widget.quotes,
                        [widget.work],
                        work: widget.work,
                        // the switches this page already has
                        on: {
                          'quote',
                          if (_translations) 'translation',
                          'chapter',
                          'location',
                          if (_notes) 'note',
                        },
                      ),
                    ),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                child: Column(
                  children: [
                    Row(
                      children: [
                        const Icon(Ti.textDecrease, size: IconSizes.dense),
                        Expanded(
                          child: Slider(
                            value: _size,
                            min: 14,
                            max: 32,
                            divisions: 9,
                            label: context.tr('app.work_read.round', {
                              'round': _size.round(),
                            }),
                            semanticFormatterCallback: (v) => context.tr(
                              'app.work_read.text_size_round',
                              {'round': v.round()},
                            ),
                            onChanged: (v) => setState(() => _size = v),
                          ),
                        ),
                        const Icon(Ti.textIncrease, size: IconSizes.dense),
                      ],
                    ),
                    ChipWrap(
                      children: [
                        AppChip.filter(
                          label: Text(context.tr('app.work_read.translations')),
                          selected: _translations,
                          onSelected: (v) => setState(() => _translations = v),
                        ),
                        AppChip.filter(
                          label: Text(context.tr('app.work_read.my_notes')),
                          selected: _notes,
                          onSelected: (v) => setState(() => _notes = v),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          child: widget.quotes.isEmpty
              ? Builder(
                  // the middle of what is left under the bar: lying down, the middle of the screen is behind it
                  builder: (context) => Padding(
                    padding: PageHead.under(context),
                    child: EmptyState(
                      icon: Ti.quote,
                      title: context.tr(
                        'app.work_read.no_quotes_from_this_work_yet',
                      ),
                    ),
                  ),
                )
              : Builder(
                  builder: (context) => ListView(
                    padding: PageHead.under(
                      context,
                      const EdgeInsets.fromLTRB(20, 16, 20, 40),
                    ),
                    children: [
                      for (final g in groups) ...[
                        if (g.name.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 16, bottom: 8),
                            child: LibraryText(
                              g.name,
                              style: theme.textTheme.titleLarge,
                            ),
                          ),
                        for (final q in g.quotes)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 20),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                LibraryText(
                                  q.text.trim(),
                                  language: q.language,
                                  quoted: true,
                                  selectable: true,
                                  style: quoteStyle(
                                    context,
                                    size: _size,
                                    height: 1.55,
                                    language: q.language,
                                  ),
                                ),
                                if (q.location.trim().isNotEmpty)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 4),
                                    child: Text(
                                      placeWords(
                                        q.location,
                                        book: widget.work.kind == WorkKind.book,
                                      ),
                                      style: theme.textTheme.labelMedium
                                          ?.copyWith(
                                            color: scheme.onSurfaceVariant,
                                          ),
                                    ),
                                  ),
                                if (_translations &&
                                    q.translation.trim().isNotEmpty)
                                  LibraryText(
                                    q.translation.trim(),
                                    selectable: true,
                                    style: quoteStyle(
                                      context,
                                      size: _size * 0.9,
                                      height: 1.5,
                                      style: FontStyle.italic,
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                if (_notes && q.note.trim().isNotEmpty)
                                  LibraryText(
                                    q.note.trim(),
                                    selectable: true,
                                    style: TextStyle(
                                      fontSize: _size * 0.85,
                                      color: scheme.primary,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                      ],
                    ],
                  ),
                ),
        ),
      ),
    );
  }
}
