import '../../imports/import_service.dart';
import '../../imports/quote_markdown.dart';
import 'bookmark_clip.dart';
import 'listen_controller.dart';

/// The step of the bookmark pipeline that Dart owns: a clip that has its words becomes one quote on its book, in
/// the Pending imports queue, where it waits to be approved.
///
/// The quote goes as one small Markdown file named after the bookmark (`bookmark-<uuid>.md`), so the queue shows
/// it as its own batch, and a retry after a lost answer finds the batch and sends nothing twice. The file names
/// the book the way the library does (the work's own title, author and ISBN), so the server joins the quote to the
/// book already there rather than making another.
class BookmarkPipeline {
  BookmarkPipeline({required this.player, required this.imports, this.workOf});

  final ListenController player;
  final ImportService imports;

  /// The library's own title and author for a source item (the mirrored work), or null when there is none.
  final Future<({String title, String author})?> Function(String itemId)?
  workOf;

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

  /// Sends every bookmark that has its words and has not been sent. Returns how many went. A failure leaves that
  /// bookmark as it was (its words are kept) and stops, because the next one would meet the same trouble; the
  /// next opening of the queue tries again.
  Future<int> sendTranscribed() async {
    var sent = 0;
    for (final b in player.bookmarks) {
      if (b.stage != BookmarkStage.transcribed || !b.hasWords) continue;
      final mine = await workOf?.call(b.itemId);
      final title = mine?.title ?? b.bookTitle;
      if (title.trim().isEmpty) continue;
      final md = markdownFor(b, title: title, author: mine?.author);
      await imports.queueOnce('bookmark-${b.uuid}.md', md);
      // queueOnce answers false when the batch was already waiting: either way it is in the queue now
      await player.markQueued(b.uuid);
      sent++;
    }
    return sent;
  }
}
