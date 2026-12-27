import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../../library/models.dart' show Quote;
import '../../listen/listen_kit.dart';
import '../../listen/player/bookmark_clip.dart';
import '../../listen/player/bookmark_pipeline.dart';
import '../../listen/player/player_state.dart';
import '../../listen/portion/portion.dart';
import '../../theme/material_surface.dart';
import '../../theme/icon_sizes.dart';
import '../../theme/tabler.dart';
import '../../widgets/edge_fade_row.dart' show VerticalEdgeFade;
import '../../widgets/message_bar.dart';
import 'bookmarks_screen.dart' show bookmarkErrorToken;
import 'listen_format.dart';
import '../../widgets/app_field.dart';
import '../../widgets/problem_note.dart';
import '../library_widgets.dart';
import '../../detail/inline_edit.dart' show EditKeys;

/// A short stretch of time as people read it: in seconds below two minutes, as [spanWords] writes them, and a clock
/// reading from there, because a portion is tuned to the second and "3 min" would hide that.
String gapLabel(Words tr, double seconds) {
  final s = seconds.isFinite && seconds > 0 ? seconds.round() : 0;
  return s < 120 ? spanWords(tr, seconds) : clock(seconds);
}

/// The clip screen of one bookmark: where the clip lies in the book, the two handles that choose the portion, the
/// sentences when the engine gave times, and the card that says which chapter and time the quote will be filed under
/// (ADR-0049, ADR-0055). Add to annotations puts the quote on its work and closes the screen (ADR-0113). Given a
/// [quote] it is the same screen in edit mode: the handles start where the quote's audio is and Save changes tunes it.
class BookmarkPortionScreen extends StatefulWidget {
  const BookmarkPortionScreen({
    super.key,
    required this.kit,
    required this.uuid,
    this.chapters,
    this.quote,
  });

  final ListenKit kit;
  final String uuid;

  /// The book's chapters when the caller already has them (a test); otherwise read from the player or the server.
  final List<BookChapter>? chapters;

  /// The quote made from this clip, when the screen is opened to tune it; null when it is opened to add the clip.
  final Quote? quote;

  @override
  State<BookmarkPortionScreen> createState() => _BookmarkPortionScreenState();
}

/// About how long after a clip is started its sound begins, so Stop does not turn back to Listen before the end.
const _soundBegins = Duration(milliseconds: 300);

class _BookmarkPortionScreenState extends State<BookmarkPortionScreen> {
  List<BookChapter> _chapters = const [];
  Portion? _portion;
  int? _anchor;
  final _scroll = ScrollController();
  List<GlobalKey> _keys = const [];

  /// The words under the controls, moved (not rebuilt) between the two layouts, so a field being typed in keeps its
  /// text and the keyboard stays up.
  final _wordsKey = GlobalKey();

  /// Whether the screen is too short to keep the controls still above the words: the whole page then scrolls as one.
  bool _short = false;

  /// The sentence being corrected in place, and what is typed into it.
  int? _editing;
  final _edit = TextEditingController();

  /// What the box held when it opened: only a change to it is written.
  String _was = '';

  /// Whether a clip is playing, and the timer that says it has finished.
  bool _listening = false;
  Timer? _listenTimer;

  /// An add or a save is on its way; the button waits for it so one press makes one quote.
  bool _working = false;

  /// What to say under a clip marked added: that its quote is in the annotations; or, none being there, that it went
  /// to Pending imports, as an older app sent it, or else that its quote is gone. Null until the library has been
  /// looked in, so none of them is said early.
  String? _addedLine;

  /// Its quote is in the library, whether or not the row has been marked added yet: no second one is offered.
  bool _written = false;

  BookmarkClip? get _row {
    for (final b in widget.kit.player.bookmarks) {
      if (b.uuid == widget.uuid) return b;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    final a = widget.quote?.audio;
    if (a != null) _portion = Portion(a.start, a.end ?? a.start + 1);
    unawaited(_loadChapters());
    unawaited(_findQuote());
  }

  Future<void> _findQuote() async {
    final b = _row;
    final pipeline = widget.kit.bookmarks;
    if (widget.quote != null) return;
    String? line;
    var written = false;
    if (b != null && pipeline != null) {
      try {
        final queued = b.stage == BookmarkStage.queued;
        final made = await pipeline.addedFrom(b);
        written = made != null;
        // written, but the app stopped before the row was marked
        if (written && !queued) await pipeline.player.markQueued(b.uuid);
        final q = made ?? (queued ? await pipeline.quoteOf(b) : null);
        if (q != null) {
          final a = q.audio;
          // Tune is offered on the quote only while its clip still holds its audio time
          line = a != null && b.hasWords && b.holdsAudio(a.itemId, a.start)
              ? 'app.listen.portion_in_annotations'
              : 'app.listen.portion_in_annotations_plain';
        } else if (queued) {
          // only of a row found marked added: a press of Add on this screen marks it while the screen closes
          line = pipeline.sentToPendingImports(b)
              ? 'app.listen.portion_in_queue'
              : 'app.listen.portion_added_gone';
        }
      } on Object {
        // a library that cannot be read leaves the row as the phone has it, with nothing said of its quote
      }
    }
    if (mounted) {
      setState(() {
        _addedLine = line;
        _written = written;
      });
    }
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

  /// Brings sentence [i] into view, so the reader sees where the handle they are moving has got to. Not on a short
  /// screen: there the page is one scroll, and following the words would take the handle from under the finger.
  void _reveal(int? i) {
    if (_short || i == null || i >= _keys.length) return;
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
    // The phone plays until it has reached [to], which is its length plus the moment sound takes to begin.
    _listenTimer = Timer(
      Duration(milliseconds: (((to - from).clamp(0.5, 3600)) * 1000).round()) +
          _soundBegins,
      () {
        if (mounted) setState(() => _listening = false);
      },
    );
  }

  void _startEdit(int i, String words) {
    _was = words;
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
    // an unchanged box writes nothing: an empty one opened over no words would take away any made while it was open
    if (t == _was.trim()) return;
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

  /// Adds the clip to the work's annotations (or saves the tuning of its quote) and closes the screen, so the reader
  /// lands on the page where the quote is.
  Future<void> _add(BookmarkClip b, Portion? p) async {
    final pipeline = widget.kit.bookmarks;
    if (pipeline == null || _working) return;
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    final tr = context.tr;
    final title = b.bookTitle.isEmpty ? b.itemId : b.bookTitle;
    setState(() => _working = true);
    try {
      final q = widget.quote;
      String say;
      if (q != null) {
        await pipeline.updatePortion(b, q, p!, chapters: _chapters);
        say = tr('app.listen.portion_updated');
      } else if (p == null) {
        final r = await pipeline.addWhole(b);
        say = r.alreadyThere
            ? tr('app.listen.portion_in_annotations_plain')
            : tr('app.listen.portion_added', {'title': title});
      } else {
        final r = await pipeline.addPortion(b, p, chapters: _chapters);
        say = switch (r.bookmark) {
          _ when r.alreadyThere => tr(
            'app.listen.portion_in_annotations_plain',
          ),
          BookmarkMove.moved => tr('app.listen.portion_moved', {
            'title': title,
            'time': clock(p.start),
          }),
          BookmarkMove.failed || BookmarkMove.noClient => tr(
            'app.listen.portion_not_moved',
            {'title': title},
          ),
          _ => tr('app.listen.portion_added', {'title': title}),
        };
      }
      messenger.showSnackBar(SnackBar(content: Text(say)));
      if (mounted) nav.pop(true);
    } on NoWorkForBookmark {
      messenger.showSnackBar(
        SnackBar(content: Text(tr('app.listen.portion_no_work'))),
      );
      if (mounted) setState(() => _working = false);
    } on Object {
      messenger.showSnackBar(
        SnackBar(content: Text(tr('app.listen.portion_failed'))),
      );
      if (mounted) setState(() => _working = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.kit.player,
      builder: (context, _) {
        final b = _row;
        if (b == null) {
          return Scaffold(
            appBar: ShellAppBar(
              title: Text(context.tr('app.listen.portion_title')),
            ),
            body: EmptyState(
              icon: Ti.bookmark,
              hint: context.tr('app.listen.bm_none'),
            ),
          );
        }
        final span = ClipSpan.of(b);
        if (span == null) return _wholeBody(context, b);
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
    final editing = widget.quote != null;
    // a clip already added is locked, except to the tuning of its own quote
    final queued = !editing && (_written || b.stage == BookmarkStage.queued);
    final crosses = filing.crosses;
    final startLabel = filing.start?.label;
    final height = MediaQuery.sizeOf(context).height;
    final wordless = sentences.isEmpty && !b.hasWords;
    final textSize = MediaQuery.textScalerOf(context).scale(14) / 14;
    final controls = Padding(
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
            onChanged: queued
                ? null
                : (n) {
                    setState(() => _portion = n);
                    _reveal(_followed(sentences, p, n));
                  },
            onChangeEnd: queued ? null : (n) => _set(b, span, n),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(clock(span.start), style: text.labelSmall),
              // the middle of the track, not the press: the press has its own blue mark on it
              Text(clock((span.start + span.end) / 2), style: text.labelSmall),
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
          _Nudges(
            starts: _Nudge(
              label: context.tr('app.listen.portion_starts'),
              time: clock(p.start),
              back: queued
                  ? null
                  : () {
                      final n = nudge(p, span, start: true, delta: -1);
                      _set(b, span, n);
                      _reveal(_followed(sentences, p, n));
                    },
              forward: queued
                  ? null
                  : () {
                      final n = nudge(p, span, start: true, delta: 1);
                      _set(b, span, n);
                      _reveal(_followed(sentences, p, n));
                    },
            ),
            ends: _Nudge(
              label: context.tr('app.listen.portion_ends'),
              time: clock(p.end),
              back: queued
                  ? null
                  : () {
                      final n = nudge(p, span, start: false, delta: -1);
                      _set(b, span, n);
                      _reveal(_followed(sentences, p, n));
                    },
              forward: queued
                  ? null
                  : () {
                      final n = nudge(p, span, start: false, delta: 1);
                      _set(b, span, n);
                      _reveal(_followed(sentences, p, n));
                    },
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: Card(
              key: const Key('filed-under'),
              margin: EdgeInsets.zero,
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
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    if (startLabel == null)
                      Text(
                        gapLabel(context.tr, p.length),
                        style: text.bodySmall,
                      )
                    else
                      Text(
                        context.tr('app.listen.portion_into', {
                          'gap': gapLabel(context.tr, filing.intoStartChapter),
                          'len': gapLabel(context.tr, p.length),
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
                          'gap': gapLabel(context.tr, snap.start - p.start),
                          'chapter': snap.chapter.label,
                          'time': clock(snap.start),
                        }),
                        style: text.bodySmall,
                      ),
                      const SizedBox(height: 8),
                      FilledButton.tonal(
                        key: const Key('snap-start'),
                        onPressed: queued
                            ? null
                            : () => _set(b, span, snapped(p, _chapters, span)),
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
          ),
        ],
      ),
    );
    Widget hint({required bool inFooter}) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 8, 0),
      child: Row(
        children: [
          Expanded(
            child: inFooter
                ? const SizedBox.shrink()
                : Text(
                    sentences.isNotEmpty
                        ? context.tr('app.listen.portion_tap_hint')
                        : wordless
                        ? _noWordsLine(context, b)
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
              onPressed: () {
                final w = portionWindow(p, sentences, span);
                unawaited(_listen(b, w.start, w.end));
              },
            ),
        ],
      ),
    );
    final words = Padding(
      key: _wordsKey,
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // what is being typed stays, though the phone may make words for the clip meanwhile
          if (_editing == -1 || wordless)
            ..._noWords(context, b, canType: !queued)
          else if (sentences.isNotEmpty)
            for (var i = 0; i < sentences.length; i++) ...[
              if (_startsChapter(sentences, i) case final c?)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      const Expanded(child: Divider()),
                      Flexible(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          child: Text(
                            context.tr('app.listen.portion_chapter_starts', {
                              'chapter': c.label,
                              'time': clock(c.start),
                            }),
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
                        // a run of chosen sentences is one panel: round only where it starts and ends
                        roundTop:
                            i == range?.first ||
                            _editing == i - 1 ||
                            _startsChapter(sentences, i) != null,
                        roundBottom:
                            i == range?.last ||
                            _editing == i + 1 ||
                            (i + 1 < sentences.length &&
                                _startsChapter(sentences, i + 1) != null),
                        time: [
                          clock(sentences[i].start),
                          ?sentences[i].speaker,
                        ].join(' · '),
                        words: sentences[i].text,
                        selected:
                            range != null &&
                            i >= range.first &&
                            i <= range.last,
                        onTap: queued
                            ? null
                            : () => _tapSentence(b, span, sentences, i),
                        onListen: b.hasClip
                            ? () {
                                final w = lineWindow(sentences[i], span);
                                unawaited(_listen(b, w.start, w.end));
                              }
                            : null,
                        onEdit: queued
                            ? null
                            : () => _startEdit(i, sentences[i].text),
                      ),
              ),
            ]
          else ...[
            ?_failure(context, b),
            Text(b.transcript),
            const SizedBox(height: 4),
            Text(
              context.tr('app.listen.portion_whole_note'),
              style: text.bodySmall,
            ),
            if (!queued) _editWhole(context, b),
          ],
        ],
      ),
    );
    final add = Align(
      alignment: Alignment.centerRight,
      child: FilledButton(
        key: Key(editing ? 'save-portion' : 'add-portion'),
        // nothing to add until the clip has words, nor while the first ones are still in the box
        onPressed:
            _working ||
                (_editing == -1 && _was.isEmpty) ||
                BookmarkPipeline.wordsOf(b, p).trim().isEmpty
            ? null
            : () => _add(b, p),
        child: Text(
          context.tr(
            editing ? 'app.listen.portion_update' : 'app.listen.portion_add',
          ),
        ),
      ),
    );
    Widget footer({required bool withLine}) => SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
        child: queued
            ? _added(context)
            : withLine
            ? Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(_noWordsLine(context, b), style: text.bodySmall),
                  const SizedBox(height: 4),
                  add,
                ],
              )
            : add,
      ),
    );
    return Scaffold(
      appBar: ShellAppBar(title: Text(context.tr('app.listen.portion_title'))),
      body: AboveTheMessage(
        child: LayoutBuilder(
          builder: (context, box) {
            // a small phone, large text or the keyboard up: still controls would leave the words a line or two
            _short =
                box.maxHeight - MediaQuery.paddingOf(context).bottom <
                _roomForBoth * textSize;
            // on a short screen the words' place is below the fold, so why Add is off is said beside it instead; not
            // while they are being typed, when the keyboard leaves no room and the field says it
            final lineInFooter =
                _short && wordless && !queued && _editing == null;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_short)
                  Expanded(
                    child: VerticalEdgeFade(
                      // each scroller keeps its own place under its own key, so the words are where they were left
                      // when the keyboard goes and the two layouts change over
                      child: SingleChildScrollView(
                        key: const PageStorageKey('portion-page'),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            controls,
                            const Divider(height: 1),
                            hint(inFooter: lineInFooter),
                            words,
                          ],
                        ),
                      ),
                    ),
                  )
                else ...[
                  // the controls stay put and the words scroll under them, so moving a handle shows where it has got to
                  ConstrainedBox(
                    constraints: BoxConstraints(maxHeight: height * 0.55),
                    // it scrolls on its own above the words: the fade says the card under it goes on
                    child: VerticalEdgeFade(
                      child: SingleChildScrollView(
                        key: const PageStorageKey('portion-controls'),
                        child: controls,
                      ),
                    ),
                  ),
                  const Divider(height: 1),
                  hint(inFooter: false),
                  Expanded(
                    child: VerticalEdgeFade(
                      child: SingleChildScrollView(
                        key: const PageStorageKey('portion-words'),
                        controller: _scroll,
                        child: words,
                      ),
                    ),
                  ),
                ],
                footer(withLine: lineInFooter),
              ],
            );
          },
        ),
      ),
    );
  }

  /// A clip made before the portion screen: it does not know where it lies, so there is nothing to tune. It can still
  /// be added whole, filed at the second it was pressed.
  Widget _wholeBody(BuildContext context, BookmarkClip b) {
    final text = Theme.of(context).textTheme;
    final added = _written || b.stage == BookmarkStage.queued;
    return Scaffold(
      appBar: ShellAppBar(title: Text(context.tr('app.listen.portion_title'))),
      body: AboveTheMessage(
        child: Column(
          children: [
            Expanded(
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
                      context.tr('app.listen.portion_pressed', {
                        'time': clock(b.position),
                      }),
                      style: text.bodySmall,
                    ),
                    const SizedBox(height: 12),
                    if (b.hasWords && _editing != -1) ...[
                      ?_failure(context, b),
                      Text(b.transcript),
                      if (!added) _editWhole(context, b),
                    ] else ...[
                      if (!b.hasWords) ...[
                        Text(_noWordsLine(context, b), style: text.bodySmall),
                        const SizedBox(height: 6),
                      ],
                      ..._noWords(context, b, canType: !added),
                    ],
                  ],
                ),
              ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: added
                    ? _added(context)
                    : Align(
                        alignment: Alignment.centerRight,
                        child: FilledButton(
                          key: const Key('add-portion'),
                          onPressed: _working || !b.hasWords || _editing == -1
                              ? null
                              : () => _add(b, null),
                          child: Text(context.tr('app.listen.portion_add')),
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// The line under a clip already added, in place of the Add button.
  Widget _added(BuildContext context) => switch (_addedLine) {
    final line? => Text(
      context.tr(line),
      style: Theme.of(context).textTheme.bodyMedium,
    ),
    null => const SizedBox.shrink(),
  };

  /// What to say of a clip that has no words yet. A press still being recorded has nothing to hear either, and the
  /// line says so, where Listen would otherwise be missing without a word.
  String _noWordsLine(BuildContext context, BookmarkClip b) => context.tr(
    !b.hasClip && b.stage == BookmarkStage.pending && b.transcribeError == null
        ? 'app.listen.portion_words_recording'
        : 'app.listen.portion_words_none',
  );

  /// The pencil over the words of a clip shown whole.
  Widget _editWhole(BuildContext context, BookmarkClip b) => Align(
    alignment: Alignment.centerRight,
    child: IconButton(
      key: const Key('edit-whole'),
      tooltip: context.tr('app.listen.portion_edit'),
      icon: const Icon(Ti.pencil),
      onPressed: () => _startEdit(-1, b.transcript),
    ),
  );

  /// In place of the words a clip does not have: why the phone could not make them, and the way to write them.
  List<Widget> _noWords(
    BuildContext context,
    BookmarkClip b, {
    required bool canType,
  }) => [
    ?_failure(context, b),
    if (_editing == -1)
      _EditBox(
        controller: _edit,
        onSave: () => _saveWhole(b),
        onCancel: () => setState(() => _editing = null),
      )
    else if (canType)
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: OutlinedButton.icon(
          key: const Key('type-words'),
          icon: const Icon(Ti.pencil),
          label: Text(context.tr('app.listen.portion_type')),
          onPressed: () => _startEdit(-1, ''),
        ),
      ),
  ];

  /// Why the words were not made, in the error colour, while the clip still waits for them; null otherwise. The
  /// Bookmarks tab said it, and this screen, where the words are looked for, said nothing.
  Widget? _failure(BuildContext context, BookmarkClip b) {
    if (!b.waitingForWords || b.transcribeError == null) return null;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Ti.alertCircle,
            size: IconSizes.inline,
            color: Theme.of(context).colorScheme.error,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: ErrorLine(context.tr(bookmarkErrorToken(b.transcribeError))),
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

/// The least height, at normal text, that holds the controls still and still shows a few sentences under them.
const double _roomForBoth = 600;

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

/// Starts and Ends beside each other while each keeps its time whole on one line; where large text leaves too little
/// room, one above the other, so both stay the same size and a time is never broken ("1:08:0 / 2").
class _Nudges extends StatelessWidget {
  const _Nudges({required this.starts, required this.ends});

  final _Nudge starts, ends;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);
    var words = 0.0;
    for (final (s, style) in [
      (starts.label, text.labelSmall),
      (ends.label, text.labelSmall),
      (starts.time, text.titleSmall),
      (ends.time, text.titleSmall),
    ]) {
      final painter = TextPainter(
        text: TextSpan(text: s, style: style),
        textDirection: direction,
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      words = math.max(words, painter.width);
      painter.dispose();
    }
    // a stepper is its two buttons (the glyph, a finger's 40 at least), the words and the card's padding
    final button = math.max(40.0, scaler.scale(IconSizes.standard));
    final each = button * 2 + words + 4;
    return LayoutBuilder(
      builder: (context, box) => each * 2 + 4 <= box.maxWidth
          ? Row(
              spacing: 4,
              children: [
                Expanded(child: starts),
                Expanded(child: ends),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 8,
              children: [starts, ends],
            ),
    );
  }
}

class _Nudge extends StatelessWidget {
  const _Nudge({
    required this.label,
    required this.time,
    required this.back,
    required this.forward,
  });

  final String label, time;

  /// Null once the clip is sent: its time is fixed, and the steppers say so by being off.
  final VoidCallback? back, forward;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Card(
      margin: EdgeInsets.zero,
      color: Theme.of(context).colorScheme.surfaceContainerHigh,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: Row(
          children: [
            _HoldButton(
              tooltip: context.tr('app.listen.portion_back'),
              icon: Ti.minus,
              onStep: back,
            ),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(label, style: text.labelSmall),
                  Text(
                    time,
                    style: text.titleSmall,
                    maxLines: 1,
                    softWrap: false,
                  ),
                ],
              ),
            ),
            _HoldButton(
              tooltip: context.tr('app.listen.portion_forward'),
              icon: Ti.plus,
              onStep: forward,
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
    required this.roundTop,
    required this.roundBottom,
    required this.onTap,
    this.onListen,
    this.onEdit,
  });

  final String time, words;
  final bool selected;

  /// Whether this tile is the first or the last of its run, so its corners are round there and square where it meets
  /// the next chosen one.
  final bool roundTop, roundBottom;
  final VoidCallback? onTap;

  /// Hear just this sentence, and correct its words in place; null leaves the button out.
  final VoidCallback? onListen, onEdit;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    const corner = Radius.circular(10);
    final shape = selected
        ? BorderRadius.vertical(
            top: roundTop ? corner : Radius.zero,
            bottom: roundBottom ? corner : Radius.zero,
          )
        : const BorderRadius.all(corner);
    return Material(
      color: selected ? scheme.secondaryContainer : Colors.transparent,
      borderRadius: shape,
      child: InkWell(
        borderRadius: shape,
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

/// A sentence being corrected where it stands: the field, then the tick and the cross that end every edit.
class _EditBox extends StatefulWidget {
  const _EditBox({
    required this.controller,
    required this.onSave,
    required this.onCancel,
  });

  final TextEditingController controller;
  final VoidCallback onSave, onCancel;

  @override
  State<_EditBox> createState() => _EditBoxState();
}

class _EditBoxState extends State<_EditBox> {
  // the words as they stood when the pencil was pressed: the tick lights when they differ
  late final _was = widget.controller.text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: AppTextField(
            controlKey: const Key('edit-words'),
            controller: widget.controller,
            autofocus: true,
            minLines: 1,
            maxLines: 6,
            textCapitalization: TextCapitalization.sentences,
          ),
        ),
        ValueListenableBuilder(
          valueListenable: widget.controller,
          builder: (context, value, _) => EditKeys(
            label: '',
            saveTip: context.tr('common.action.save.label'),
            discardTip: context.tr('common.action.cancel.label'),
            tickKey: const Key('save-words'),
            armed: value.text.trim() != _was.trim(),
            onSave: widget.onSave,
            onDiscard: widget.onCancel,
          ),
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

  /// Null once the clip is sent: the handles are drawn off and do not move.
  final ValueChanged<Portion>? onChanged;
  final ValueChanged<Portion>? onChangeEnd;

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
              onChanged: onChanged == null
                  ? null
                  : (v) =>
                        onChanged!(clampPortion(Portion(v.start, v.end), span)),
              onChangeEnd: onChangeEnd == null
                  ? null
                  : (v) => onChangeEnd!(
                      clampPortion(Portion(v.start, v.end), span),
                    ),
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

/// A step button that goes on stepping while it is held, quicker the longer it is: a tap is one step, a long
/// press is the drag the slider gives, one hand on one thumb.
class _HoldButton extends StatefulWidget {
  const _HoldButton({
    required this.tooltip,
    required this.icon,
    required this.onStep,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback? onStep;

  @override
  State<_HoldButton> createState() => _HoldButtonState();
}

class _HoldButtonState extends State<_HoldButton> {
  Timer? _timer;
  int _steps = 0;

  void _start() {
    _steps = 0;
    _tick();
  }

  void _tick() {
    final step = widget.onStep;
    if (step == null) return;
    step();
    _steps++;
    // 250 ms between steps at first, 40 ms once it has been going a couple of seconds
    final gap = _steps < 4
        ? 250
        : (_steps < 12 ? 120 : (_steps < 24 ? 70 : 40));
    _timer = Timer(Duration(milliseconds: gap), _tick);
  }

  void _stop() {
    _timer?.cancel();
    _timer = null;
  }

  @override
  void dispose() {
    _stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
    onLongPressStart: (_) => _start(),
    onLongPressEnd: (_) => _stop(),
    onLongPressCancel: _stop,
    // the tooltip would take the long press for itself, so it only shows on hover
    child: Tooltip(
      message: widget.tooltip,
      triggerMode: TooltipTriggerMode.manual,
      child: IconButton(
        visualDensity: VisualDensity.compact,
        // no padding of its own: the finger's 40 round it is room enough, and large text needs the width for the time
        padding: EdgeInsets.zero,
        icon: Icon(widget.icon),
        onPressed: widget.onStep,
      ),
    ),
  );
}
