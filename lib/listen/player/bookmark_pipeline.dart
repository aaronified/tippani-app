import '../../library/bulk_ops.dart' show QuoteAsDraft;
import '../../library/library_store.dart';
import '../../library/models.dart';
import '../abs/abs_client.dart';
import '../portion/portion.dart';
import '../portion/quote_audio.dart';
import '../portion/quote_audio_waiting.dart';
import 'bookmark_clip.dart';
import 'bookmark_moves.dart';
import 'listen_controller.dart';

/// The step of the bookmark pipeline that Dart owns: a clip that has its words becomes one quote on its book, in the
/// library, tagged `bookmark` and holding where in the audiobook it was said (ADR-0113). The ordinary push sync
/// sends it to the server like any other quote, with its audio time (ADR-0057). It does not wait in the server's
/// Pending imports: the reader tuned it on the phone, which is the review.
class BookmarkPipeline {
  BookmarkPipeline({
    required this.player,
    this.library,
    this.workIdOf,
    this.absClient,
    this.moves,
    this.waiting,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final ListenController player;

  /// Where the quote is written: the phone's own library. Null where there is none (a test about something else).
  final LibraryStore? library;

  /// The work a source item belongs to (its audiobook edition), or null when the library has none.
  final Future<int?> Function(String itemId)? workIdOf;

  /// The Audiobookshelf client the phone uses (the gateway one when there is one), for moving a bookmark.
  final AbsClient? Function()? absClient;

  /// Keeps an Audiobookshelf move that did not finish, to be tried again. Null where there is nowhere to keep it.
  final BookmarkMoveQueue? moves;

  /// What an older app kept of the clips it sent to Pending imports (ADR-0057). Null where there is nowhere to keep it.
  final QuoteAudioWaiting? waiting;

  final DateTime Function() _clock;

  /// `3:42:10` or `42:10`.
  static String where(double seconds) {
    final t = seconds.isFinite && seconds > 0 ? seconds.floor() : 0;
    final h = t ~/ 3600;
    final m = (t % 3600) ~/ 60;
    final s = t % 60;
    String two(int n) => n.toString().padLeft(2, '0');
    return h > 0 ? '$h:${two(m)}:${two(s)}' : '$m:${two(s)}';
  }

  /// The quote for [b] with a chosen [portion]. The words are [words] (the selected sentences, or the whole clip's
  /// when the engine gave no times). It is filed under the chapter where the portion starts; the end chapter, when
  /// it is another one, is named in the location so nothing is hidden. The numeric audio fields go with it.
  static ({String chapter, String location, QuoteAudio audio}) filingFor(
    BookmarkClip b,
    Portion portion,
    List<BookChapter> chapters,
  ) {
    final f = filingOf(portion, chapters);
    final chapter = f.start?.label ?? b.chapterTitle;
    final parts = [
      portionRange(portion, where),
      if (chapter.isNotEmpty) chapter,
      if (f.end != null) 'ends in ${f.end!.label}',
    ];
    return (
      chapter: chapter,
      location: parts.join(' · '),
      audio: QuoteAudio.of(portion, chapters, b.itemId),
    );
  }

  /// The words of [portion] in [b]: the selected sentences, or the whole clip's when it has none with times.
  static String wordsOf(BookmarkClip b, Portion portion) =>
      wordsIn(portion, sentencesOf(b)) ?? b.transcript;

  /// The title an Audiobookshelf bookmark gets from its words: the first 60 characters, cut at a space.
  static String bookmarkTitle(String words) {
    final t = words.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).join(' ');
    if (t.length <= 60) return t;
    final cut = t.lastIndexOf(' ', 60);
    final end = cut >= 30 ? cut : 60;
    return '${t.substring(0, end).replaceAll(RegExp(r'[,;:\- ]+$'), '')}…';
  }

  Future<int> _workFor(BookmarkClip b) async {
    if (library == null) throw StateError('no library to add the quote to');
    final id = await workIdOf?.call(b.itemId);
    if (id == null) throw const NoWorkForBookmark();
    return id;
  }

  /// Adds the quote for [b] with the chosen [portion] to its work's annotations, then moves the Audiobookshelf
  /// bookmark to the portion's start (ADR-0049, answer 2: always). The quote goes first and never waits on the
  /// bookmark: if the move fails the quote is still added and [PortionAdded.bookmark] says what happened. A clip
  /// whose quote is already there ([addedFrom]) is only marked added.
  Future<PortionAdded> addPortion(
    BookmarkClip b,
    Portion portion, {
    required List<BookChapter> chapters,
  }) async {
    if (await _finishAdd(b) case final done?) return done;
    final workId = await _workFor(b);
    final words = wordsOf(b, portion);
    final f = filingFor(b, portion, chapters);
    final quote = await library!.addQuote(
      QuoteDraft(
        workId: workId,
        text: words,
        chapter: f.chapter,
        location: f.location,
        note: _note,
        tags: const [bookmarkTag],
        notedAt: b.createdAt,
        audio: f.audio,
      ),
    );
    await player.markQueued(b.uuid);
    final move = await _moveBookmark(b, portion.start, portion.end, words);
    await player.setPortion(
      b.uuid,
      portion.start,
      portion.end,
      moved: move == BookmarkMove.moved,
    );
    return PortionAdded(bookmark: move, quote: quote);
  }

  /// Adds a clip that cannot be tuned (a row made before the portion screen: it does not know where its clip lies)
  /// whole, filed at the second it was pressed. Nothing moves on Audiobookshelf.
  Future<PortionAdded> addWhole(BookmarkClip b) async {
    if (await _finishAdd(b) case final done?) return done;
    final workId = await _workFor(b);
    final quote = await library!.addQuote(
      QuoteDraft(
        workId: workId,
        text: b.transcript,
        chapter: b.chapterTitle,
        location: b.chapterTitle.isEmpty
            ? where(b.position)
            : '${where(b.position)} · ${b.chapterTitle}',
        note: _note,
        tags: const [bookmarkTag],
        notedAt: b.createdAt,
        audio: QuoteAudio(start: b.position, itemId: b.itemId),
      ),
    );
    await player.markQueued(b.uuid);
    return PortionAdded(bookmark: BookmarkMove.unchanged, quote: quote);
  }

  /// Changes the quote [q] that was made from [b] to the portion now chosen: its words, time and chapter. The
  /// reader's note, colour and tags stay. The Audiobookshelf bookmark is not moved again.
  Future<Quote> updatePortion(
    BookmarkClip b,
    Quote q,
    Portion portion, {
    required List<BookChapter> chapters,
  }) async {
    final store = library;
    if (store == null) throw StateError('no library to change the quote in');
    final f = filingFor(b, portion, chapters);
    final updated = await store.updateQuote(
      q.id,
      q.toDraft(
        text: wordsOf(b, portion),
        chapter: f.chapter,
        location: f.location,
        audio: f.audio,
      ),
    );
    await player.setPortion(b.uuid, portion.start, portion.end);
    return updated;
  }

  /// Whether [b] was sent to Pending imports by an older app and may still wait there: that app kept its audio time
  /// for the approval (ADR-0057). A clip added straight to the annotations since (ADR-0113) has no such entry.
  bool sentToPendingImports(BookmarkClip b) =>
      waiting?.load().any(
        (w) =>
            w.audio.itemId == b.itemId &&
            (b.holdsAudio(w.audio.itemId, w.audio.start) ||
                (w.audio.start - b.position).abs() < 1),
      ) ??
      false;

  /// The quote that was made from [b], or null: the one on its work whose audio is in this clip of this book.
  Future<Quote?> quoteOf(BookmarkClip b) async {
    final store = library;
    if (store == null) return null;
    final id = await workIdOf?.call(b.itemId);
    if (id == null) return null;
    for (final q in await store.quotes(workId: id)) {
      final a = q.audio;
      if (a != null && b.holdsAudio(a.itemId, a.start)) return q;
    }
    return null;
  }

  /// The quote already written for [b], or null. It holds the press's own time and its book, so it is found on
  /// whichever work it is now, for a clip with no bounds too, and apart from a neighbouring clip's quote.
  Future<Quote?> addedFrom(BookmarkClip b) async {
    final store = library;
    final at = b.createdAt?.millisecondsSinceEpoch;
    if (store == null || at == null) return null;
    for (final q in await store.quotes()) {
      if (q.audio?.itemId == b.itemId &&
          q.notedAt.millisecondsSinceEpoch == at) {
        return q;
      }
    }
    return null;
  }

  /// The app can stop after a quote is written and before its row is marked added: marks the row then, and makes no
  /// second quote. Null when there is nothing to finish.
  Future<PortionAdded?> _finishAdd(BookmarkClip b) async {
    final q = await addedFrom(b);
    if (q == null) return null;
    await player.markQueued(b.uuid);
    return PortionAdded(
      bookmark: BookmarkMove.unchanged,
      quote: q,
      alreadyThere: true,
    );
  }

  static const _note = 'From an audiobook bookmark';

  /// The tag every quote made from a bookmark wears.
  static const bookmarkTag = 'bookmark';

  /// Moves the Audiobookshelf bookmark made at the press to [to]. The new one is made first and the old one removed
  /// after, so a failure between the two leaves two bookmarks and never none. A move that cannot be done now is kept
  /// and tried again by [retryMoves]; the reader is not made to wait for it.
  Future<BookmarkMove> _moveBookmark(
    BookmarkClip b,
    double to,
    double end,
    String words,
  ) async {
    final from = b.position.floor();
    final target = to.floor();
    if (from == target) return BookmarkMove.unchanged;
    final pending = PendingMove(
      uuid: b.uuid,
      itemId: b.itemId,
      from: from,
      to: target,
      end: end,
      title: bookmarkTitle(words),
      at: _clock(),
    );
    await moves?.add(pending);
    // A press still in the send queue has no bookmark to move yet; it is moved once it has been sent.
    if (!b.absSynced) return BookmarkMove.notSent;
    final client = absClient?.call();
    if (client == null) return BookmarkMove.noClient;
    return await _attempt(pending, client)
        ? BookmarkMove.moved
        : BookmarkMove.failed;
  }

  /// The two steps, in order, remembering how far they got. False when either failed.
  Future<bool> _attempt(PendingMove m, AbsClient client) async {
    try {
      var cur = m;
      if (!m.created) {
        await client.createBookmark(m.itemId, time: m.to, title: m.title);
        cur = m.madeNew();
        await moves?.add(cur);
      }
      await client.deleteBookmark(cur.itemId, cur.from);
      await moves?.remove(cur.uuid);
      return true;
    } on Object {
      return false;
    }
  }

  /// Tries the moves that did not finish again. Quiet: nothing here is shown or waited for. A move whose press is
  /// still waiting to be sent to Audiobookshelf stays; one whose bookmark row is gone is dropped. Stops at the first
  /// failure, because the next would meet the same trouble. Returns how many were done.
  Future<int> retryMoves() async {
    final queue = moves;
    if (queue == null || queue.load().isEmpty) return 0;
    final client = absClient?.call();
    if (client == null) return 0;
    await player.refreshBookmarks();
    final rows = {for (final b in player.bookmarks) b.uuid: b};
    var done = 0;
    for (final m in queue.load()) {
      final row = rows[m.uuid];
      if (row == null) {
        // an empty list may only mean the native side did not answer: nothing is dropped on that
        if (rows.isNotEmpty) await queue.remove(m.uuid);
        continue;
      }
      if (!row.absSynced) continue;
      if (!await _attempt(m, client)) break;
      await player.setPortion(m.uuid, m.to.toDouble(), m.end, moved: true);
      done++;
    }
    return done;
  }
}

/// What happened to the Audiobookshelf bookmark when a portion was added.
enum BookmarkMove {
  /// Now at the portion's start.
  moved,

  /// The portion starts in the same second as the press.
  unchanged,

  /// The press was still waiting to be sent to Audiobookshelf, so there was nothing to move.
  notSent,

  /// No Audiobookshelf sign-in on this phone.
  noClient,

  /// Audiobookshelf could not be reached or refused; the bookmark stayed where it was pressed.
  failed,
}

class PortionAdded {
  const PortionAdded({
    required this.bookmark,
    required this.quote,
    this.alreadyThere = false,
  });

  final BookmarkMove bookmark;

  /// The quote that was added.
  final Quote quote;

  /// The quote had been added before, so none was made now.
  final bool alreadyThere;
}

/// The clip's book is not a work in the library, so there is nowhere to put the quote.
class NoWorkForBookmark implements Exception {
  const NoWorkForBookmark();

  @override
  String toString() => 'NoWorkForBookmark';
}
