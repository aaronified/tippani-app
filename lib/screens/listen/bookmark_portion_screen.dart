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
  final _scroll = ScrollController();
  List<GlobalKey> _keys = const [];

  /// The sentence being corrected in place, and what is typed into it.
  int? _editing;
  final _edit = TextEditingController();

  /// Whether a clip is playing, and the timer that says it has finished.
  bool _listening = false;
  Timer? _listenTimer;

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

  @override
  void dispose() {
    _listenTimer?.cancel();
    if (_listening) unawaited(widget.kit.player.stopClip());
    _scroll.dispose();
    _edit.dispose();
    super.dispose();
  }

  /// The sentence that holds [t] (seconds in the book), or the nearest before it.
  static int? _sentenceAt(List<PortionSentence> all, double t) {
    if (all.isEmpty) return null;
    var i = 0;
    for (var k = 0; k < all.length; k++) {
      if (all[k].start <= t) {
        i = k;
      } else {
        break;
      }
    }
    return i;
  }

  /// Brings sentence [i] into view, so the reader sees where the handle they are moving has got to.
  void _reveal(int? i) {
    if (i == null || i >= _keys.length) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final c = i < _keys.length ? _keys[i].currentContext : null;
      if (c != null && mounted) {
        Scrollable.ensureVisible(c, alignment: 0.3, duration: Duration.zero);
      }
    });
  }

  /// Which handle moved between [from] and [to], and the sentence it now sits in.
  int? _followed(List<PortionSentence> all, Portion from, Portion to) =>
      _sentenceAt(all, to.start != from.start ? to.start : to.end);

  /// Plays [from] to [to] of the bookmark's clip, or stops it when it is already playing.
  Future<void> _listen(BookmarkClip b, double from, double to) async {
    _listenTimer?.cancel();
    if (_listening) {
      setState(() => _listening = false);
      await widget.kit.player.stopClip();
      return;
    }
    final ok = await widget.kit.player.playClip(b.uuid, from, to);
    if (!mounted) return;
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.tr('app.listen.portion_no_clip'))),
      );
      return;
    }
    setState(() => _listening = true);
    _listenTimer = Timer(
      Duration(milliseconds: (((to - from).clamp(0.5, 3600)) * 1000).round()),
      () {
        if (mounted) setState(() => _listening = false);
      },
    );
  }

  void _startEdit(int i, String words) {
    _edit.text = words;
    setState(() => _editing = i);
  }

  /// The corrected sentence is kept, and the words of the whole clip follow it.
  Future<void> _saveEdit(BookmarkClip b, List<PortionSentence> all) async {
    final i = _editing;
    if (i == null) return;
    final texts = [for (final s in all) s.text];
    texts[i] = _edit.text.trim();
    setState(() => _editing = null);
    await widget.kit.player.setTranscript(b.uuid, texts: texts);
  }

  Future<void> _saveWhole(BookmarkClip b) async {
    final t = _edit.text.trim();
    setState(() => _editing = null);
    await widget.kit.player.setTranscript(b.uuid, transcript: t);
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
    if (_keys.length != sentences.length) {
      _keys = [for (var i = 0; i < sentences.length; i++) GlobalKey()];
    }
    final range = coveredRange(p, sentences);
    final queued =
        b.stage == BookmarkStage.queued || b.stage == BookmarkStage.titled;
    final crosses = filing.crosses;
    final startLabel = filing.start?.label;
    final height = MediaQuery.sizeOf(context).height;
    return Scaffold(
      appBar: ShellAppBar(title: Text(context.tr('app.listen.portion_title'))),
      // the controls stay put and the words scroll under them, so moving a handle shows where it has got to
      body: Column(
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: height * 0.55),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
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
                  const SizedBox(height: 8),
                  _Track(
                    span: span,
                    portion: p,
                    chapters: _chapters,
                    pressed: b.position,
                    onChanged: (n) {
                      setState(() => _portion = n);
                      _reveal(_followed(sentences, p, n));
                    },
                    onChangeEnd: (n) => _set(b, span, n),
                  ),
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
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: _Nudge(
                          label: context.tr('app.listen.portion_starts'),
                          time: clock(p.start),
                          back: () {
                            final n = nudge(p, span, start: true, delta: -1);
                            _set(b, span, n);
                            _reveal(_followed(sentences, p, n));
                          },
                          forward: () {
                            final n = nudge(p, span, start: true, delta: 1);
                            _set(b, span, n);
                            _reveal(_followed(sentences, p, n));
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _Nudge(
                          label: context.tr('app.listen.portion_ends'),
                          time: clock(p.end),
                          back: () {
                            final n = nudge(p, span, start: false, delta: -1);
                            _set(b, span, n);
                            _reveal(_followed(sentences, p, n));
                          },
                          forward: () {
                            final n = nudge(p, span, start: false, delta: 1);
                            _set(b, span, n);
                            _reveal(_followed(sentences, p, n));
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Card(
                    key: const Key('filed-under'),
                    margin: EdgeInsets.zero,
                    elevation: 0,
                    color: crosses
                        ? scheme.tertiaryContainer
                        : scheme.surfaceContainerHigh,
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
                          Text(
                            portionRange(p, clock),
                            style: text.titleMedium?.copyWith(
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                          if (startLabel == null)
                            Text(gapLabel(p.length), style: text.bodySmall)
                          else
                            Text(
                              context.tr('app.listen.portion_into', {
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
                              style: text.bodySmall,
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
                ],
              ),
            ),
          ),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 8, 0),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    sentences.isNotEmpty
                        ? context.tr('app.listen.portion_tap_hint')
                        : context.tr('app.listen.portion_whole_words'),
                    style: text.bodySmall,
                  ),
                ),
                if (b.hasClip)
                  TextButton.icon(
                    key: const Key('listen-portion'),
                    icon: Icon(_listening ? Ti.playerStop : Ti.volume),
                    label: Text(
                      context.tr(
                        _listening
                            ? 'app.listen.portion_stop'
                            : 'app.listen.portion_listen',
                      ),
                    ),
                    onPressed: () => _listen(b, p.start, p.end),
                  ),
              ],
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              controller: _scroll,
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (sentences.isNotEmpty)
                    for (var i = 0; i < sentences.length; i++) ...[
                      if (_startsChapter(sentences, i) case final c?)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            children: [
                              const Expanded(child: Divider()),
                              Flexible(
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                  ),
                                  child: Text(
                                    context.tr(
                                      'app.listen.portion_chapter_starts',
                                      {
                                        'chapter': c.label,
                                        'time': clock(c.start),
                                      },
                                    ),
                                    style: text.labelSmall,
                                    textAlign: TextAlign.center,
                                  ),
                                ),
                              ),
                              const Expanded(child: Divider()),
                            ],
                          ),
                        ),
                      KeyedSubtree(
                        key: _keys[i],
                        child: _editing == i
                            ? _EditBox(
                                controller: _edit,
                                onSave: () => _saveEdit(b, sentences),
                                onCancel: () => setState(() => _editing = null),
                              )
                            : _SentenceTile(
                                key: Key('sentence-$i'),
                                time: [
                                  clock(sentences[i].start),
                                  ?sentences[i].speaker,
                                ].join(' · '),
                                words: sentences[i].text,
                                selected:
                                    range != null &&
                                    i >= range.first &&
                                    i <= range.last,
                                onTap: () =>
                                    _tapSentence(b, span, sentences, i),
                                onListen: b.hasClip
                                    ? () => _listen(
                                        b,
                                        sentences[i].start,
                                        sentences[i].end,
                                      )
                                    : null,
                                onEdit: queued
                                    ? null
                                    : () => _startEdit(i, sentences[i].text),
                              ),
                      ),
                    ]
                  else if (_editing == -1)
                    _EditBox(
                      controller: _edit,
                      onSave: () => _saveWhole(b),
                      onCancel: () => setState(() => _editing = null),
                    )
                  else ...[
                    Text(b.transcript),
                    const SizedBox(height: 4),
                    Text(
                      context.tr('app.listen.portion_whole_note'),
                      style: text.bodySmall,
                    ),
                    if (!queued)
                      Align(
                        alignment: Alignment.centerRight,
                        child: IconButton(
                          key: const Key('edit-whole'),
                          tooltip: context.tr('app.listen.portion_edit'),
                          icon: const Icon(Ti.pencil),
                          onPressed: () => _startEdit(-1, b.transcript),
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: queued
                  ? Text(
                      context.tr('app.listen.portion_in_queue'),
                      style: text.bodyMedium,
                    )
                  : Align(
                      alignment: Alignment.centerRight,
                      child: FilledButton(
                        key: const Key('send-portion'),
                        onPressed: () => _send(b, p),
                        child: Text(context.tr('app.listen.portion_send')),
                      ),
                    ),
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
      elevation: 0,
      color: Theme.of(context).colorScheme.surfaceContainerHigh,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Row(
          children: [
            IconButton(
              tooltip: context.tr('app.listen.portion_back'),
              visualDensity: VisualDensity.compact,
              icon: const Icon(Ti.minus),
              onPressed: back,
            ),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(label, style: text.labelSmall),
                  Text(time, style: text.titleSmall),
                ],
              ),
            ),
            IconButton(
              tooltip: context.tr('app.listen.portion_forward'),
              visualDensity: VisualDensity.compact,
              icon: const Icon(Ti.plus),
              onPressed: forward,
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
    this.onListen,
    this.onEdit,
  });

  final String time, words;
  final bool selected;
  final VoidCallback onTap;

  /// Hear just this sentence, and correct its words in place; null leaves the button out.
  final VoidCallback? onListen, onEdit;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: selected ? scheme.secondaryContainer : Colors.transparent,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsetsDirectional.only(
            start: 10,
            top: 4,
            bottom: 4,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Opacity(
                  opacity: selected ? 1 : 0.6,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          time,
                          style: Theme.of(context).textTheme.labelSmall,
                        ),
                        Text(words),
                      ],
                    ),
                  ),
                ),
              ),
              if (onListen != null)
                IconButton(
                  tooltip: context.tr('app.listen.portion_listen_sentence'),
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Ti.volume, size: 20),
                  onPressed: onListen,
                ),
              if (onEdit != null)
                IconButton(
                  tooltip: context.tr('app.listen.portion_edit'),
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Ti.pencil, size: 20),
                  onPressed: onEdit,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A sentence being corrected where it stands: the field, a cross to discard and a tick to keep.
class _EditBox extends StatelessWidget {
  const _EditBox({
    required this.controller,
    required this.onSave,
    required this.onCancel,
  });

  final TextEditingController controller;
  final VoidCallback onSave, onCancel;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: TextField(
            key: const Key('edit-words'),
            controller: controller,
            autofocus: true,
            minLines: 1,
            maxLines: 6,
            textCapitalization: TextCapitalization.sentences,
          ),
        ),
        IconButton(
          tooltip: context.tr('common.action.cancel.label'),
          icon: Icon(Ti.x, color: Theme.of(context).colorScheme.error),
          onPressed: onCancel,
        ),
        IconButton(
          key: const Key('save-words'),
          tooltip: context.tr('common.action.save.label'),
          icon: const Icon(Ti.check),
          onPressed: onSave,
        ),
      ],
    ),
  );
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
