/// What the native player says it is doing. One snapshot, replaced whole on every change.
library;

class PlayerChapter {
  const PlayerChapter({
    required this.title,
    required this.start,
    required this.end,
  });

  final String title;

  /// Seconds from the start of the whole book.
  final double start, end;

  double get length => end - start;
}

enum PlayerError { unauthorised, network, server, other }

class PlayerState {
  const PlayerState({
    required this.itemId,
    this.title = '',
    this.author = '',
    this.coverUrl = '',
    this.playing = false,
    this.buffering = false,
    this.position = 0,
    this.duration = 0,
    this.chapterIndex = -1,
    this.chapters = const [],
    this.speed = 1,
    this.sleepRemaining,
    this.sleepEndOfChapter = false,
    this.syncFailed = false,
    this.playMethod = 'direct',
    this.error,
    this.bookmarkedNow = false,
    this.receivedAt,
  });

  final String itemId, title, author, coverUrl, playMethod;
  final bool playing, buffering, sleepEndOfChapter, syncFailed, bookmarkedNow;

  /// Seconds in the whole book, as of [receivedAt].
  final double position, duration, speed;
  final int chapterIndex;
  final List<PlayerChapter> chapters;

  /// Seconds left on the sleep timer, or null when none runs.
  final int? sleepRemaining;
  final PlayerError? error;
  final DateTime? receivedAt;

  bool get hasChapters => chapters.isNotEmpty;
  PlayerChapter? get chapter =>
      chapterIndex >= 0 && chapterIndex < chapters.length
      ? chapters[chapterIndex]
      : null;

  /// The position now, moved on from the snapshot while it plays, so a bar moves smoothly between reports.
  double positionAt(DateTime now) {
    final at = receivedAt;
    if (!playing || at == null) return position;
    final moved = now.difference(at).inMilliseconds / 1000 * speed;
    final p = position + moved;
    return duration > 0 && p > duration ? duration : p;
  }

  PlayerState stamped(DateTime now) => PlayerState(
    itemId: itemId,
    title: title,
    author: author,
    coverUrl: coverUrl,
    playing: playing,
    buffering: buffering,
    position: position,
    duration: duration,
    chapterIndex: chapterIndex,
    chapters: chapters,
    speed: speed,
    sleepRemaining: sleepRemaining,
    sleepEndOfChapter: sleepEndOfChapter,
    syncFailed: syncFailed,
    playMethod: playMethod,
    error: error,
    bookmarkedNow: bookmarkedNow,
    receivedAt: now,
  );

  static double _d(Object? v, [double or = 0]) => v is num ? v.toDouble() : or;
  static String _s(Object? v) => v == null ? '' : '$v';

  /// Reads a snapshot from the native side. Null for anything that is not one, or has no item.
  static PlayerState? fromMap(Object? raw) {
    if (raw is! Map) return null;
    final id = _s(raw['itemId']);
    if (id.isEmpty) return null;
    final chapters = <PlayerChapter>[
      if (raw['chapters'] is List)
        for (final c in raw['chapters'] as List)
          if (c is Map)
            PlayerChapter(
              title: _s(c['title']),
              start: _d(c['start']),
              end: _d(c['end']),
            ),
    ];
    final sleep = raw['sleepRemainingSeconds'];
    return PlayerState(
      itemId: id,
      title: _s(raw['title']),
      author: _s(raw['author']),
      coverUrl: _s(raw['coverUrl']),
      playing: raw['playing'] == true,
      buffering: raw['buffering'] == true,
      position: _d(raw['positionSeconds']),
      duration: _d(raw['durationSeconds']),
      chapterIndex: raw['chapterIndex'] is num
          ? (raw['chapterIndex'] as num).toInt()
          : -1,
      chapters: chapters,
      speed: _d(raw['speed'], 1) <= 0 ? 1 : _d(raw['speed'], 1),
      sleepRemaining: sleep is num ? sleep.toInt() : null,
      sleepEndOfChapter: raw['sleepEndOfChapter'] == true,
      syncFailed: raw['syncFailed'] == true,
      playMethod: _s(raw['playMethod']).isEmpty
          ? 'direct'
          : _s(raw['playMethod']),
      error: switch (_s(raw['error'])) {
        '' => null,
        'unauthorised' => PlayerError.unauthorised,
        'network' => PlayerError.network,
        'server' => PlayerError.server,
        _ => PlayerError.other,
      },
      bookmarkedNow: raw['bookmarkedNow'] == true,
    );
  }
}
