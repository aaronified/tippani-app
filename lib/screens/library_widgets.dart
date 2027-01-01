import '../widgets/section_heading.dart';

import 'dart:math' as math;

import '../text/text_direction.dart';
import '../library/quote_text.dart' show placeWords;
import '../text/human_date.dart';
import 'match_text.dart';
import '../library/search_match.dart' show hiddenWorkMatch, hiddenQuoteMatch;
import '../library/quote_chips.dart';
import '../library/kind_fields.dart' show quoteKindToken;
import '../people/face_stack.dart';
import 'quote_chips_row.dart';
import 'rating_marks.dart';
import '../library/work_filters.dart' show WorkForm, formOfFormat;
import '../library/work_rating.dart' show FileFormat;
import '../people/people_directory.dart' show PersonFace;

import 'package:flutter/material.dart';

import '../harness/harness.dart' show BackupPicker;
import '../library/library_store.dart';
import '../library/models.dart';
import '../speech/quote_speech.dart';
import '../tags/tag_ops.dart' show foldTag;
import '../widgets/edge_fade_row.dart';
import '../library/cover_cache.dart' show WorkCover;
import '../theme/app_theme.dart';
import 'quote_form_screen.dart';
import 'quote_menu.dart';
import 'status_bar.dart';
import 'share_screen.dart' show openShare;
import '../share/share_subject.dart';
import '../library/work_order.dart' show readingOrder;
import 'shelf_card.dart' show shelfStatusLabel;
import 'work_form_screen.dart' show workKindLabel;
import '../l10n/l10n.dart';
import '../theme/tabler.dart';
import '../theme/material_surface.dart';
import '../theme/icon_sizes.dart';
import '../text/soft_breaks.dart';
import '../widgets/large_text.dart';
import 'shelf_row.dart';

/// One quote in a list, as a card: the work it is from in a header (cover, title, who made it and where in it), the
/// words in the serif beside a bar in the quote's colour, the people on it as chips, and a footer with its tags and
/// the things to do with it (copy, read aloud, share, more). Pressing the card opens the quote.
class QuoteTile extends StatelessWidget {
  const QuoteTile({
    super.key,
    required this.quote,
    required this.work,
    required this.onTap,
    required this.onFavourite,
    required this.menu,
    this.onChip,
    this.chipWork,
    this.omitAuthor = false,
    this.onLongPress,
    this.selected = false,
    this.highlight = '',
    this.leadTag,
  });

  /// The tag this list is of: shown first among the card's tags, so it is seen without scrolling the row.
  final String? leadTag;

  /// What the reader searched for; marked in the words, the work's title and the line under it, with a line of
  /// its own for a match in a place the card does not show (the note, the translation, who said it, a tag).
  final String highlight;

  final Quote quote;
  final Work? work;
  final VoidCallback onTap;
  final VoidCallback onFavourite;

  /// What pressing a person chip does. Null draws no chips, and the speaker stays in the header.
  final ValueChanged<ChipFilter>? onChip;

  /// The work to draw the pills from when [work] is left out of the header (on the work's own page, which already
  /// names it); the author's pill is dropped there ([omitAuthor]) since the page names them.
  final Work? chipWork;
  final bool omitAuthor;

  /// The card's menu, and what its Copy, Read aloud and Share buttons do: built once for every screen that draws
  /// a card, so they all offer the same.
  final QuoteMenu menu;

  /// Starts selecting this quote. When null a long press adds it to an anthology (where that can be done).
  final VoidCallback? onLongPress;

  /// Whether the quote is one of those selected.
  final bool selected;

  Work? get _source => chipWork ?? work;

  /// The card's tags, [leadTag] first.
  List<String> get _tags {
    final lead = leadTag;
    if (lead == null) return quote.tags;
    bool led(String t) => foldTag(t) == foldTag(lead);
    return [...quote.tags.where(led), ...quote.tags.where((t) => !led(t))];
  }

  static Widget _maybeTap(VoidCallback? onTap, Widget child) =>
      onTap == null ? child : InkWell(onTap: onTap, child: child);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final text = theme.textTheme;
    final scheme = theme.colorScheme;
    // a quote that is from no work is headed by who said it: their face and name, and no chip repeating them
    final speakerHead =
        work == null && chipWork == null && quote.speaker.trim().isNotEmpty;
    final speakerChip = speakerHead
        ? chipsFor(quote, null).firstOrNull ??
              QuoteChip(ChipKind.speaker, quote.speaker.trim())
        : null;
    final chips =
        !speakerHead &&
        onChip != null &&
        chipsFor(quote, _source, omitAuthor: omitAuthor).isNotEmpty;
    // the header names the work; on a work's own page the page does, so there is none
    final header = work != null || chipWork == null;
    // a quote of its own says what kind of thing it is: its heading when no one is named, beside them when someone is
    final kind = work == null && chipWork == null ? quote.kindFields.kind : '';
    final kindName = kind.isEmpty ? '' : context.tr(quoteKindToken(kind));
    final where = [
      if (speakerHead && kindName.isNotEmpty) kindName,
      if (quote.speaker.isNotEmpty && !chips && !speakerHead) quote.speaker,
      if (work != null && work!.creator.isNotEmpty) work!.creator,
      if (quote.chapter.isNotEmpty) quote.chapter,
      if (quote.location.isNotEmpty)
        placeWords(quote.location, book: _source?.kind == WorkKind.book),
      if (work == null && chipWork == null)
        context.tr('app.quote_card.noted_on', {
          'date': humanDay(quote.notedAt.toLocal()),
        }),
    ].join(' · ');

    final heart = IconButton(
      tooltip: quote.favorite
          ? context.tr('common.action.favourite.off.label')
          : context.tr('common.field.favourite.label'),
      visualDensity: VisualDensity.compact,
      icon: Icon(
        quote.favorite ? Ti.heartFilled : Ti.heart,
        size: IconSizes.dense,
        color: quote.favorite ? scheme.primary : scheme.onSurfaceVariant,
      ),
      onPressed: onFavourite,
    );
    // The bar in the quote's colour runs the height of the words. It stands behind them, pinned to their top and
    // bottom, rather than being measured first: a card measured twice was every card in a long list laid out twice.
    // It stands on the side the words start at.
    final rtl =
        textDirectionOf(quote.text, language: quote.language) ==
        TextDirection.rtl;
    final words = Stack(
      children: [
        Positioned(
          left: rtl ? null : 0,
          right: rtl ? 0 : null,
          top: 0,
          bottom: 0,
          width: 5,
          child: DecoratedBox(
            key: const ValueKey('quote-bar'),
            decoration: BoxDecoration(
              color: quoteColour(quote.color),
              borderRadius: BorderRadius.circular(3),
            ),
          ),
        ),
        // as wide as the card gives, as the row it replaces was
        Container(
          width: double.infinity,
          padding: EdgeInsets.only(left: rtl ? 0 : 17, right: rtl ? 17 : 0),
          child: matchText(
            context,
            quote.text,
            highlight,
            maxLines: 5,
            overflow: TextOverflow.ellipsis,
            language: quote.language,
            style: quoteStyle(context, size: 17, language: quote.language),
          ),
        ),
      ],
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
      child: SurfaceCard(
        // On a plain look (no material in the card slot) the card is a step lighter than the page and has an edge,
        // so it reads as a card; where the account has a material, that is the card's face.
        color: selected
            ? scheme.secondaryContainer
            : materialLookOf(context).drawn('card')
            ? null
            : scheme.surfaceContainerHigh,
        shape: selected
            ? RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: scheme.primary, width: 2),
              )
            : RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: scheme.outlineVariant),
              ),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          onLongPress:
              onLongPress ??
              (menu.canAddToAnthology
                  ? () => menu.run(context, QuoteAction.anthology)
                  : null),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 6, 2),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (header)
                  Row(
                    children: [
                      Expanded(
                        child: _maybeTap(
                          speakerChip != null && onChip != null
                              ? () => pressChip(context, speakerChip, onChip!)
                              : null,
                          Row(
                            children: [
                              if (work != null)
                                WorkCover(
                                  work: work!,
                                  width: 36,
                                  height: 52,
                                  fallback: MonogramCover(
                                    work: work!,
                                    width: 36,
                                    height: 52,
                                  ),
                                )
                              else if (speakerChip != null)
                                // as wide as a cover and the note's box, so names start in one line down the list
                                PersonFace(
                                  chip: speakerChip,
                                  radius: 18,
                                  fallback: CircleAvatar(
                                    radius: 18,
                                    backgroundColor: scheme.secondaryContainer,
                                    child: Text(
                                      speakerChip.name.characters.first
                                          .toUpperCase(),
                                      style: text.titleSmall?.copyWith(
                                        color: scheme.onSecondaryContainer,
                                      ),
                                    ),
                                  ),
                                )
                              else
                                Container(
                                  width: 36,
                                  height: 36,
                                  decoration: BoxDecoration(
                                    color: scheme.secondaryContainer,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Icon(
                                    Ti.notes,
                                    size: IconSizes.dense,
                                    color: scheme.onSecondaryContainer,
                                  ),
                                ),
                              const SizedBox(width: 12),
                              Expanded(
                                // its own context: the text size builds these words again, not the card's surface
                                child: Builder(
                                  builder: (context) => Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      matchText(
                                        context,
                                        work?.title ??
                                            (speakerHead
                                                ? quote.speaker.trim()
                                                : kindName.isNotEmpty
                                                ? kindName
                                                : context.tr(
                                                    'app.quote_card.note',
                                                  )),
                                        highlight,
                                        // the work is what the quote is from and is read here: a second line
                                        // before it is cut, as the line under it has
                                        maxLines: nameLines(context, 2),
                                        overflow: nameOverflow(context),
                                        style: text.titleSmall,
                                      ),
                                      if (where.isNotEmpty)
                                        matchText(
                                          context,
                                          where,
                                          highlight,
                                          maxLines: nameLines(context, 2),
                                          overflow: nameOverflow(context),
                                          style: text.bodySmall?.copyWith(
                                            color: scheme.onSurfaceVariant,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      heart,
                    ],
                  ),
                if (header)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(0, 10, 8, 0),
                    child: words,
                  )
                else
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: words,
                        ),
                      ),
                      heart,
                    ],
                  ),
                if (hiddenQuoteMatch(quote, work, highlight) case final line?)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(17, 8, 8, 0),
                    child: MatchLineText(line: line, query: highlight),
                  ),
                if (chips)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(0, 10, 8, 0),
                    child: QuoteChipsRow(
                      quote: quote,
                      work: _source,
                      dense: true,
                      omitAuthor: omitAuthor,
                      onTap: onChip!,
                    ),
                  ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Expanded(
                      // a card with no tags says nothing of them
                      child: quote.tags.isEmpty
                          ? const SizedBox.shrink()
                          : EdgeFadeRow(
                              gap: 6,
                              children: [
                                for (final t in _tags)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: scheme.primaryContainer,
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: BreakableText(
                                      '#$t',
                                      style: text.labelMedium?.copyWith(
                                        color: scheme.onPrimaryContainer,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                    ),
                    const SizedBox(width: 4),
                    _CardActions(
                      menu: menu,
                      onOpen: onTap,
                      onSelect: onLongPress,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The card's footer buttons: Copy, Speak (Stop while it reads), Share, and a menu with every other action.
class _CardActions extends StatelessWidget {
  const _CardActions({required this.menu, required this.onOpen, this.onSelect});

  final QuoteMenu menu;
  final VoidCallback onOpen;
  final VoidCallback? onSelect;

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    Widget button(String tip, IconData icon, QuoteAction action) => IconButton(
      tooltip: tip,
      visualDensity: VisualDensity.compact,
      icon: Icon(icon, size: IconSizes.dense, color: muted),
      onPressed: () => menu.run(context, action),
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        button(
          context.tr('common.action.copy.label'),
          Ti.copy,
          QuoteAction.copy,
        ),
        ListenableBuilder(
          listenable: QuoteSpeech.instance,
          builder: (context, _) {
            final on = QuoteSpeech.instance.speaking == menu.quote.id;
            return button(
              on
                  ? context.tr('settings.jobs.current.stop.label')
                  : context.tr('speech.play.aria'),
              on ? Ti.playerStopFilled : Ti.volume,
              QuoteAction.speak,
            );
          },
        ),
        button(
          context.tr('common.action.share.label'),
          Ti.share2,
          QuoteAction.share,
        ),
        // the heart is the card's own button too, so the menu leaves Favourite out
        QuoteMenuButton(
          menu: menu,
          onCard: quoteCardButtons,
          onOpen: onOpen,
          onSelect: onSelect,
        ),
      ],
    );
  }
}

/// Which forms of a work the reader has: an audiobook or a video on a source, a book file, and how many quotes.
/// What the row's chips say; null on a row that does not show them.
class WorkForms {
  const WorkForms({
    this.quotes = 0,
    this.audio = false,
    this.file = false,
    this.video = false,
  });

  final int quotes;
  final bool audio, file, video;
}

/// The chips under a work's title: for a book, Audiobook and the types of its files (EPUB, PDF and so on, as the server
/// names them) where it has them, and Quotes with the number; for a film or show, whether the video is on Jellyfin or
/// the entry is only quotes. A book the server says has no file at all gets a dashed Notes only chip. Where the server
/// names no file types (an older one) the chip says Book file, as it did. Then the work's ratings
/// ([RatingMarks]). Words, not colours alone.
class WorkFormsRow extends StatelessWidget {
  const WorkFormsRow({super.key, required this.work, required this.forms});

  final Work work;
  final WorkForms forms;

  @override
  Widget build(BuildContext context) {
    final formats = work.details.formats;
    final named = <WorkForm>[];
    for (final f in formats ?? const <FileFormat>[]) {
      if (f.isAudio) continue;
      final v = formOfFormat(f.name);
      if (v != WorkForm.file && !named.contains(v)) named.add(v);
    }
    final audio = forms.audio || (formats?.any((f) => f.isAudio) ?? false);
    final anyFile = forms.file || (formats?.any((f) => !f.isAudio) ?? false);
    final chips = <_FormChip>[
      if (audio)
        _FormChip(Ti.headphones, context.tr('app.library.form_audiobook')),
      for (final v in named) _FormChip(null, v.name.toUpperCase()),
      if (named.isEmpty && anyFile)
        _FormChip(Ti.book2, context.tr('app.library.form_file')),
      ..._quoteChips(context, work.kind, forms),
      // the server says the book has no file, and nothing on the phone holds one
      if (work.kind == WorkKind.book &&
          formats != null &&
          formats.isEmpty &&
          !audio &&
          !forms.file &&
          !forms.video)
        _FormChip(
          null,
          context.tr('app.filters.form_notes_only'),
          dashed: true,
        ),
    ];
    return _chipWrap(context, chips, RatingMarks(details: work.details));
  }
}

/// The Video chip where the video is on a source, then the quotes chip: "12 quotes" or "No quotes yet" for a book,
/// "Quotes only" for a film or show with no video. One rule for a work's row and a pile's (ADR-0120).
List<_FormChip> _quoteChips(
  BuildContext context,
  WorkKind kind,
  WorkForms forms,
) => [
  if (forms.video) _FormChip(Ti.movie, context.tr('app.library.form_video')),
  if (kind != WorkKind.book && !forms.video)
    _FormChip(
      Ti.quote,
      forms.quotes > 0
          ? context.tr('app.library.form_quotes_only_n', {'n': forms.quotes})
          : context.tr('app.library.form_quotes_only'),
    )
  else
    _FormChip(
      Ti.quote,
      forms.quotes > 0
          ? countWords('quote', forms.quotes)
          : context.tr('app.library.form_no_quotes'),
    ),
];

/// The chips of a pile's row: whether any of its works has its video on a source, and the quotes of all of them,
/// drawn as a work's row draws them ([WorkFormsRow]).
class StackFormsRow extends StatelessWidget {
  const StackFormsRow({super.key, required this.kind, required this.forms});

  final WorkKind kind;
  final WorkForms forms;

  @override
  Widget build(BuildContext context) =>
      _chipWrap(context, _quoteChips(context, kind, forms), null);
}

/// [chips] as a row of rounded chips that wraps, then [trailing] (a work's ratings) where there is one.
Widget _chipWrap(
  BuildContext context,
  List<_FormChip> chips,
  Widget? trailing,
) {
  final scheme = Theme.of(context).colorScheme;
  final style = Theme.of(context).textTheme.labelMedium
      ?.copyWith(color: scheme.onSecondaryContainer);
  return Wrap(
    spacing: 6,
    runSpacing: 4,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      for (final c in chips)
        CustomPaint(
          foregroundPainter: c.dashed
              ? _DashedOutline(color: scheme.onSurfaceVariant)
              : null,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: c.dashed ? null : scheme.secondaryContainer,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (c.icon != null) ...[
                    Icon(
                      c.icon,
                      size: IconSizes.inline,
                      color: scheme.onSecondaryContainer,
                    ),
                    const SizedBox(width: 4),
                  ],
                  // a chip wider than the card at large text wraps its words inside the chip instead of running
                  // past the card's edge
                  Flexible(
                    child: Text(
                      c.label,
                      style: c.dashed
                          ? style?.copyWith(color: scheme.onSurfaceVariant)
                          : style,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ?trailing,
    ],
  );
}

/// One chip of [WorkFormsRow]: an icon (none for a file type, which is a name) and its words.
class _FormChip {
  const _FormChip(this.icon, this.label, {this.dashed = false});

  final IconData? icon;
  final String label;
  final bool dashed;
}

/// A dashed rounded outline, for the chip that says a book has no file.
class _DashedOutline extends CustomPainter {
  const _DashedOutline({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(8)),
      );
    for (final m in path.computeMetrics()) {
      var at = 0.0;
      while (at < m.length) {
        canvas.drawPath(m.extractPath(at, at + 4), paint);
        at += 7;
      }
    }
  }

  @override
  bool shouldRepaint(_DashedOutline old) => old.color != color;
}

/// A work in a list: its cover (or a monogram on a colour taken from its title, where it has none), the title,
/// who made it and what kind it is.
class WorkTile extends StatelessWidget {
  const WorkTile({
    super.key,
    required this.work,
    required this.onTap,
    this.onLongPress,
    this.selected = false,
    this.forms,
    this.highlight = '',
  });

  /// What the reader searched for; marked in the title and the maker, with a line for a match the tile hides.
  final String highlight;

  final Work work;
  final VoidCallback onTap;

  /// What forms of it the reader has, as chips under the title; null leaves them out.
  final WorkForms? forms;

  /// Starts selecting this work.
  final VoidCallback? onLongPress;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final makers = creditNames(work.creator);
    final meta = [
      if (work.creator.isNotEmpty) work.creator,
      if (work.year != null) yearText(work.year!, circa: work.yearCirca),
    ].join(' \u00b7 ');
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
      child: SurfaceCard(
        color: selected ? scheme.secondaryContainer : null,
        shape: selected
            ? RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: scheme.primary, width: 2),
              )
            : null,
        child: InkWell(
          onTap: onTap,
          onLongPress: onLongPress,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: ShelfRow(
              cover: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  WorkCover(
                    work: work,
                    width: 56,
                    height: 80,
                    fallback: MonogramCover(work: work, width: 56, height: 80),
                  ),
                  // where the reader is with it, under the cover and never over it (ADR-0074)
                  WorkStatusBar(work: work, width: 56),
                ],
              ),
              words: (context) => [
                // the title is what the reader is here to read: whole at any text size (ADR-0151)
                matchText(
                  context,
                  work.title,
                  highlight,
                  style: theme.textTheme.titleMedium,
                ),
                // with no one and no year there is no line, rather than an empty one under the title
                if (meta.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  // the faces lead the creator's line: they are that creator's
                  Row(
                    children: [
                      FaceStack(
                        names: makers,
                        ringColor:
                            theme.cardTheme.color ?? scheme.surfaceContainerLow,
                        gap: 6,
                      ),
                      Expanded(
                        child: matchText(
                          context,
                          meta,
                          highlight,
                          maxLines: nameLines(context, 1),
                          overflow: nameOverflow(context),
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
                if (hiddenWorkMatch(work, highlight) case final line?)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: MatchLineText(line: line, query: highlight),
                  ),
                const SizedBox(height: 8),
                if (forms != null) ...[
                  WorkFormsRow(work: work, forms: forms!),
                  const SizedBox(height: 6),
                ],
                Text(
                  inCapitals(workKindLabel(work.kind)),
                  style: capitalsStyle(
                    theme.textTheme.labelSmall?.copyWith(
                      color: scheme.primary,
                      letterSpacing: 1.2,
                    ),
                    workKindLabel(work.kind),
                  ),
                ),
                if (work.details.status.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    work.details.progress > 0 &&
                            work.details.status != 'completed'
                        ? '${shelfStatusLabel(context, work.details.status)} · ${work.details.progress}%'
                        : shelfStatusLabel(context, work.details.status),
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: work.details.status == 'completed'
                          ? scheme.tertiary
                          : scheme.secondary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (work.details.progress > 0 &&
                      work.details.status != 'completed' &&
                      work.details.status != 'abandoned')
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(2),
                        child: LinearProgressIndicator(
                          value: work.details.progress / 100,
                          minHeight: 3,
                        ),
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

/// A cover for a work that has no picture: its first letter in the serif, on one of the theme's container
/// colours chosen from the title, so the same book is always the same colour. It is the one placeholder a work wears
/// wherever its cover would be (a shelf, its own page, the full-screen picture, a person's list of works).
class MonogramCover extends StatelessWidget {
  MonogramCover({
    super.key,
    required Work work,
    this.width = 56,
    this.height = 80,
  }) : title = work.title;

  /// The placeholder for a work known only by its [title] (a credit on a person's page).
  const MonogramCover.titled({
    super.key,
    required this.title,
    this.width = 56,
    this.height = 80,
  });

  final String title;
  final double width, height;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final pairs = [
      (scheme.primaryContainer, scheme.onPrimaryContainer),
      (scheme.secondaryContainer, scheme.onSecondaryContainer),
      (scheme.tertiaryContainer, scheme.onTertiaryContainer),
    ];
    var h = 0;
    for (final c in title.codeUnits) {
      h = (h * 31 + c) & 0x7fffffff;
    }
    final (bg, fg) = pairs[h % pairs.length];
    final letter = title.trim().isEmpty
        ? '?'
        : String.fromCharCode(title.trim().runes.first).toUpperCase();
    final look = materialLookOf(context);
    if (look.drawn('cover')) {
      // the cover slot: what the book is bound in
      return SizedBox(
        width: width,
        height: height,
        child: MaterialSurface(
          slot: 'cover',
          color: bg,
          look: look,
          borderRadius: BorderRadius.circular(10),
          child: Center(
            child: Text(
              letter,
              style: TextStyle(
                fontFamily: quoteFont,
                fontSize: width * 0.52,
                fontWeight: FontWeight.w700,
                color: fg,
              ),
            ),
          ),
        ),
      );
    }
    return Container(
      width: width,
      height: height,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [bg, Color.lerp(bg, scheme.surface, 0.35)!],
        ),
      ),
      child: Text(
        letter,
        style: TextStyle(
          fontFamily: quoteFont,
          fontSize: width * 0.52,
          fontWeight: FontWeight.w700,
          color: fg,
        ),
      ),
    );
  }
}

/// A work's cover beside its name in a list on Import and checks, where works of one name have to be told apart.
/// The one Duplicates and Series rows both draw, with [workYearKind] under the name.
class WorkRowCover extends StatelessWidget {
  const WorkRowCover({super.key, required this.work});

  final Work work;

  @override
  Widget build(BuildContext context) => WorkCover(
    work: work,
    width: 40,
    height: 56,
    fallback: MonogramCover(work: work, width: 40, height: 56),
  );
}

/// "1897 · Book": the year, where there is one, and the kind.
String workYearKind(BuildContext context, Work work) => [
  if (work.year != null) yearText(work.year!, circa: work.yearCirca),
  workKindLabel(work.kind),
].join(' \u00b7 ');

/// The answers at the foot of a card on Import and checks: a gap under the words, then one row at the card's end with
/// the way out first and the action last, wrapping where large text leaves no room.
class CheckCardActions extends StatelessWidget {
  const CheckCardActions({super.key, required this.children, this.gap = 12});

  final List<Widget> children;

  /// The room above the row.
  final double gap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(top: gap),
    child: SizedBox(
      width: double.infinity,
      child: Wrap(
        alignment: WrapAlignment.end,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        runSpacing: 4,
        children: children,
      ),
    ),
  );
}

/// What a list says when it is empty: a quiet icon, a line, and what to do about it. The one empty state of the app:
/// centred in the room the page has, and scrolling rather than spilling where that room is short (a small phone, large
/// text).
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    this.title,
    this.hint,
    this.foot = 0,
    this.actions = const [],
    this.problem = false,
    this.below,
  });

  /// Whether this is something that went wrong rather than something empty: the icon wears the error colours.
  final bool problem;

  /// What stands under the buttons, when asked for (the server's own words about a failure).
  final Widget? below;

  /// Buttons under the words: what the reader can do from here.
  final List<Widget> actions;

  final IconData icon;

  /// A few words in large type. A state told in a sentence or two has only a [hint].
  final String? title;
  final String? hint;

  /// The room at the foot of the page that something floats over (the tabs, an add button: [PageFoot]), so the state
  /// is centred in what can be seen and never sits under the button.
  final double foot;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final disc = math.max(
      88.0,
      MediaQuery.textScalerOf(context).scale(IconSizes.empty) + 40,
    );
    final body = Padding(
      padding: const EdgeInsets.all(40),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            // the circle grows with the glyph, which grows with the text: at twice the size it spilled out
            width: disc,
            height: disc,
            decoration: BoxDecoration(
              color: problem
                  ? scheme.errorContainer
                  : scheme.secondaryContainer,
              shape: BoxShape.circle,
            ),
            child: Icon(
              icon,
              size: IconSizes.empty,
              color: problem
                  ? scheme.onErrorContainer
                  : scheme.onSecondaryContainer,
            ),
          ),
          const SizedBox(height: 24),
          if (title != null)
            Text(
              title!,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleLarge,
            ),
          if (hint != null) ...[
            if (title != null) const SizedBox(height: 8),
            Text(
              hint!,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
          if (actions.isNotEmpty) ...[
            const SizedBox(height: 16),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: actions,
            ),
          ],
          if (below != null) ...[const SizedBox(height: 16), below!],
        ],
      ),
    );
    return LayoutBuilder(
      builder: (context, box) {
        // inside a list there is no height to centre in: the state is one more row
        if (!box.hasBoundedHeight) {
          return Padding(
            padding: EdgeInsets.only(bottom: foot),
            child: Center(child: body),
          );
        }
        // and at the top the bar the page runs under (ADR-0119), so the state is centred in what can be seen
        final head = PageHead.bar(context);
        return SingleChildScrollView(
          padding: EdgeInsets.only(top: head, bottom: foot),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: math.max(0, box.maxHeight - foot - head),
            ),
            child: Center(child: body),
          ),
        );
      },
    );
  }
}

/// Opens the share screen for the whole library, or for [work] alone (its quotes in reading order). It says so when
/// there is nothing to send, so an empty file is never handed over.
Future<void> shareLibrary(
  BuildContext context, {
  required LibraryStore store,
  required BackupPicker picker,
  Work? work,
}) async {
  final works = work == null ? await store.works() : [work];
  final quotes = await store.quotes(workId: work?.id);
  if (!context.mounted) return;
  if (quotes.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(context.tr('app.library.there_are_no_quotes_to_export')),
      ),
    );
    return;
  }
  await openShare(
    context,
    QuotesShare(
      work == null ? quotes : readingOrder(quotes),
      works,
      work: work,
    ),
    picker: picker,
  );
}
