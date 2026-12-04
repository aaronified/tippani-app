/// The quote's audio time as the server stores it (the server's quote-audio-time capability; app ADR-0055).
///
/// On an annotation, in the create or update body and in what the server reads back:
///
///     "audio": {"start": 3723.5, "end": 3790.25, "item_id": "li_abc",
///               "chapter": {"index": 4, "title": "Chapter 5"},
///               "end_chapter": {"index": 5, "title": "Chapter 6"}}
///
/// Only `start` is required, `end_chapter` is there only when it differs from `chapter`, a missing or null `audio`
/// leaves what the server holds, and `{"clear": true}` removes it. A server without the capability ignores the key, so
/// the app falls back to the text-only chapter and location it has always sent.
library;

import 'dart:convert';

import '../../api/capabilities.dart';
import 'portion.dart';

/// The server's capability name for the numeric audio fields.
const quoteAudioFeature = 'quote-audio-time';

/// Whether the paired server stores the audio fields.
bool serverHasQuoteAudio(Capabilities? capabilities) =>
    capabilities?.has(quoteAudioFeature) ?? false;

class AudioChapterRef {
  const AudioChapterRef(this.index, this.title);

  /// Counts from 0: "Chapter 5" is index 4.
  final int index;
  final String title;

  Map<String, Object?> toJson() => {'index': index, 'title': title};

  static AudioChapterRef? fromJson(Object? j) {
    if (j is! Map || j['index'] is! num) return null;
    return AudioChapterRef((j['index'] as num).toInt(), '${j['title'] ?? ''}');
  }

  @override
  bool operator ==(Object other) =>
      other is AudioChapterRef && other.index == index && other.title == title;

  @override
  int get hashCode => Object.hash(index, title);
}

class QuoteAudio {
  const QuoteAudio({
    required this.start,
    this.end,
    this.itemId = '',
    this.chapter,
    this.endChapter,
  });

  /// Seconds in the whole book where the portion starts.
  final double start;
  final double? end;

  /// The Audiobookshelf item, so "Play from here" knows which book.
  final String itemId;
  final AudioChapterRef? chapter, endChapter;

  /// The audio of [p] in the book [itemId]: the start chapter, and the end chapter only when it is another one.
  factory QuoteAudio.of(Portion p, List<BookChapter> chapters, String itemId) {
    final f = filingOf(p, chapters);
    return QuoteAudio(
      start: p.start,
      end: p.end,
      itemId: itemId,
      chapter: f.start == null
          ? null
          : AudioChapterRef(f.start!.index, f.start!.title),
      endChapter: f.end == null
          ? null
          : AudioChapterRef(f.end!.index, f.end!.title),
    );
  }

  /// The `audio` value for a create or update body.
  Map<String, Object?> toJson() => {
    'start': start,
    'end': ?end,
    if (itemId.isNotEmpty) 'item_id': itemId,
    if (chapter != null) 'chapter': chapter!.toJson(),
    if (endChapter != null && endChapter != chapter)
      'end_chapter': endChapter!.toJson(),
  };

  /// The text the phone's database keeps in the quote's `audio` column; '' for none.
  static String encode(QuoteAudio? a) =>
      a == null ? '' : jsonEncode(a.toJson());

  /// Reads [encode]'s text back; null for '' or anything that is not an audio object.
  static QuoteAudio? decode(Object? stored) {
    if (stored is! String || stored.isEmpty) return null;
    try {
      return fromJson(jsonDecode(stored));
    } on FormatException {
      return null;
    }
  }

  @override
  bool operator ==(Object other) =>
      other is QuoteAudio &&
      other.start == start &&
      other.end == end &&
      other.itemId == itemId &&
      other.chapter == chapter &&
      other.endChapter == endChapter;

  @override
  int get hashCode => Object.hash(start, end, itemId, chapter, endChapter);

  /// What to send to take the audio off a quote.
  static Map<String, Object?> clearJson() => {'clear': true};

  /// Reads what the server sent; null for a missing value, a non-map or one with no numeric `start`.
  static QuoteAudio? fromJson(Object? j) {
    if (j is! Map || j['start'] is! num) return null;
    return QuoteAudio(
      start: (j['start'] as num).toDouble(),
      end: j['end'] is num ? (j['end'] as num).toDouble() : null,
      itemId: j['item_id'] is String ? j['item_id'] as String : '',
      chapter: AudioChapterRef.fromJson(j['chapter']),
      endChapter: AudioChapterRef.fromJson(j['end_chapter']),
    );
  }

  /// A body for a server that may or may not know the audio fields: the key is added only when it does.
  static Map<String, Object?> withAudio(
    Map<String, Object?> body,
    QuoteAudio? audio,
    Capabilities? capabilities,
  ) => {
    ...body,
    if (audio != null && serverHasQuoteAudio(capabilities))
      'audio': audio.toJson(),
  };
}
