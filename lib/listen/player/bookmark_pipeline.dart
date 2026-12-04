import '../../api/capabilities.dart';
import '../../imports/import_service.dart';
import '../../imports/quote_markdown.dart';
import '../abs/abs_client.dart';
import '../portion/portion.dart';
import '../portion/quote_audio.dart';
import '../portion/quote_audio_waiting.dart';
import 'bookmark_clip.dart';
import 'bookmark_moves.dart';
import 'listen_controller.dart';

/// The step of the bookmark pipeline that Dart owns: a clip that has its words becomes one quote on its book, in
/// the Pending imports queue, where it waits to be approved.
///
/// The quote goes as one small Markdown file named after the bookmark (`bookmark-<uuid>.md`), so the queue shows
/// it as its own batch, and a retry after a lost answer finds the batch and sends nothing twice. The file names
/// the book the way the library does (the work's own title, author and ISBN), so the server joins the quote to the
/// book already there rather than making another.
class BookmarkPipeline {
  BookmarkPipeline({
    required this.player,
    required this.imports,
    this.workOf,
    this.absClient,
    this.capabilities,
    this.waiting,
    this.moves,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final ListenController player;
  final ImportService imports;

  /// The library's own title and author for a source item (the mirrored work), or null when there is none.
  final Future<({String title, String author})?> Function(String itemId)?
  workOf;

  /// The Audiobookshelf client the phone uses (the gateway one when there is one), for moving a bookmark.
  final AbsClient? Function()? absClient;

  /// What the paired Tippani server says it can do; null when it is not known.
  final Capabilities? Function()? capabilities;

  /// Keeps the audio time of a sent quote until the reader approves it and the quote comes back with the sync
  /// (ADR-0057). Null where there is nowhere to keep it (a test).
  final QuoteAudioWaiting? waiting;

  /// Keeps an Audiobookshelf move that did not finish, to be tried again. Null where there is nowhere to keep it.
  final BookmarkMoveQueue? moves;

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

  /// The file for one bookmark.
  static String markdownFor(BookmarkClip b, {String? title, String? author}) =>
      bookQuoteMarkdown(
        title: (title ?? b.bookTitle),
        author: (author ?? b.author),
        language: b.language,
        isbn: b.isbn,
        text: b.transcript,
        chapter: b.chapterTitle,
        location: b.chapterTitle.isEmpty
            ? where(b.position)
            : '${where(b.position)} · ${b.chapterTitle}',
        note: 'From an audiobook bookmark',
        tags: const ['bookmark'],
        notedAt: b.createdAt,
      );

  /// The file for one bookmark with a chosen [portion]. The words are [words] (the selected sentences, or the whole
  /// clip's when the engine gave no times). The quote is filed under the chapter where the portion starts; the end
  /// chapter, when it is another one, is named in the location so nothing is hidden. This is the text every server
  /// reads; the numeric audio fields go beside it only where the server has them ([QuoteAudio]).
  static String markdownForPortion(
    BookmarkClip b, {
    required Portion portion,
    required List<BookChapter> chapters,
    required String words,
    String? title,
    String? author,
  }) {
    final f = filingOf(portion, chapters);
    final chapter = f.start?.label ?? b.chapterTitle;
    final parts = [
      portionRange(portion, where),
      if (chapter.isNotEmpty) chapter,
      if (f.end != null) 'ends in ${f.end!.label}',
    ];
    return bookQuoteMarkdown(
      title: title ?? b.bookTitle,
      author: author ?? b.author,
      language: b.language,
      isbn: b.isbn,
      text: words,
      chapter: chapter,
      location: parts.join(' · '),
      note: 'From an audiobook bookmark',
      tags: const ['bookmark'],
      notedAt: b.createdAt,
    );
  }

  /// The title an Audiobookshelf bookmark gets from its words: the first 60 characters, cut at a space.
  static String bookmarkTitle(String words) {
    final t = words.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).join(' ');
    if (t.length <= 60) return t;
    final cut = t.lastIndexOf(' ', 60);
    final end = cut >= 30 ? cut : 60;
    return '${t.substring(0, end).replaceAll(RegExp(r'[,;:\- ]+$'), '')}…';
  }

  /// Sends the quote for [b] with the chosen [portion], then moves the Audiobookshelf bookmark to the portion's start
  /// (ADR-0049, answer 2: always). The quote goes first and never waits on the bookmark: if the move fails the quote
  /// is still in Pending imports and [PortionSent.bookmark] says what happened.
  Future<PortionSent> sendPortion(
    BookmarkClip b,
    Portion portion, {
    required List<BookChapter> chapters,
  }) async {
    final words = wordsIn(portion, sentencesOf(b)) ?? b.transcript;
    final mine = await workOf?.call(b.itemId);
    final title = mine?.title ?? b.bookTitle;
    if (title.trim().isEmpty) {
      throw ArgumentError.value(b.itemId, 'bookTitle', 'a book needs a title');
    }
    final md = markdownForPortion(
      b,
      portion: portion,
      chapters: chapters,
      words: words,
      title: title,
      author: mine?.author,
    );
    await imports.queueOnce('bookmark-${b.uuid}.md', md);
    // the server's queue carries no audio time: the phone keeps it for the quote the approval makes
    await waiting?.add(
      WaitingAudio.of(
        title: title,
        author: mine?.author ?? b.author,
        text: words,
        audio: QuoteAudio.of(portion, chapters, b.itemId),
        at: _clock(),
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
    final caps = capabilities?.call();
    return PortionSent(
      bookmark: move,
      audio: serverHasQuoteAudio(caps)
          ? QuoteAudio.of(portion, chapters, b.itemId)
          : null,
    );
  }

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

  /// Sends every bookmark that has its words and has not been sent. Returns how many went. A failure leaves that
  /// bookmark as it was (its words are kept) and stops, because the next one would meet the same trouble; the
  /// next opening of the queue tries again.
  Future<int> sendTranscribed() async {
    try {
      await retryMoves();
    } on Object {
      // a failed retry is tried again at the next run and never holds the quotes back
    }
    var sent = 0;
    for (final b in player.bookmarks) {
      if (b.stage != BookmarkStage.transcribed || !b.hasWords) continue;
      // a clip that knows where it lies is sent from its own screen, with the portion the reader chose
      if (b.canChoosePortion) continue;
      final mine = await workOf?.call(b.itemId);
      final title = mine?.title ?? b.bookTitle;
      if (title.trim().isEmpty) continue;
      final md = markdownFor(b, title: title, author: mine?.author);
      await imports.queueOnce('bookmark-${b.uuid}.md', md);
      // no chosen portion: the press is where the quote starts
      await waiting?.add(
        WaitingAudio.of(
          title: title,
          author: mine?.author ?? b.author,
          text: b.transcript,
          audio: QuoteAudio(start: b.position, itemId: b.itemId),
          at: _clock(),
        ),
      );
      // queueOnce answers false when the batch was already waiting: either way it is in the queue now
      await player.markQueued(b.uuid);
      sent++;
    }
    return sent;
  }
}

/// What happened to the Audiobookshelf bookmark when a portion was sent.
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

class PortionSent {
  const PortionSent({required this.bookmark, this.audio});

  final BookmarkMove bookmark;

  /// The numeric audio fields for the quote; null on a server that does not store them.
  final QuoteAudio? audio;
}
