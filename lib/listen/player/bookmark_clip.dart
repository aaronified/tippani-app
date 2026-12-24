/// An audiobook bookmark as the native side keeps it: the moment, its clip, and how far its words have got.
library;

/// pending (a row, no clip yet) -> clipped -> transcribed -> queued (added to the annotations, or sent to Pending imports
/// before ADR-0113). Only queued is added. The phone's `titled` is a transcribed row whose words have also reached its
/// Audiobookshelf bookmark, so it is read as transcribed (ADR-0113).
enum BookmarkStage { pending, clipped, transcribed, queued }

/// One word of a clip with the seconds it starts and ends, counted from the start of the clip.
class ClipWord {
  const ClipWord(
    this.text,
    this.start,
    this.end, {
    this.estimated = false,
    this.speaker,
  });

  final String text;
  final double start, end;

  /// True when the engine gave no time for this word and it was worked out from the sentence's; false when the engine
  /// measured it.
  final bool estimated;

  /// The voice that says it ("S1", "S2"), or null when the voices were not told apart.
  final String? speaker;
}

/// One sentence of a clip with the seconds it starts and ends, counted from the start of the clip.
class ClipSentence {
  const ClipSentence(
    this.text,
    this.start,
    this.end, {
    this.words = const [],
    this.speaker,
    this.cutStart = false,
    this.cutEnd = false,
  });

  final String text;
  final double start, end;

  /// The sentence's words with their times; empty on a row transcribed before words were kept.
  final List<ClipWord> words;

  /// The voice that says most of it ("S1", "S2"), or null when the voices were not told apart.
  final String? speaker;

  /// The clip began in the middle of this sentence, or ended before it did.
  final bool cutStart, cutEnd;
}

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
    this.clipStart,
    this.clipSeconds,
    this.sentences = const [],
    this.speakerNames = const {},
    this.portionStart,
    this.portionEnd,
  });

  final String uuid, itemId, bookTitle, author, isbn, asin, language;

  /// Seconds into the whole book, with the fraction.
  final double position;
  final String chapterTitle, transcript;
  final DateTime? createdAt;
  final BookmarkStage stage;
  final bool hasClip, absSynced;
  final String? transcribeError;

  /// Seconds in the whole book where the clip starts and how long it is; null on a row made before the portion
  /// screen, which cannot have a portion chosen.
  final double? clipStart, clipSeconds;

  /// The sentences of the whole clip with their times; empty when the engine gave none.
  final List<ClipSentence> sentences;

  /// The names the reader gave the clip's voices, by speaker id ("S1"). The engine never names anyone.
  final Map<String, String> speakerNames;

  /// What to call [speaker]: the name the reader gave, else the id itself; null for no speaker.
  String? speakerLabel(String? speaker) {
    if (speaker == null || speaker.isEmpty) return null;
    final name = speakerNames[speaker]?.trim() ?? '';
    return name.isEmpty ? speaker : name;
  }

  /// The clip's voices in the order they first speak; empty when the voices were not told apart.
  List<String> get speakers => [
    ...{
      for (final s in sentences) ...[
        ?s.speaker,
        for (final w in s.words) ?w.speaker,
      ],
    },
  ];

  /// The portion the reader chose, in seconds in the whole book; null until they have.
  final double? portionStart, portionEnd;

  /// Whether the portion screen can work on this row: it knows where its clip lies. A clip with no words still opens, so
  /// the reader can type them (ADR-0055).
  bool get canChoosePortion => clipStart != null && (clipSeconds ?? 0) > 0;

  /// Whether [seconds] in the book is within what this bookmark stands for: the portion chosen, else the clip taken around
  /// the press, else the second pressed. The player's mark is lit for all of it (the same rule the engine applies).
  bool covers(double seconds) {
    final double from, to;
    if (portionStart != null && portionEnd != null) {
      from = portionStart!;
      to = portionEnd!;
    } else if (clipStart != null && clipSeconds != null) {
      from = clipStart!;
      to = clipStart! + clipSeconds!;
    } else {
      from = position.floorToDouble();
      to = from + 1;
    }
    return seconds >= from && seconds < to;
  }

  /// Whether the audio time [start] in the book [itemId] lies in this clip: how a quote made from a bookmark is found
  /// again (ADR-0113). It is the whole clip and not the portion, so tuning moves the portion without losing the link.
  bool holdsAudio(String itemId, double start) {
    final from = clipStart, len = clipSeconds;
    if (itemId != this.itemId || from == null || len == null) return false;
    return start >= from - 0.5 && start <= from + len + 0.5;
  }

  bool get waitingForWords =>
      stage == BookmarkStage.pending || stage == BookmarkStage.clipped;
  bool get hasWords => transcript.trim().isNotEmpty;

  static String _s(Object? v) => v == null ? '' : '$v';
  static double? _n(Object? v) => v is num ? v.toDouble() : null;
  static String? _id(Object? v) => v is String && v.isNotEmpty ? v : null;

  static List<ClipWord> _words(Object? raw) => [
    if (raw is List)
      for (final w in raw)
        if (w is Map && w['start'] is num && w['end'] is num)
          ClipWord(
            _s(w['text']),
            (w['start'] as num).toDouble(),
            (w['end'] as num).toDouble(),
            estimated: w['estimated'] == true,
            speaker: _id(w['speaker']),
          ),
  ];

  /// The row's stage. Words typed by hand do not move a row on natively, and a row that has words is not waiting for
  /// them, whoever wrote them: it reads as ready. That is how the phone's `titled` is read, too: it has words.
  static BookmarkStage _stage(String state, String transcript) =>
      switch (state) {
        'transcribed' => BookmarkStage.transcribed,
        'queued' => BookmarkStage.queued,
        _ when transcript.trim().isNotEmpty => BookmarkStage.transcribed,
        'clipped' => BookmarkStage.clipped,
        _ => BookmarkStage.pending,
      };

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
      stage: _stage(_s(raw['state']), _s(raw['transcript'])),
      transcript: _s(raw['transcript']),
      hasClip: raw['hasClip'] == true,
      transcribeError: err.isEmpty ? null : err,
      absSynced: raw['absSynced'] == true,
      clipStart: _n(raw['clipStartSeconds']),
      clipSeconds: _n(raw['clipSeconds']),
      sentences: [
        if (raw['sentences'] is List)
          for (final m in raw['sentences'] as List)
            if (m is Map && m['start'] is num && m['end'] is num)
              ClipSentence(
                _s(m['text']),
                (m['start'] as num).toDouble(),
                (m['end'] as num).toDouble(),
                words: _words(m['words']),
                speaker: _id(m['speaker']),
                cutStart: m['cutStart'] == true,
                cutEnd: m['cutEnd'] == true,
              ),
      ],
      speakerNames: {
        if (raw['speakerNames'] is Map)
          for (final e in (raw['speakerNames'] as Map).entries)
            if (e.key is String && e.value is String)
              e.key as String: e.value as String,
      },
      portionStart: _n(raw['portionStart']),
      portionEnd: _n(raw['portionEnd']),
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
