import '../abs/abs_client.dart';
import '../listen_kit.dart';
import '../portion/quote_audio.dart';

/// How "Play from here" ended for a quote that holds where in the audiobook it was said (ADR-0057).
enum PlayFromHereResult {
  /// The book was started at the quote's time.
  started,

  /// There is no Audiobookshelf sign-in on this phone and the book is not kept on it.
  notConnected,

  /// Audiobookshelf says it does not have the book any more and it is not kept on this phone.
  gone,

  /// Audiobookshelf could not be reached and the book is not kept on this phone.
  unreachable,
}

/// Whether a quote can offer "Play from here": it has a time and the book it was measured in.
bool canPlayFromHere(QuoteAudio? audio) =>
    audio != null && audio.itemId.isNotEmpty && audio.start >= 0;

/// Starts the book of [audio] at [audio]'s start, through the same player call every other screen uses.
///
/// The book's title, author and cover are asked of Audiobookshelf first, which also tells whether the book is still
/// there. A book kept on the phone plays whatever the answer, because it needs no server. Nothing is started when the
/// book cannot be played, and the result says why so the screen can say it in words.
Future<PlayFromHereResult> playFromHere(
  ListenKit kit,
  QuoteAudio audio, {
  required String title,
  required String author,
}) async {
  if (!canPlayFromHere(audio)) return PlayFromHereResult.gone;
  final kept = kit.player.downloadOf(audio.itemId)?.isDone ?? false;
  final client = kit.abs.client();
  var shownTitle = title;
  var shownAuthor = author;
  String? cover;
  PlayFromHereResult? why;
  if (client == null) {
    why = PlayFromHereResult.notConnected;
  } else {
    try {
      final book = (await client.book(audio.itemId)).book;
      if (book.title.isNotEmpty) shownTitle = book.title;
      if (book.author.isNotEmpty) shownAuthor = book.author;
      cover = client
          .coverUri(book.id, width: 600, stamp: book.updatedAt)
          .toString();
    } on AbsException catch (e) {
      why = e.failure == AbsFailure.notFound
          ? PlayFromHereResult.gone
          : e.failure == AbsFailure.unauthorised
          ? PlayFromHereResult.notConnected
          : PlayFromHereResult.unreachable;
    }
  }
  if (why != null && !kept) return why;
  await kit.player.play(
    itemId: audio.itemId,
    title: shownTitle,
    author: shownAuthor,
    coverUrl: cover,
    startSeconds: audio.start,
  );
  return PlayFromHereResult.started;
}
