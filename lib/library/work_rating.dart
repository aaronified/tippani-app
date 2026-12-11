/// A work's ratings and file types as the server holds them (Tippani ADR-0954, the app's ADR-0075).
///
/// Pure Dart with no widgets. Ratings are half stars, 0 (none) to 10 (five stars). A work has two: the book's and the
/// audiobook's. The reader's own comes first; where there is none, the value Grimmory (for the book) or Audiobookshelf
/// (for the audiobook) holds is shown instead, as inherited, and is never saved as the reader's own.
library;

/// Which rating is meant: either (the better of the two), the book's, the audiobook's, or the sites' (the mean of the
/// providers' public ratings, never the reader's own, ADR-0086).
enum RatingScope { any, book, audio, community }

/// A rating the reader did not give: the one a source (Grimmory, Audiobookshelf) holds for the work.
class InheritedRating {
  const InheritedRating(this.value, this.source);

  /// 1 to 10, in half stars.
  final int value;

  /// Where it came from: 'grimmory' or 'audiobookshelf'.
  final String source;

  Map<String, Object?> toJson() => {'value': value, 'source': source};

  /// Null for anything that is not a rating of 1 to 10 half stars.
  static InheritedRating? fromJson(Object? j) {
    if (j is! Map) return null;
    final v = j['value'];
    if (v is! num) return null;
    final n = v.round();
    if (n < 1 || n > 10) return null;
    final s = j['source'];
    return InheritedRating(n, s is String ? s.trim().toLowerCase() : '');
  }

  @override
  bool operator ==(Object other) =>
      other is InheritedRating &&
      other.value == value &&
      other.source == source;

  @override
  int get hashCode => Object.hash(value, source);
}

/// One file the server knows a book has, on a source: its format as the source names it ('EPUB', 'PDF', 'CBX', 'FB2',
/// 'MOBI', 'AZW3', 'AUDIOBOOK'), the file's extension, and the source ('grimmory').
class FileFormat {
  const FileFormat(this.name, {this.extension = '', this.source = ''});

  /// In capitals, as shown on the pill.
  final String name;
  final String extension;
  final String source;

  bool get isAudio => name == 'AUDIOBOOK';

  Map<String, Object?> toJson() => {
    'format': name,
    'extension': extension,
    'source': source,
  };

  static FileFormat? fromJson(Object? j) {
    if (j is! Map) return null;
    final f = j['format'];
    if (f is! String || f.trim().isEmpty) return null;
    String s(String k) => j[k] is String ? (j[k] as String).trim() : '';
    return FileFormat(
      f.trim().toUpperCase(),
      extension: s('extension').toLowerCase(),
      source: s('source').toLowerCase(),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is FileFormat &&
      other.name == name &&
      other.extension == extension &&
      other.source == source;

  @override
  int get hashCode => Object.hash(name, extension, source);
}

/// What one site (Goodreads, Hardcover, ...) says of a book, as Grimmory carries it (Tippani ADR-0963). Never the
/// reader's rating and never shown in its place.
class ProviderRating {
  const ProviderRating(
    this.provider,
    this.value,
    this.scale, {
    this.count = 0,
    this.source = '',
  });

  final String provider;

  /// Out of [scale] (5 or 10).
  final double value;
  final int scale;

  /// How many ratings [value] is the mean of; 0 when the source does not say.
  final int count;
  final String source;

  /// [value] in stars out of five.
  double get stars => scale <= 0 ? 0 : value / scale * 5;

  Map<String, Object?> toJson() => {
    'provider': provider,
    'value': value,
    'scale': scale,
    'count': count,
    'source': source,
  };

  static ProviderRating? fromJson(Object? j) {
    if (j is! Map) return null;
    final p = j['provider'];
    final v = j['value'];
    final sc = j['scale'];
    if (p is! String || p.trim().isEmpty || v is! num || sc is! num) {
      return null;
    }
    if (v <= 0 || sc <= 0 || v > sc) return null;
    final n = j['count'];
    final src = j['source'];
    return ProviderRating(
      p.trim().toLowerCase(),
      v.toDouble(),
      sc.round(),
      count: n is num && n > 0 ? n.round() : 0,
      source: src is String ? src.trim().toLowerCase() : '',
    );
  }

  @override
  bool operator ==(Object other) =>
      other is ProviderRating &&
      other.provider == provider &&
      other.value == value &&
      other.scale == scale &&
      other.count == count &&
      other.source == source;

  @override
  int get hashCode => Object.hash(provider, value, scale, count, source);
}

/// The sites' rating of a book in half stars (1 to 10), or 0 when no site rates it: the mean of the providers' stars,
/// each weighted by how many ratings it stands on (a provider that does not say counts once).
int communityHalves(List<ProviderRating>? rs) {
  if (rs == null || rs.isEmpty) return 0;
  var sum = 0.0, weight = 0.0;
  for (final r in rs) {
    final w = r.count > 0 ? r.count.toDouble() : 1.0;
    sum += r.stars * w;
    weight += w;
  }
  return weight == 0 ? 0 : (sum / weight * 2).round().clamp(0, 10);
}

/// The ratings of a work as shown: [halves] 1 to 10, whether it is the reader's own, and where an inherited one came
/// from.
class ShownRating {
  const ShownRating(this.halves, {required this.own, this.source = ''});

  final int halves;
  final bool own;
  final String source;
}

/// The two ratings and the file types in a server answer, or null for a field a server does not send. A server that
/// does not know ratings (no `ratings` key) leaves [ratingsKnown] false, and the phone's own rating stays as it is.
class ServerShelf {
  const ServerShelf({
    this.ratingsKnown = false,
    this.rating = 0,
    this.audioRating = 0,
    this.bookInherited,
    this.audioInherited,
    this.formats,
    this.providerRatings,
  });

  final bool ratingsKnown;

  /// The book's own rating and the audiobook's, 0 for none.
  final int rating, audioRating;
  final InheritedRating? bookInherited, audioInherited;

  /// The files the server knows of; null when the server does not say, empty when it says there are none.
  final List<FileFormat>? formats;

  /// The sites' ratings; null when the server does not say (an older one), empty when it says there are none.
  final List<ProviderRating>? providerRatings;

  /// Reads a work row of the server's, in the contract of Tippani's API revision with `ratings`:
  /// `"ratings": {"book": {"own": 0..10|null, "inherited": {"value", "source"}|null}, "audio": {…}}` and
  /// `"formats": [{"format", "extension", "source"}]`. Never throws; anything unreadable is left out.
  static ServerShelf read(Object? row) {
    if (row is! Map) return const ServerShelf();
    final r = row['ratings'];
    var known = false;
    var book = 0, audio = 0;
    InheritedRating? bookIn, audioIn;
    if (r is Map) {
      known = true;
      int own(Object? side) {
        if (side is! Map) return 0;
        final v = side['own'];
        return v is num ? v.round().clamp(0, 10) : 0;
      }

      Object? side(String k) => r[k];
      book = own(side('book'));
      audio = own(side('audio'));
      final b = side('book');
      final a = side('audio');
      bookIn = b is Map ? InheritedRating.fromJson(b['inherited']) : null;
      audioIn = a is Map ? InheritedRating.fromJson(a['inherited']) : null;
    }
    final f = row['formats'];
    final formats = f is List
        ? <FileFormat>[
            for (final x in f)
              if (FileFormat.fromJson(x) != null) FileFormat.fromJson(x)!,
          ]
        : null;
    final pr = row['provider_ratings'];
    final providers = pr is List
        ? <ProviderRating>[
            for (final x in pr)
              if (ProviderRating.fromJson(x) != null)
                ProviderRating.fromJson(x)!,
          ]
        : null;
    return ServerShelf(
      ratingsKnown: known,
      rating: book,
      audioRating: audio,
      bookInherited: bookIn,
      audioInherited: audioIn,
      formats: formats,
      providerRatings: providers,
    );
  }
}

/// The half stars a rating shows: the reader's own when there is one, else the inherited value.
ShownRating? shownRating(int own, InheritedRating? inherited) {
  if (own > 0) return ShownRating(own.clamp(1, 10), own: true);
  if (inherited != null) {
    return ShownRating(inherited.value, own: false, source: inherited.source);
  }
  return null;
}

const _providerNames = {
  'goodreads': 'Goodreads',
  'hardcover': 'Hardcover',
  'amazon': 'Amazon',
  'audible': 'Audible',
  'applebooks': 'Apple Books',
  'douban': 'Douban',
  'lubimyczytac': 'Lubimyczytac',
  'ranobedb': 'RanobeDB',
};

/// "Goodreads 4.4 · Hardcover 4.2": each site's value out of five, one decimal.
String providerLine(List<ProviderRating> rs) => [
  for (final r in rs)
    '${_providerNames[r.provider] ?? r.provider} ${r.stars.toStringAsFixed(1)}',
].join(' · ');
