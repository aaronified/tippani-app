/// An audiobook bookmark as the native side keeps it: the moment, its clip, and how far its words have got.
library;

/// pending (a row, no clip yet) -> clipped -> transcribed -> queued (sent to Pending imports) -> titled (the
/// Audiobookshelf bookmark carries an excerpt).
enum BookmarkStage { pending, clipped, transcribed, queued, titled }

class BookmarkClip {
  const BookmarkClip({
    required this.uuid,
    required this.itemId,
    this.bookTitle = '',
    this.author = '',
    this.isbn = '',
    this.asin = '',
    this.language = '',
    this.position = 0,
    this.chapterTitle = '',
    this.createdAt,
    this.stage = BookmarkStage.pending,
    this.transcript = '',
    this.hasClip = false,
    this.transcribeError,
    this.absSynced = false,
  });

  final String uuid, itemId, bookTitle, author, isbn, asin, language;

  /// Seconds into the whole book, with the fraction.
  final double position;
  final String chapterTitle, transcript;
  final DateTime? createdAt;
  final BookmarkStage stage;
  final bool hasClip, absSynced;
  final String? transcribeError;

  bool get waitingForWords =>
      stage == BookmarkStage.pending || stage == BookmarkStage.clipped;
  bool get hasWords => transcript.trim().isNotEmpty;

  static String _s(Object? v) => v == null ? '' : '$v';

  static BookmarkClip? fromMap(Object? raw) {
    if (raw is! Map) return null;
    final id = _s(raw['uuid']);
    if (id.isEmpty) return null;
    final at = raw['createdAt'];
    final err = _s(raw['transcribeError']);
    return BookmarkClip(
      uuid: id,
      itemId: _s(raw['itemId']),
      bookTitle: _s(raw['bookTitle']),
      author: _s(raw['author']),
      isbn: _s(raw['isbn']),
      asin: _s(raw['asin']),
      language: _s(raw['language']),
      position: raw['positionSeconds'] is num
          ? (raw['positionSeconds'] as num).toDouble()
          : 0,
      chapterTitle: _s(raw['chapterTitle']),
      createdAt: at is num
          ? DateTime.fromMillisecondsSinceEpoch(at.toInt())
          : null,
      stage: switch (_s(raw['state'])) {
        'clipped' => BookmarkStage.clipped,
        'transcribed' => BookmarkStage.transcribed,
        'queued' => BookmarkStage.queued,
        'titled' => BookmarkStage.titled,
        _ => BookmarkStage.pending,
      },
      transcript: _s(raw['transcript']),
      hasClip: raw['hasClip'] == true,
      transcribeError: err.isEmpty ? null : err,
      absSynced: raw['absSynced'] == true,
    );
  }

  static List<BookmarkClip> listFrom(Object? raw) => [
    if (raw is List)
      for (final m in raw) ?fromMap(m),
  ];
}

/// What `transcribePending` answered.
class TranscribeOutcome {
  const TranscribeOutcome({this.done = 0, this.left = 0, this.refused});

  final int done, left;

  /// Why nothing (more) ran: `battery`, `playing`, `thermal`, `no_engine`, or null.
  final String? refused;

  static TranscribeOutcome fromMap(Object? raw) {
    if (raw is! Map) return const TranscribeOutcome();
    final r = raw['refused'];
    return TranscribeOutcome(
      done: raw['done'] is num ? (raw['done'] as num).toInt() : 0,
      left: raw['left'] is num ? (raw['left'] as num).toInt() : 0,
      refused: r is String && r.isNotEmpty ? r : null,
    );
  }
}
