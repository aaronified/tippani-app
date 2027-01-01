import '../listen/portion/quote_audio.dart';
import '../text/partial_date.dart';
import 'kind_fields.dart';
import 'work_rating.dart';

/// What kinds of work a quote can come from. A quote with no work is a standalone one (a proverb, a line
/// from a letter), which Tippani calls a quote and keeps on boards.
enum WorkKind { book, film, show, game, other }

WorkKind workKindOf(Object? name) {
  for (final k in WorkKind.values) {
    if (k.name == name) return k;
  }
  return WorkKind.other;
}

/// The colour categories a quote can wear. The names match Tippani's so a synced quote keeps its colour.
const quoteColors = ['yellow', 'green', 'blue', 'pink', 'orange', 'purple'];

/// A book, film, show or game the quotes come from.
class Work {
  const Work({
    required this.id,
    required this.kind,
    required this.title,
    required this.creator,
    required this.year,
    required this.language,
    required this.createdAt,
    required this.updatedAt,
    this.serverId,
    this.syncedHash,
    this.cover = '',
    this.details = const WorkDetails(),
    this.yearCirca = false,
    this.monthDay = '',
    this.monthDayMine = false,
  });

  final int id;
  final WorkKind kind;
  final String title;

  /// The author of a book, the director of a film, the studio of a game: whoever the reader would name.
  final String creator;
  final int? year;

  /// That the year is a guess ("c. 300 BCE"): the server's `published_circa` / `release_circa`. Only said of a year that
  /// is there.
  final bool yearCirca;

  /// The month and day beside [year], "", "MM" or "MM-DD": the server's `published_md` / `release_md` (ADR-0158). Only
  /// said of a year that is there.
  final String monthDay;

  /// The reader set or cleared [monthDay], so no lookup fills or replaces it (the server's own mark).
  final bool monthDayMine;
  final String language;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// This work's id on the paired Tippani server, once it has been pushed there.
  final int? serverId;

  /// A fingerprint of what the phone and the server last agreed this work said (see `sync/fingerprint.dart`).
  /// Null until they have agreed once.
  final String? syncedHash;

  /// The name of this work's cover (or poster) file on the server, or '' when it has none. Read-only metadata:
  /// it is not part of what syncs, so a cover change is never a conflict.
  final String cover;

  /// What the server knows about the work beyond the few fields that sync: a description, genres, publisher,
  /// pages, ISBN, series and its cast. Read-only metadata fetched when the work's page is opened and kept for
  /// when the server is out of reach.
  final WorkDetails details;

  Work withDetails(WorkDetails d) => Work(
    id: id,
    kind: kind,
    title: title,
    creator: creator,
    year: year,
    yearCirca: yearCirca,
    monthDay: monthDay,
    monthDayMine: monthDayMine,
    language: language,
    createdAt: createdAt,
    updatedAt: updatedAt,
    serverId: serverId,
    syncedHash: syncedHash,
    cover: cover,
    details: d,
  );

  /// This work as a catalogue is to be asked about it: other words and year to search by, nothing of them saved.
  Work askingAs({
    required String title,
    required String creator,
    required String isbn,
    required int? year,
  }) => Work(
    id: id,
    kind: kind,
    title: title,
    creator: creator,
    year: year,
    yearCirca: yearCirca,
    monthDay: monthDay,
    monthDayMine: monthDayMine,
    language: language,
    createdAt: createdAt,
    updatedAt: updatedAt,
    serverId: serverId,
    syncedHash: syncedHash,
    cover: cover,
    details: details.copyWith(isbn: isbn),
  );

  Work withCover(String name) => Work(
    id: id,
    kind: kind,
    title: title,
    creator: creator,
    year: year,
    yearCirca: yearCirca,
    monthDay: monthDay,
    monthDayMine: monthDayMine,
    language: language,
    createdAt: createdAt,
    updatedAt: updatedAt,
    serverId: serverId,
    syncedHash: syncedHash,
    cover: name,
    details: details,
  );

  Work withServerId(int? id) => Work(
    id: this.id,
    kind: kind,
    title: title,
    creator: creator,
    year: year,
    yearCirca: yearCirca,
    monthDay: monthDay,
    monthDayMine: monthDayMine,
    language: language,
    createdAt: createdAt,
    updatedAt: updatedAt,
    serverId: id,
    syncedHash: syncedHash,
    cover: cover,
    details: details,
  );

  Work withSyncedHash(String? hash) => Work(
    id: id,
    kind: kind,
    title: title,
    creator: creator,
    year: year,
    yearCirca: yearCirca,
    monthDay: monthDay,
    monthDayMine: monthDayMine,
    language: language,
    createdAt: createdAt,
    updatedAt: updatedAt,
    serverId: serverId,
    syncedHash: hash,
    cover: cover,
    details: details,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'kind': kind.name,
    'title': title,
    'creator': creator,
    'year': year,
    'year_circa': yearCirca,
    'month_day': monthDay,
    'month_day_mine': monthDayMine,
    'language': language,
    'created_at': createdAt.toUtc().toIso8601String(),
    'updated_at': updatedAt.toUtc().toIso8601String(),
    'server_id': serverId,
    'synced_hash': syncedHash,
    'cover': cover,
    'details': details.toJson(),
  };
}

/// One field of a work that the server's Grimmory holds only in a nearest form (`grimmory_limited` on a book): [field] is
/// Tippani's own name for it (title, subtitle, publisher, description, series, series_index, isbn, pages, genres,
/// published_year) and [why] is range, length, circa, precision or server, or a word this app does not know yet. Read
/// only: it is drawn as a dot and never sent back, so it is no part of what syncs.
class GrimmoryLimit {
  const GrimmoryLimit(this.field, this.why);
  final String field;
  final String why;

  @override
  bool operator ==(Object other) =>
      other is GrimmoryLimit && other.field == field && other.why == why;
  @override
  int get hashCode => Object.hash(field, why);

  /// The list in a server answer, or null when it carries none (an older server, which leaves what is held as it is).
  static List<GrimmoryLimit>? readAll(Object? raw) {
    if (raw is! List) return null;
    return [
      for (final x in raw)
        if (x is Map &&
            x['field'] is String &&
            (x['field'] as String).isNotEmpty)
          GrimmoryLimit(x['field'] as String, '${x['why'] ?? ''}'),
    ];
  }
}

/// A character in a work, and the actor who plays them (empty for a book).
class CastMember {
  const CastMember({
    this.id = 0,
    required this.character,
    this.actor = '',
    this.characterImage = '',
    this.actorImage = '',
    this.characterImageUrl = '',
    this.actorImageUrl = '',
  });

  /// The server's id for this row (0 where it is not known), which an edit or a removal names.
  final int id;
  final String character;
  final String actor;

  /// The files of the character's picture in this work (or the record's own) and of the actor's portrait, as the
  /// server names them; '' for none.
  final String characterImage;
  final String actorImage;

  /// Where a picture was found by this phone's own lookup; '' for a row the server gave. It is what tells the two
  /// apart when the server's list comes back without the picture (ADR-0157).
  final String characterImageUrl;
  final String actorImageUrl;

  CastMember copyWith({
    String? characterImage,
    String? actorImage,
    String? characterImageUrl,
    String? actorImageUrl,
  }) => CastMember(
    id: id,
    character: character,
    actor: actor,
    characterImage: characterImage ?? this.characterImage,
    actorImage: actorImage ?? this.actorImage,
    characterImageUrl: characterImageUrl ?? this.characterImageUrl,
    actorImageUrl: actorImageUrl ?? this.actorImageUrl,
  );

  Map<String, Object?> toJson() => {
    if (id > 0) 'id': id,
    'character': character,
    'actor': actor,
    if (characterImage.isNotEmpty) 'character_image': characterImage,
    if (actorImage.isNotEmpty) 'actor_image': actorImage,
    if (characterImageUrl.isNotEmpty)
      'found_character_image': characterImageUrl,
    if (actorImageUrl.isNotEmpty) 'found_actor_image': actorImageUrl,
  };

  static CastMember? fromJson(Object? j) {
    if (j is! Map) return null;
    final c = j['character'], a = j['actor'];
    final character = c is String ? c.trim() : '';
    final actor = a is String ? a.trim() : '';
    if (character.isEmpty && actor.isEmpty) return null;
    String img(String k) {
      final v = j[k];
      return v is String ? v.trim() : '';
    }

    final own = img('character_image_path').isNotEmpty
        ? img('character_image_path')
        : img('character_image').isNotEmpty
        ? img('character_image')
        : img('character_record_image');
    return CastMember(
      id: j['id'] is int ? j['id'] as int : 0,
      character: character,
      actor: actor,
      characterImage: own,
      actorImage: img('actor_image'),
      characterImageUrl: img('found_character_image'),
      actorImageUrl: img('found_actor_image'),
    );
  }
}

/// The server's extra facts about a work. Every part may be empty.
/// One time a work was read, watched or played, as the server's read log keeps it: when it was started and ended
/// (dates, possibly only a year or a month), and how it ended: 'open', 'finished' or 'abandoned'.
class ReadEntry {
  const ReadEntry({
    this.id = 0,
    this.startedAt = '',
    this.finishedAt = '',
    this.outcome = '',
    this.format = 'text',
  });

  /// 'text' (the book, ebook or paper) or 'audio' (the audiobook): each form keeps its own reads.
  final String format;

  /// The server's id for this read, 0 when it is not known (a read kept before ids were).
  final int id;
  final String startedAt;
  final String finishedAt;
  final String outcome;

  Map<String, Object?> toJson() => {
    'id': id,
    'started_at': startedAt,
    'finished_at': finishedAt,
    'outcome': outcome,
    'format': format,
  };

  static ReadEntry? fromJson(Object? j) {
    if (j is! Map) return null;
    String s(String k) => j[k] is String ? (j[k] as String).trim() : '';
    return ReadEntry(
      id: j['id'] is int ? j['id'] as int : 0,
      startedAt: s('started_at'),
      finishedAt: s('finished_at'),
      outcome: s('outcome'),
      format: s('format') == 'audio' ? 'audio' : 'text',
    );
  }
}

/// A series as the phone holds it: its name, then its place as " #4" ("Arsène Lupin #4"), which is what the stacks sort by
/// (`work_stacks.dart`). The server keeps the name and the number apart (`series`, `series_index`); a name that already
/// ends in a number, or a number of 0 or none, is left as it is, and a number with no name is nothing.
String joinSeries(String name, Object? index) {
  final n = name.trim();
  if (n.isEmpty) return '';
  if (RegExp(r'#\s*\d').hasMatch(n)) return n;
  final v = index is num ? index.toDouble() : double.tryParse('${index ?? ''}');
  if (v == null || v <= 0) return n;
  final text = v == v.truncateToDouble() ? v.toInt().toString() : v.toString();
  return '$n #$text';
}

class WorkDetails {
  const WorkDetails({
    this.description = '',
    this.genres = const [],
    this.publisher = '',
    this.pages = 0,
    this.isbn = '',
    this.subtitle = '',
    this.series = '',
    this.cast = const [],
    this.status = '',
    this.progress = 0,
    this.reads = const [],
    this.favorite = false,
    this.rating = 0,
    this.audioStatus = '',
    this.audioProgress = 0,
    this.audioRating = 0,
    this.bookInherited,
    this.audioInherited,
    this.formats,
    this.providerRatings,
    this.ratingsFromServer = false,
    this.grimmoryLimited,
    this.fetchedAt,
    this.lookupIds = const {},
  });

  /// Where Grimmory holds a nearest form of this work's value (ADR-0117). Null when the server does not say; empty when
  /// it says there is none. Owned by the server and never sent back, so no fingerprint reads it.
  final List<GrimmoryLimit>? grimmoryLimited;

  /// Why Grimmory is limited in [field] (the server's own name for it), or null when it is not.
  String? limitedWhy(String field) {
    for (final l in grimmoryLimited ?? const <GrimmoryLimit>[]) {
      if (l.field == field) return l.why;
    }
    return null;
  }

  /// Whether the work is a favourite. Owned by the server (the web's heart); changed through it.
  final bool favorite;

  /// The reader's rating of the BOOK in half stars, 0 (none) to 10 (five stars). Tippani's own rating is final
  /// (ADR-0075): a server with the `ratings` feature holds it and the phone sends a change through; for a server
  /// without it this is the phone's own, which a fetch of the work's record never touches.
  final int rating;

  /// The reader's rating of the AUDIOBOOK, in the same half stars.
  final int audioRating;

  /// What Grimmory holds for the book and Audiobookshelf for the audiobook. Shown only where the reader has no rating
  /// of their own, and never saved as theirs.
  final InheritedRating? bookInherited, audioInherited;

  /// The files the server knows the work has (Grimmory's). Null when the server does not say (an older server);
  /// empty when it says there are none (notes only).
  final List<FileFormat>? formats;

  /// What the sites (Goodreads and so on) say of the book, from Grimmory; null when the server does not say. Never the
  /// reader's rating: it is shown as the sites' and filtered under "Sites" (ADR-0086).
  final List<ProviderRating>? providerRatings;

  /// True only on a record read from a server answer that carries the ratings ([WorkDetails.fromServer]). It is never
  /// kept: it tells the store that the ratings here are the server's to take, not the phone's to keep.
  final bool ratingsFromServer;

  /// The rating of the book as shown: the reader's own, else the inherited one; null for neither.
  ShownRating? get bookRating => shownRating(rating, bookInherited);

  /// The rating of the audiobook as shown.
  ShownRating? get audioShown => shownRating(audioRating, audioInherited);

  /// The half stars [scope] reads: the shown rating of that kind, or the better of the two for [RatingScope.any]; 0
  /// for none.
  int halvesFor(RatingScope scope) {
    final b = bookRating?.halves ?? 0;
    final a = audioShown?.halves ?? 0;
    return switch (scope) {
      RatingScope.book => b,
      RatingScope.audio => a,
      RatingScope.any => b > a ? b : a,
      RatingScope.community => communityHalves(providerRatings),
    };
  }

  /// Whether the ratings and the files are the same as [o]'s.
  bool sameShelf(WorkDetails o) =>
      rating == o.rating &&
      audioRating == o.audioRating &&
      bookInherited == o.bookInherited &&
      audioInherited == o.audioInherited &&
      _sameFormats(formats, o.formats) &&
      _sameProviders(providerRatings, o.providerRatings);

  static bool _sameProviders(List<ProviderRating>? a, List<ProviderRating>? b) {
    if (a == null || b == null) return a == null && b == null;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  static bool _sameFormats(List<FileFormat>? a, List<FileFormat>? b) {
    if (a == null || b == null) return a == null && b == null;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  /// Where the reader is with the work: '' (not started), 'reading' / 'watching' / 'playing', 'paused',
  /// 'abandoned' or 'completed'. Owned by the server (the web's shelf), read here and changed through it.
  final String status;

  /// How far along, 0 to 100, while the work is in progress.
  final int progress;

  /// The read log: every time it was started, and how each ended.
  final List<ReadEntry> reads;

  /// Where the reader is with the audiobook of the work, in the same words as [status]: '' (not started),
  /// 'reading' (listening), 'paused', 'abandoned' or 'completed'. Kept apart from [status], which is the book
  /// (ebook or paper). Owned by the server; Audiobookshelf's progress is carried into it both ways.
  final String audioStatus;

  /// How far along the audiobook is, 0 to 100.
  final int audioProgress;

  /// The reads of the book form, and of the audiobook.
  List<ReadEntry> get textReads => [
    for (final r in reads)
      if (r.format != 'audio') r,
  ];
  List<ReadEntry> get audioReads => [
    for (final r in reads)
      if (r.format == 'audio') r,
  ];

  /// How many times the book was finished, and how many times the audiobook was.
  int get timesFinished =>
      textReads.where((r) => r.outcome == 'finished').length;
  int get audioTimesFinished =>
      audioReads.where((r) => r.outcome == 'finished').length;

  final String description;
  final List<String> genres;
  final String publisher;
  final int pages;
  final String isbn;
  final String subtitle;
  final String series;
  final List<CastMember> cast;

  /// When it was last fetched (null: never).
  final DateTime? fetchedAt;

  /// The catalogue entries this phone linked the work to itself (ADR-0156): 'tmdb', 'tvdb', 'igdb', 'wikidata',
  /// 'google' or 'openlibrary' to the id there. A later fetch asks for the same record.
  final Map<String, String> lookupIds;

  /// True when nothing at all is held, so the record is kept as '' (what is stored includes the ratings and the files,
  /// or a record holding only those would be thrown away).
  bool get isEmpty =>
      hasNoRecord &&
      series.isEmpty &&
      isbn.isEmpty &&
      audioRating == 0 &&
      bookInherited == null &&
      audioInherited == null &&
      formats == null &&
      (grimmoryLimited ?? const []).isEmpty &&
      providerRatings == null &&
      lookupIds.isEmpty;

  /// True when the record holds none of the facts a fetch of the work's page brings or the reader sets: the test for a
  /// work that still lacks its details. It leaves out the files, the inherited ratings, the series and the ISBN, which
  /// arrive with the sync of every work (ADR-0085), so a work is not taken for described only because they came.
  bool get hasNoRecord =>
      description.isEmpty &&
      genres.isEmpty &&
      publisher.isEmpty &&
      pages == 0 &&
      subtitle.isEmpty &&
      cast.isEmpty &&
      status.isEmpty &&
      audioStatus.isEmpty &&
      reads.isEmpty &&
      !favorite &&
      rating == 0;

  WorkDetails copyWith({
    String? description,
    String? publisher,
    int? pages,
    String? subtitle,
    String? series,
    String? isbn,
    List<CastMember>? cast,
    DateTime? fetchedAt,
    String? status,
    int? progress,
    List<ReadEntry>? reads,
    List<String>? genres,
    bool? favorite,
    int? rating,
    String? audioStatus,
    int? audioProgress,
    int? audioRating,
    Object? bookInherited = _keep,
    Object? audioInherited = _keep,
    Object? formats = _keep,
    Object? providerRatings = _keep,
    Object? grimmoryLimited = _keep,
    bool? ratingsFromServer,
    Map<String, String>? lookupIds,
  }) => WorkDetails(
    description: description ?? this.description,
    genres: genres ?? this.genres,
    publisher: publisher ?? this.publisher,
    pages: pages ?? this.pages,
    isbn: isbn ?? this.isbn,
    subtitle: subtitle ?? this.subtitle,
    series: series ?? this.series,
    cast: cast ?? this.cast,
    status: status ?? this.status,
    progress: progress ?? this.progress,
    reads: reads ?? this.reads,
    favorite: favorite ?? this.favorite,
    rating: rating ?? this.rating,
    audioStatus: audioStatus ?? this.audioStatus,
    audioProgress: audioProgress ?? this.audioProgress,
    audioRating: audioRating ?? this.audioRating,
    bookInherited: identical(bookInherited, _keep)
        ? this.bookInherited
        : bookInherited as InheritedRating?,
    audioInherited: identical(audioInherited, _keep)
        ? this.audioInherited
        : audioInherited as InheritedRating?,
    formats: identical(formats, _keep)
        ? this.formats
        : formats as List<FileFormat>?,
    providerRatings: identical(providerRatings, _keep)
        ? this.providerRatings
        : providerRatings as List<ProviderRating>?,
    grimmoryLimited: identical(grimmoryLimited, _keep)
        ? this.grimmoryLimited
        : grimmoryLimited as List<GrimmoryLimit>?,
    ratingsFromServer: ratingsFromServer ?? this.ratingsFromServer,
    fetchedAt: fetchedAt ?? this.fetchedAt,
    lookupIds: lookupIds ?? this.lookupIds,
  );

  static const Object _keep = Object();

  /// The record with the ratings and files of [s] (what a server answer carried) put on it. A server that sent no
  /// ratings changes none. With [takeOwn] false the reader's own ratings stay (a change of theirs is still on its
  /// way to the server); the inherited ones and the files are taken either way.
  WorkDetails withShelf(ServerShelf s, {bool takeOwn = true}) => copyWith(
    rating: s.ratingsKnown && takeOwn ? s.rating : rating,
    audioRating: s.ratingsKnown && takeOwn ? s.audioRating : audioRating,
    bookInherited: s.ratingsKnown ? s.bookInherited : bookInherited,
    audioInherited: s.ratingsKnown ? s.audioInherited : audioInherited,
    formats: s.formats ?? formats,
    providerRatings: s.providerRatings ?? providerRatings,
  );

  /// What the store keeps when this record (from a fetch of the server) is saved over [kept], the one already held. The
  /// ratings are the server's when this record is marked so ([ratingsFromServer]); otherwise the phone's stay (a server
  /// without ratings never carries the phone's own, and one that has a change of the reader's still waiting must not
  /// undo it). The files are the new ones unless the answer had none. The mark is not kept.
  WorkDetails mergedOver(WorkDetails kept) => ratingsFromServer
      ? copyWith(
          formats: formats ?? kept.formats,
          providerRatings: providerRatings ?? kept.providerRatings,
          grimmoryLimited: grimmoryLimited ?? kept.grimmoryLimited,
          ratingsFromServer: false,
          // the server's record names none of these, so the phone's stay
          lookupIds: {...kept.lookupIds, ...lookupIds},
        )
      : copyWith(
          rating: kept.rating,
          audioRating: kept.audioRating,
          bookInherited: kept.bookInherited,
          audioInherited: kept.audioInherited,
          formats: formats ?? kept.formats,
          providerRatings: providerRatings ?? kept.providerRatings,
          grimmoryLimited: grimmoryLimited ?? kept.grimmoryLimited,
          lookupIds: {...kept.lookupIds, ...lookupIds},
        );

  /// A record read from a server answer: [WorkDetails.fromJson], marked so the store takes its ratings as the server's
  /// own. [takeOwn] false (one of the reader's changes still waits to be sent) leaves the mark off.
  factory WorkDetails.fromServer(Object? row, {bool takeOwn = true}) {
    final d = WorkDetails.fromJson(row);
    final known = ServerShelf.read(row).ratingsKnown;
    return d.copyWith(ratingsFromServer: known && takeOwn);
  }

  Map<String, Object?> toJson() => {
    'description': description,
    'genres': genres,
    'publisher': publisher,
    'pages': pages,
    'isbn': isbn,
    'subtitle': subtitle,
    'series': series,
    'cast': [for (final c in cast) c.toJson()],
    'status': status,
    'progress': progress,
    'reads': [for (final r in reads) r.toJson()],
    'favorite': favorite,
    'rating': rating,
    'audio_status': audioStatus,
    'audio_progress': audioProgress,
    // kept in the server's own shape, so a stored record and a server answer are read by the same code
    if (audioRating > 0 || bookInherited != null || audioInherited != null)
      'ratings': {
        'book': {'own': rating, 'inherited': bookInherited?.toJson()},
        'audio': {'own': audioRating, 'inherited': audioInherited?.toJson()},
      },
    if (formats != null) 'formats': [for (final f in formats!) f.toJson()],
    if (providerRatings != null)
      'provider_ratings': [for (final r in providerRatings!) r.toJson()],
    if (grimmoryLimited != null && grimmoryLimited!.isNotEmpty)
      'grimmory_limited': [
        for (final l in grimmoryLimited!) {'field': l.field, 'why': l.why},
      ],
    'fetched_at': fetchedAt?.toUtc().toIso8601String(),
    if (lookupIds.isNotEmpty) 'lookup_ids': lookupIds,
  };

  /// Reads what [toJson] wrote, or anything shaped like the server's own record (a book's or a film's), leaving
  /// out whatever is not there. Never throws.
  factory WorkDetails.fromJson(Object? j) {
    if (j is! Map) return const WorkDetails();
    String s(String k) => j[k] is String ? (j[k] as String).trim() : '';
    final g = j['genres'];
    final c = j['cast'];
    final at = j['fetched_at'];
    final rd = j['reads'];
    final shelf = ServerShelf.read(j);
    return WorkDetails(
      favorite: j['favorite'] == true,
      // a stored record keeps the book's own rating as `rating`; a server answer with ratings carries it in `ratings`
      rating: shelf.ratingsKnown
          ? shelf.rating
          : (j['rating'] is int ? (j['rating'] as int).clamp(0, 10) : 0),
      audioRating: shelf.audioRating,
      bookInherited: shelf.bookInherited,
      audioInherited: shelf.audioInherited,
      formats: shelf.formats,
      providerRatings: shelf.providerRatings,
      grimmoryLimited: GrimmoryLimit.readAll(j['grimmory_limited']),
      lookupIds: {
        if (j['lookup_ids'] is Map)
          for (final e in (j['lookup_ids'] as Map).entries)
            if (e.value is String) '${e.key}': e.value as String,
      },
      status: s('status'),
      audioStatus: s('audio_status'),
      audioProgress: j['audio_progress'] is int
          ? (j['audio_progress'] as int).clamp(0, 100)
          : 0,
      progress: j['progress'] is int ? (j['progress'] as int).clamp(0, 100) : 0,
      reads: [
        if (rd is List)
          for (final x in rd)
            if (ReadEntry.fromJson(x) != null) ReadEntry.fromJson(x)!,
      ],
      description: s('description'),
      genres: [
        if (g is List)
          for (final x in g)
            if (x is String && x.trim().isNotEmpty) x.trim(),
      ],
      publisher: s('publisher'),
      pages: j['pages'] is int ? j['pages'] as int : 0,
      isbn: s('isbn'),
      subtitle: s('subtitle'),
      series: joinSeries(s('series'), j['series_index']),
      cast: [
        if (c is List)
          for (final x in c)
            if (CastMember.fromJson(x) != null) CastMember.fromJson(x)!,
      ],
      fetchedAt: at is String ? DateTime.tryParse(at) : null,
    );
  }
}

/// What a reader fills in to make or change a work.
class WorkDraft {
  const WorkDraft({
    required this.title,
    this.kind = WorkKind.book,
    this.creator = '',
    int? year,
    this.yearCirca = false,
    this.language = '',
    this.monthDay,
    this.monthDayMine,
    this.byReader = false,
  }) : year = year == 0 ? null : year;

  final String title;
  final WorkKind kind;
  final String creator;

  /// There is no year 0 (1 BCE is followed by 1 CE), and the server sends 0 for a work with no year, so 0 is kept as
  /// no year rather than drawn as "0".
  final int? year;
  final bool yearCirca;
  final String language;

  /// The month and day of [year]. Null says nothing of them: they are kept while the year is the same year, and go with
  /// it when it changes, as on the server.
  final String? monthDay;

  /// Whether they are the reader's own; null keeps what is known.
  final bool? monthDayMine;

  /// The reader made this change by hand, so a date it leaves different is theirs.
  final bool byReader;

  /// The month and day, and whose they are, that a work holding this draft keeps, over [was].
  ({String monthDay, bool mine}) dated(Work? was) {
    final y = year;
    final sameYear = was != null && was.year == y;
    var md = monthDay ?? (sameYear ? was.monthDay : '');
    if (y == null || !PartialDate.isMonthDay(md, y)) md = '';
    String date(int? year, String md) => md.isEmpty ? '' : '$year-$md';
    return (
      monthDay: md,
      mine:
          monthDayMine ??
          ((was?.monthDayMine ?? false) ||
              (byReader &&
                  date(was?.year, was?.monthDay ?? '') != date(y, md))),
    );
  }
}

/// A quote, kept on the phone. [workId] is null for a standalone quote.
class Quote {
  const Quote({
    required this.id,
    required this.workId,
    required this.text,
    required this.translation,
    required this.language,
    required this.speaker,
    required this.chapter,
    required this.location,
    required this.note,
    required this.color,
    required this.favorite,
    required this.notedAt,
    required this.source,
    required this.createdAt,
    required this.updatedAt,
    required this.tags,
    this.serverId,
    this.syncedHash,
    this.boardId,
    this.audio,
    this.kindFields = KindFields.none,
  });

  final int id;
  final int? workId;
  final String text;
  final String translation;

  /// Free text, as on the server: "Bengali", "bn", "বাংলা". Read aloud and typography resolve it later.
  final String language;

  /// Who said it: a character, a person, a narrator.
  final String speaker;
  final String chapter;

  /// A page, a percent, a timestamp: whatever places the quote in its work.
  final String location;

  /// The reader's own margin note.
  final String note;
  final String color;
  final bool favorite;

  /// When the reader met the quote (as opposed to when it was typed in).
  final DateTime notedAt;

  /// `manual`, `capture`, `import`: where it came from.
  final String source;
  final DateTime createdAt;
  final DateTime updatedAt;
  final List<String> tags;

  /// This quote's id on the paired server, once pushed.
  final int? serverId;

  /// What the phone and the server last agreed this quote said; null until they have agreed once.
  final String? syncedHash;

  /// The board a standalone quote is filed on (null: none). A quote from a work is never on a board.
  final int? boardId;

  /// A standalone quote's kind and the fields only some kinds show. Every quote holds all of them.
  final KindFields kindFields;

  /// Where in the audiobook the quote was said (ADR-0057): null for a quote with no audio time. It is kept
  /// whole and never compared in the sync fingerprint, so a quote made before it existed does not change.
  final QuoteAudio? audio;

  Quote withServerId(int? id) => Quote(
    id: this.id,
    workId: workId,
    text: text,
    translation: translation,
    language: language,
    speaker: speaker,
    chapter: chapter,
    location: location,
    note: note,
    color: color,
    favorite: favorite,
    notedAt: notedAt,
    source: source,
    createdAt: createdAt,
    updatedAt: updatedAt,
    tags: tags,
    serverId: id,
    syncedHash: syncedHash,
    boardId: boardId,
    audio: audio,
    kindFields: kindFields,
  );

  Quote withBoard(int? board) => Quote(
    id: id,
    workId: workId,
    text: text,
    translation: translation,
    language: language,
    speaker: speaker,
    chapter: chapter,
    location: location,
    note: note,
    color: color,
    favorite: favorite,
    notedAt: notedAt,
    source: source,
    createdAt: createdAt,
    updatedAt: updatedAt,
    tags: tags,
    serverId: serverId,
    syncedHash: syncedHash,
    boardId: board,
    audio: audio,
    kindFields: kindFields,
  );

  Quote withSyncedHash(String? hash) => Quote(
    id: id,
    workId: workId,
    text: text,
    translation: translation,
    language: language,
    speaker: speaker,
    chapter: chapter,
    location: location,
    note: note,
    color: color,
    favorite: favorite,
    notedAt: notedAt,
    source: source,
    createdAt: createdAt,
    updatedAt: updatedAt,
    tags: tags,
    serverId: serverId,
    syncedHash: hash,
    boardId: boardId,
    audio: audio,
    kindFields: kindFields,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'work_id': workId,
    'text': text,
    'translation': translation,
    'language': language,
    'speaker': speaker,
    'chapter': chapter,
    'location': location,
    'note': note,
    'color': color,
    'favorite': favorite,
    'noted_at': notedAt.toUtc().toIso8601String(),
    'source': source,
    'created_at': createdAt.toUtc().toIso8601String(),
    'updated_at': updatedAt.toUtc().toIso8601String(),
    'tags': tags,
    'server_id': serverId,
    'synced_hash': syncedHash,
    'board_id': boardId,
    if (audio != null) 'audio': audio!.toJson(),
    if (!kindFields.isEmpty) 'kind_fields': kindFields.toServer(),
  };
}

/// A shelf for standalone quotes, to group and filter them by.
class Board {
  const Board({
    required this.id,
    required this.name,
    this.color = '',
    this.quotes = 0,
    this.serverId,
    this.syncedHash,
    this.serverRow = const {},
  });

  final int id;
  final String name;

  /// The board's id on the paired server, once the two are linked.
  final int? serverId;

  /// What the name and colour read at the last agreement with the server (see `boardFields`).
  final String? syncedHash;

  /// The server's own row for the board as last seen. The server's board edit replaces the whole board, so what
  /// the phone does not hold (description, kind, languages, picture) is sent back from here, not wiped.
  final Map<String, Object?> serverRow;

  /// One of [quoteColors], or '' for none.
  final String color;

  /// How many quotes are filed on it.
  final int quotes;

  Map<String, Object?> toJson() => {'id': id, 'name': name, 'color': color};

  /// What the server holds for the board beyond its name and colour, read from [serverRow]. A board that is not on
  /// the server (yet) has none of it.
  String get description => (serverRow['description'] as String?) ?? '';

  /// The name of the board's picture file on the server, or ''.
  String get imagePath => (serverRow['image_path'] as String?) ?? '';

  /// A hidden board is left out of the lists the reader files and filters by.
  bool get hidden => serverRow['hidden'] == true;

  /// Where the reader put it in the order of boards (smaller first), or null when the server has not said.
  int? get pos => (serverRow['pos'] as num?)?.toInt();

  /// What the board is for: plain, proverb, speech, letter or essay.
  String get kind {
    final k = serverRow['kind'];
    return k is String && k.isNotEmpty ? k : 'plain';
  }

  /// The languages of a proverb board.
  List<String> get languages => [
    if (serverRow['languages'] is List)
      for (final l in serverRow['languages'] as List)
        if (l is String && l.isNotEmpty) l,
  ];
}

/// What a reader fills in to make or change a quote.
class QuoteDraft {
  const QuoteDraft({
    required this.text,
    this.workId,
    this.translation = '',
    this.language = '',
    this.speaker = '',
    this.chapter = '',
    this.location = '',
    this.note = '',
    this.color = 'yellow',
    this.favorite = false,
    this.notedAt,
    this.source = 'manual',
    this.tags = const [],
    this.boardId,
    this.audio,
    this.kindFields,
  });

  final String text;
  final int? workId;
  final String translation;
  final String language;
  final String speaker;
  final String chapter;
  final String location;
  final String note;
  final String color;
  final bool favorite;

  /// Null means now.
  final DateTime? notedAt;
  final String source;
  final List<String> tags;

  /// The board to file a standalone quote on. Ignored when [workId] is set.
  final int? boardId;

  /// Where in the audiobook the quote was said. NULL MEANS KEEP, never clear: a draft made by a screen that does
  /// not know about audio time (the quote form, a bulk edit) leaves what the quote holds untouched (ADR-0057).
  final QuoteAudio? audio;

  /// Null keeps what the quote holds, like [audio]: a screen that does not know about kinds must not clear them.
  final KindFields? kindFields;
}

/// How many of each thing the library holds.
class LibraryCounts {
  const LibraryCounts({
    required this.works,
    required this.quotes,
    required this.favourites,
    required this.tags,
  });

  final int works;
  final int quotes;
  final int favourites;
  final int tags;
}
