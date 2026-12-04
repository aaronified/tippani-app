/// The audio time of bookmark quotes that are waiting in Pending imports (ADR-0057).
///
/// The server's import queue carries no audio time (its ADR-0943: "Staged imports carry no position"), so the
/// phone keeps it. When the reader approves the file, the server makes the quote and the next sync brings it down;
/// [QuoteAudioWaiting.match] then finds the entry by the book and the words, the quote gets its audio time here and
/// the sync sends it up. The words are kept only as a short key, never as text.
library;

import 'dart:convert';

import '../../settings/settings_store.dart';
import '../../sync/fingerprint.dart';
import 'quote_audio.dart';

class WaitingAudio {
  const WaitingAudio({
    required this.title,
    required this.author,
    required this.words,
    required this.audio,
    required this.queuedAt,
  });

  /// The library's own title and author of the book, as the quote's work will have them.
  final String title, author;

  /// [wordsKey] of the quote's words.
  final String words;
  final QuoteAudio audio;
  final DateTime queuedAt;

  factory WaitingAudio.of({
    required String title,
    required String author,
    required String text,
    required QuoteAudio audio,
    required DateTime at,
  }) => WaitingAudio(
    title: title,
    author: author,
    words: wordsKey(text),
    audio: audio,
    queuedAt: at,
  );

  Map<String, Object?> toJson() => {
    'title': title,
    'author': author,
    'words': words,
    'audio': audio.toJson(),
    'at': queuedAt.toUtc().toIso8601String(),
  };

  static WaitingAudio? fromJson(Object? j) {
    if (j is! Map) return null;
    final audio = QuoteAudio.fromJson(j['audio']);
    final at = j['at'] is String ? DateTime.tryParse(j['at'] as String) : null;
    if (audio == null || j['words'] is! String || at == null) return null;
    return WaitingAudio(
      title: '${j['title'] ?? ''}',
      author: '${j['author'] ?? ''}',
      words: j['words'] as String,
      audio: audio,
      queuedAt: at,
    );
  }

  /// Whether this is the entry for a quote with [text] in the work [workTitle] by [workCreator].
  bool isFor(String workTitle, String workCreator, String text) =>
      words == wordsKey(text) &&
      sameWork(title, author, workTitle, workCreator);
}

class QuoteAudioWaiting {
  QuoteAudioWaiting(this._store, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  static const key = 'bookmark.audio.waiting';

  /// An entry the reader never approved is forgotten after this long, and the list never holds more than [most].
  static const keepFor = Duration(days: 120);
  static const most = 300;

  final SettingsStore _store;
  final DateTime Function() _clock;

  List<WaitingAudio> load() {
    final raw = _store.read(key);
    if (raw == null || raw.isEmpty) return [];
    try {
      final now = _clock();
      return [
        for (final e in jsonDecode(raw) as List)
          if (WaitingAudio.fromJson(e) case final w?)
            if (now.difference(w.queuedAt) < keepFor) w,
      ];
    } on Object {
      return [];
    }
  }

  Future<void> _save(List<WaitingAudio> all) async {
    final kept = all.length > most ? all.sublist(all.length - most) : all;
    if (kept.isEmpty) {
      await _store.remove(key);
    } else {
      await _store.write(key, jsonEncode([for (final w in kept) w.toJson()]));
    }
  }

  /// Remembers [w]; one for the same book and words replaces the older one (the reader sent the portion again).
  Future<void> add(WaitingAudio w) async {
    final all = load()
      ..removeWhere(
        (o) =>
            o.words == w.words &&
            sameWork(o.title, o.author, w.title, w.author),
      );
    await _save([...all, w]);
  }

  /// Forgets [w] (its quote has its audio time now).
  Future<void> remove(WaitingAudio w) async {
    await _save(
      load()..removeWhere(
        (o) =>
            o.words == w.words &&
            sameWork(o.title, o.author, w.title, w.author),
      ),
    );
  }

  Future<void> clear() => _store.remove(key);
}
