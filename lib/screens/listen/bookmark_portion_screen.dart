import 'dart:async';

import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../../listen/listen_kit.dart';
import '../../listen/player/bookmark_clip.dart';
import '../../listen/player/bookmark_pipeline.dart';
import '../../listen/player/player_state.dart';
import '../../listen/portion/portion.dart';
import '../../theme/material_surface.dart';
import '../../theme/tabler.dart';
import 'listen_format.dart';

/// A short stretch of time as people read it: `42 s` under a minute, a clock reading from there.
String gapLabel(double seconds) {
  final s = seconds.isFinite && seconds > 0 ? seconds.round() : 0;
  return s < 60 ? '$s s' : clock(seconds);
}

/// The clip screen of one bookmark: where the clip lies in the book, the two handles that choose the portion, the
/// sentences when the engine gave times, and the card that says which chapter and time the quote will be filed under
/// (ADR-0049, ADR-0055). Nothing here locks the screen: Send closes it at once and the work goes on behind (ADR-0041).
class BookmarkPortionScreen extends StatefulWidget {
  const BookmarkPortionScreen({
    super.key,
    required this.kit,
    required this.uuid,
    this.chapters,
  });

  final ListenKit kit;
  final String uuid;

  /// The book's chapters when the caller already has them (a test); otherwise read from the player or the server.
  final List<BookChapter>? chapters;

  @override
  State<BookmarkPortionScreen> createState() => _BookmarkPortionScreenState();
}

class _BookmarkPortionScreenState extends State<BookmarkPortionScreen> {
  List<BookChapter> _chapters = const [];
  Portion? _portion;
  int? _anchor;

  BookmarkClip? get _row {
    for (final b in widget.kit.player.bookmarks) {
      if (b.uuid == widget.uuid) return b;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    unawaited(_loadChapters());
  }

  Future<void> _loadChapters() async {
    final given = widget.chapters;
    if (given != null) {
      setState(() => _chapters = given);
      return;
    }
    final b = _row;
    if (b == null) return;
    final live = widget.kit.player.state;
    if (live != null && live.itemId == b.itemId && live.hasChapters) {
      setState(() => _chapters = _fromPlayer(live.chapters));
      return;
    }
    final client = widget.kit.abs.client();
    if (client == null) return;
    try {
      final book = await client.book(b.itemId);
      if (!mounted) return;
      setState(
        () => _chapters = bookChapters([
          for (final c in book.chapters)
            (title: c.title, start: c.start, end: c.end),
        ]),
      );
    } on Object {
      // No chapters is a book with no chapters: the time alone is shown and the filing keeps the press's chapter.
    }
  }

  static List<BookChapter> _fromPlayer(List<PlayerChapter> raw) => bookChapters(
    [for (final c in raw) (title: c.title, start: c.start, end: c.end)],
  );

  Portion _current(BookmarkClip b, ClipSpan span) {
    final p =
        _portion ??
        (b.portionStart != null && b.portionEnd != null
            ? Portion(b.portionStart!, b.portionEnd!)
            : span.whole);
    return clampPortion(p, span);
  }

  void _set(BookmarkClip b, ClipSpan span, Portion p) {
    final next = clampPortion(p, span);
    setState(() => _portion = next);
    unawaited(widget.kit.player.setPortion(b.uuid, next.start, next.end));
  }

  void _tapSentence(
    BookmarkClip b,
    ClipSpan span,
    List<PortionSentence> all,
    int i,
  ) {
    final a = _anchor;
    if (a == null) {
      _anchor = i;
      _set(b, span, portionFromSentences(all, i, i));
    } else {
      _anchor = null;
      _set(b, span, portionFromSentences(all, a, i));
    }
  }

  void _send(BookmarkClip b, Portion p) {
    final pipeline = widget.kit.bookmarks;
    if (pipeline == null) return;
    final messenger = ScaffoldMessenger.of(context);
    final tr = context.tr;
    final chapters = _chapters;
    Navigator.of(context).pop();
    unawaited(() async {
      try {
        final r = await pipeline.sendPortion(b, p, chapters: chapters);
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              r.bookmark == BookmarkMove.moved
                  ? tr('app.listen.portion_moved', {'time': clock(p.start)})
                  : r.bookmark == BookmarkMove.failed ||
                        r.bookmark == BookmarkMove.noClient
                  ? tr('app.listen.portion_not_moved')
                  : tr('app.listen.portion_sent'),
            ),
          ),
        );
      } on Object {
        messenger.showSnackBar(
          SnackBar(content: Text(tr('app.listen.portion_failed'))),
        );
      }
    }());
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.kit.player,
      builder: (context, _) {
        final b = _row;
        final span = b == null ? null : ClipSpan.of(b);
        if (b == null || span == null) {
          return Scaffold(
            appBar: ShellAppBar(
              title: Text(context.tr('app.listen.portion_title')),
            ),
            body: Center(child: Text(context.tr('app.listen.bm_none'))),
          );
        }
        return _body(context, b, span);
      },
    );
  }

  Widget _body(BuildContext context, BookmarkClip b, ClipSpan span) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final p = _current(b, span);
    final filing = filingOf(p, _chapters);
    final snap = snapTarget(p, _chapters);
    final sentences = sentencesOf(b);
    final range = coveredRange(p, sentences);
    final queued =
        b.stage == BookmarkStage.queued || b.stage == BookmarkStage.titled;
    final crosses = filing.crosses;
    final startLabel = filing.start?.label;
    return Scaffold(
      appBar: ShellAppBar(title: Text(context.tr('app.listen.portion_title'))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          Text(
            b.bookTitle.isEmpty ? b.itemId : b.bookTitle,
            style: text.titleMedium,
          ),
          Text(
            [
              if (b.author.isNotEmpty) b.author,
              context.tr('app.listen.portion_pressed', {
                'time': clock(b.position),
              }),
            ].join(' · '),
            style: text.bodySmall,
          ),
          const SizedBox(height: 12),
          _Track(
            span: span,
            portion: p,
            chapters: _chapters,
            pressed: b.position,
            onChanged: (n) => setState(() => _portion = n),
            onChangeEnd: (n) => _set(b, span, n),
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(clock(span.start), style: text.labelSmall),
              Text(clock(b.position), style: text.labelSmall),
              Text(clock(span.end), style: text.labelSmall),
            ],
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 12,
            runSpacing: 4,
            children: [
              _Key(
                scheme.outline,
                context.tr('app.listen.portion_legend_chapter'),
              ),
              _Key(
                scheme.tertiary,
                context.tr('app.listen.portion_legend_press'),
              ),
              _Key(
                scheme.primary,
                context.tr('app.listen.portion_legend_portion'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _Nudge(
                  label: context.tr('app.listen.portion_starts'),
                  time: clock(p.start),
                  back: () =>
                      _set(b, span, nudge(p, span, start: true, delta: -1)),
                  forward: () =>
                      _set(b, span, nudge(p, span, start: true, delta: 1)),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _Nudge(
                  label: context.tr('app.listen.portion_ends'),
                  time: clock(p.end),
                  back: () =>
                      _set(b, span, nudge(p, span, start: false, delta: -1)),
                  forward: () =>
                      _set(b, span, nudge(p, span, start: false, delta: 1)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Card(
            key: const Key('filed-under'),
            margin: EdgeInsets.zero,
            color: crosses ? scheme.tertiaryContainer : scheme.primaryContainer,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    startLabel == null
                        ? context.tr('app.listen.portion_filed_time')
                        : context.tr('app.listen.portion_filed', {
                            'chapter': startLabel,
                          }),
                    style: text.titleSmall,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    portionRange(p, clock),
                    style: text.titleMedium?.copyWith(
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  Text(
                    startLabel == null
                        ? gapLabel(p.length)
                        : context.tr('app.listen.portion_into', {
                            'gap': gapLabel(filing.intoStartChapter),
                            'len': gapLabel(p.length),
                          }),
                    style: text.bodySmall,
                  ),
                  if (filing.end != null)
                    Text(
                      context.tr('app.listen.portion_ends_in', {
                        'chapter': filing.end!.label,
                      }),
                      style: text.bodyMedium,
                    ),
                  if (snap != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      context.tr('app.listen.portion_cross', {
                        'gap': gapLabel(snap.start - p.start),
                        'chapter': snap.chapter.label,
                        'time': clock(snap.start),
                      }),
                      style: text.bodySmall,
                    ),
                    const SizedBox(height: 4),
                    FilledButton.tonal(
                      key: const Key('snap-start'),
                      onPressed: () =>
                          _set(b, span, snapped(p, _chapters, span)),
                      child: Text(
                        context.tr('app.listen.portion_snap', {
                          'chapter': snap.chapter.label,
                          'time': clock(snap.start),
                        }),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (sentences.isNotEmpty) ...[
            Text(
              context.tr('app.listen.portion_tap_hint'),
              style: text.bodySmall,
            ),
            const SizedBox(height: 4),
            for (var i = 0; i < sentences.length; i++) ...[
              if (_startsChapter(sentences, i) case final c?)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      const Expanded(child: Divider()),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Text(
                          context.tr('app.listen.portion_chapter_starts', {
                            'chapter': c.label,
                            'time': clock(c.start),
                          }),
                          style: text.labelSmall,
                        ),
                      ),
                      const Expanded(child: Divider()),
                    ],
                  ),
                ),
              _SentenceTile(
                key: Key('sentence-$i'),
                time: clock(sentences[i].start),
                words: sentences[i].text,
                selected: range != null && i >= range.first && i <= range.last,
                onTap: () => _tapSentence(b, span, sentences, i),
              ),
            ],
          ] else ...[
            Card(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.tr('app.listen.portion_whole_words'),
                      style: text.labelMedium,
                    ),
                    const SizedBox(height: 4),
                    Text(b.transcript),
                    const SizedBox(height: 4),
                    Text(
                      context.tr('app.listen.portion_whole_note'),
                      style: text.bodySmall,
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 16),
          if (queued)
            Text(
              context.tr('app.listen.portion_in_queue'),
              style: text.bodyMedium,
            )
          else
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton(
                key: const Key('send-portion'),
                onPressed: () => _send(b, p),
                child: Text(context.tr('app.listen.portion_send')),
              ),
            ),
        ],
      ),
    );
  }

  /// The chapter that begins between sentence [i - 1] and sentence [i], or null.
  BookChapter? _startsChapter(List<PortionSentence> all, int i) {
    if (i == 0 || _chapters.isEmpty) return null;
    final before = chapterOf(_chapters, all[i - 1].start);
    final here = chapterOf(_chapters, all[i].start);
    return before != null && here != null && before.index != here.index
        ? here
        : null;
  }
}

class _Key extends StatelessWidget {
  const _Key(this.color, this.label);

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 10,
        height: 10,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(2),
        ),
      ),
      const SizedBox(width: 5),
      Text(label, style: Theme.of(context).textTheme.labelSmall),
    ],
  );
}

class _Nudge extends StatelessWidget {
  const _Nudge({
    required this.label,
    required this.time,
    required this.back,
    required this.forward,
  });

  final String label, time;
  final VoidCallback back, forward;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(left: 4),
              child: Text(label, style: text.labelSmall),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                IconButton(
                  tooltip: context.tr('app.listen.portion_back'),
                  icon: const Icon(Ti.minus),
                  onPressed: back,
                ),
                Text(time, style: text.titleMedium),
                IconButton(
                  tooltip: context.tr('app.listen.portion_forward'),
                  icon: const Icon(Ti.plus),
                  onPressed: forward,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SentenceTile extends StatelessWidget {
  const _SentenceTile({
    super.key,
    required this.time,
    required this.words,
    required this.selected,
    required this.onTap,
  });

  final String time, words;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: selected ? scheme.primaryContainer : Colors.transparent,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Opacity(
            opacity: selected ? 1 : 0.55,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 58,
                  child: Text(
                    time,
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                ),
                Expanded(child: Text(words)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The clip as a track: chapter lines, the press and the two handles of the portion. The handles are a Material range
/// slider, so they have its touch size and its accessibility.
class _Track extends StatelessWidget {
  const _Track({
    required this.span,
    required this.portion,
    required this.chapters,
    required this.pressed,
    required this.onChanged,
    required this.onChangeEnd,
  });

  final ClipSpan span;
  final Portion portion;
  final List<BookChapter> chapters;
  final double pressed;
  final ValueChanged<Portion> onChanged;
  final ValueChanged<Portion> onChangeEnd;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final len = span.end - span.start;
    return SizedBox(
      height: 56,
      child: Stack(
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: _TrackPainter(
                chapterAt: [
                  for (final c in chapters)
                    if (c.start > span.start && c.start < span.end)
                      (c.start - span.start) / len,
                ],
                pressedAt: ((pressed - span.start) / len)
                    .clamp(0, 1)
                    .toDouble(),
                line: scheme.outline,
                flag: scheme.tertiary,
              ),
            ),
          ),
          Positioned.fill(
            child: RangeSlider(
              key: const Key('portion-handles'),
              min: span.start,
              max: span.end,
              values: RangeValues(portion.start, portion.end),
              onChanged: (v) =>
                  onChanged(clampPortion(Portion(v.start, v.end), span)),
              onChangeEnd: (v) =>
                  onChangeEnd(clampPortion(Portion(v.start, v.end), span)),
            ),
          ),
        ],
      ),
    );
  }
}

class _TrackPainter extends CustomPainter {
  _TrackPainter({
    required this.chapterAt,
    required this.pressedAt,
    required this.line,
    required this.flag,
  });

  final List<double> chapterAt;
  final double pressedAt;
  final Color line, flag;

  @override
  void paint(Canvas canvas, Size size) {
    // the slider's track is inset by its overlay radius; the lines follow the same inset
    const inset = 24.0;
    final w = size.width - inset * 2;
    final dash = Paint()
      ..color = line
      ..strokeWidth = 2;
    for (final f in chapterAt) {
      final x = inset + w * f;
      for (var y = 2.0; y < size.height - 2; y += 6) {
        canvas.drawLine(Offset(x, y), Offset(x, y + 3), dash);
      }
    }
    final x = inset + w * pressedAt;
    canvas.drawLine(
      Offset(x, 0),
      Offset(x, size.height),
      Paint()
        ..color = flag
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(_TrackPainter old) =>
      old.chapterAt.length != chapterAt.length ||
      old.pressedAt != pressedAt ||
      old.line != line ||
      old.flag != flag;
}
