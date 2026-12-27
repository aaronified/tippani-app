/// Google Books and Open Library, asked, merged and ranked as internal/metadata/books.go does it.
library;

import '../text/partial_date.dart';
import 'isbn.dart';
import 'lookup_http.dart';
import 'text.dart';

const _googleBase = 'https://www.googleapis.com';
const _openLibraryBase = 'https://openlibrary.org';

const maxBookHits = 12;
const _maxMergedGenres = 8;

/// One candidate edition, the fields of the server's BookCandidate.
class BookHit {
  BookHit({
    required this.source,
    required this.sourceId,
    this.title = '',
    this.author = '',
    this.isbn13 = '',
    this.description = '',
    this.publishedYear = 0,
    this.publishedMd = '',
    this.genres = const [],
    this.coverUrl = '',
    this.series = '',
    this.seriesIndex = 0,
    this.subtitle = '',
    this.publisher = '',
    this.pages = 0,
    this.googleId = '',
    this.openLibraryId = '',
    Map<String, String>? sources,
  }) : sources = sources ?? {};

  String source, sourceId;
  String title, author, isbn13, description;
  int publishedYear;

  /// The month and day of [publishedYear], "", "MM" or "MM-DD", as far as the supplier gave them.
  String publishedMd;
  List<String> genres;
  String coverUrl, series;
  double seriesIndex;
  String subtitle, publisher;
  int pages;
  String googleId, openLibraryId;

  /// field -> the other supplier a merge took it from.
  Map<String, String> sources;
}

final _seriesShape = RegExp(
  r'^(.*?)[\s,]*(?:#|book|no\.?|vol\.?|\()?\s*(\d+(?:\.\d+)?)\)?\s*$',
);
final _parens = RegExp(r'\(([^)]+)\)');

/// "Discworld #5" into the series and its place; a label with no number is all name.
(String, double) parseSeries(String raw) {
  final s = raw.trim();
  if (s.isEmpty) return ('', 0);
  final m = _seriesShape.firstMatch(s);
  if (m != null && m[1]!.trim().isNotEmpty) {
    final n = double.tryParse(m[2]!);
    if (n != null) {
      return (m[1]!.replaceAll(RegExp(r'^[ ,-]+|[ ,-]+$'), '').trim(), n);
    }
  }
  return (s, 0);
}

/// A series and number (`Series 7`) riding in a subtitle, a bracket or after the last colon.
(String, double) deriveSeries(String title, String subtitle) {
  final colon = title.lastIndexOf(':');
  for (final c in [
    subtitle,
    for (final m in _parens.allMatches(title)) m[1]!,
    if (colon >= 0) title.substring(colon + 1),
  ]) {
    if (c.trim().isEmpty) continue;
    final (name, n) = parseSeries(c);
    if (n > 0 && name.isNotEmpty) return (name, n);
  }
  return ('', 0);
}

/// A larger render of a Google Books picture.
String googleHiRes(String raw) {
  final u = Uri.tryParse(raw);
  if (u == null ||
      (u.host != 'books.google.com' &&
          u.host != 'books.googleusercontent.com')) {
    return raw;
  }
  return u
      .replace(queryParameters: {...u.queryParameters, 'fife': 'w1280-h1920'})
      .toString();
}

String _str(Object? v) => v is String ? v : '';
int _num(Object? v) => v is num ? v.toInt() : 0;
List<String> _strings(Object? v) => [
  if (v is List)
    for (final x in v)
      if (x is String) x,
];
Map<Object?, Object?> _map(Object? v) =>
    v is Map ? v.cast<Object?, Object?>() : const {};

String _bestGoogleCover(Map<Object?, Object?> links) {
  for (final size in const [
    'extraLarge',
    'large',
    'medium',
    'small',
    'thumbnail',
    'smallThumbnail',
  ]) {
    final u = _str(links[size]);
    if (u.isNotEmpty) {
      return googleHiRes(httpsUrl(u.replaceFirst('&edge=curl', '')));
    }
  }
  return '';
}

BookHit _googleHit(Object? item) {
  final it = _map(item);
  final vi = _map(it['volumeInfo']);
  var isbn13 = '', isbn10 = '';
  for (final x
      in vi['industryIdentifiers'] is List
          ? vi['industryIdentifiers'] as List
          : const []) {
    final id = _map(x);
    if (id['type'] == 'ISBN_13') isbn13 = _str(id['identifier']);
    if (id['type'] == 'ISBN_10') isbn10 = _str(id['identifier']);
  }
  if (isbn13.isEmpty) isbn13 = normalizeIsbn(isbn10);
  final title = _str(vi['title']);
  final subtitle = _str(vi['subtitle']);
  final (series, at) = deriveSeries(title, subtitle);
  return BookHit(
    source: 'google',
    sourceId: _str(it['id']),
    googleId: _str(it['id']),
    title: title,
    author: _strings(vi['authors']).join(', '),
    isbn13: isbn13,
    description: _str(vi['description']),
    publishedYear: leadingYear(_str(vi['publishedDate'])),
    publishedMd: PartialDate.monthDayIn(
      _str(vi['publishedDate']),
      leadingYear(_str(vi['publishedDate'])),
    ),
    subtitle: subtitle,
    publisher: _str(vi['publisher']),
    pages: _num(vi['pageCount']),
    genres: _strings(vi['categories']),
    coverUrl: _bestGoogleCover(_map(vi['imageLinks'])),
    series: series,
    seriesIndex: at,
  );
}

Future<List<BookHit>> searchGoogle(
  LookupHttp http,
  String q, [
  String key = '',
]) async {
  final answer = await http.get(
    Uri.parse(
      '$_googleBase/books/v1/volumes?maxResults=20&q=${Uri.encodeQueryComponent(q)}'
      '${key.isEmpty ? '' : '&key=${Uri.encodeQueryComponent(key)}'}',
    ),
  );
  if (answer.status == 429) {
    throw const LookupError(LookupFailure.quota, status: 429);
  }
  if (answer.status != 200) {
    throw LookupError(LookupFailure.status, status: answer.status);
  }
  final items = _map(answer.json)['items'];
  return [
    if (items is List)
      for (final i in items) _googleHit(i),
  ];
}

/// One volume by its id, for a work pinned to Google Books.
Future<BookHit> googleVolume(
  LookupHttp http,
  String id, [
  String key = '',
]) async {
  final answer = await http.get(
    Uri.parse(
      '$_googleBase/books/v1/volumes/${Uri.encodeComponent(id)}'
      '${key.isEmpty ? '' : '?key=${Uri.encodeQueryComponent(key)}'}',
    ),
  );
  if (answer.status == 429) {
    throw const LookupError(LookupFailure.quota, status: 429);
  }
  if (answer.status != 200) {
    throw LookupError(LookupFailure.status, status: answer.status);
  }
  final hit = _googleHit(answer.json);
  // the server's volume read leaves the edition facts to the search
  hit
    ..subtitle = ''
    ..publisher = ''
    ..pages = 0;
  return hit;
}

Future<List<BookHit>> searchOpenLibrary(
  LookupHttp http,
  Map<String, String> params, [
  String isbnEcho = '',
]) async {
  final answer = await http.get(
    Uri.parse('$_openLibraryBase/search.json').replace(
      queryParameters: {
        ...params,
        'fields': 'key,title,subtitle,author_name,first_publish_year,cover_i,subject,series,publisher,number_of_pages_median',
        'limit': '10',
      },
    ),
  );
  if (answer.status != 200) {
    throw LookupError(LookupFailure.status, status: answer.status);
  }
  final docs = _map(answer.json)['docs'];
  return [
    if (docs is List)
      for (final x in docs)
        () {
          final d = _map(x);
          final subjects = _strings(d['subject']);
          final cover = _num(d['cover_i']);
          final series = _strings(d['series']);
          final (name, at) = series.isEmpty
              ? ('', 0.0)
              : parseSeries(series.first);
          return BookHit(
            source: 'openlibrary',
            sourceId: _str(d['key']),
            openLibraryId: _str(d['key']),
            title: _str(d['title']),
            subtitle: _str(d['subtitle']),
            publisher: _strings(d['publisher'])
                .map((p) => p.trim())
                .firstWhere((p) => p.isNotEmpty, orElse: () => ''),
            pages: _num(d['number_of_pages_median']),
            author: _strings(d['author_name']).join(', '),
            isbn13: isbnEcho,
            publishedYear: _num(d['first_publish_year']),
            genres: subjects.length > 6 ? subjects.sublist(0, 6) : subjects,
            coverUrl: cover == 0
                ? ''
                : 'https://covers.openlibrary.org/b/id/$cover-L.jpg',
            series: name,
            seriesIndex: at,
          );
        }(),
  ];
}

/// What a book search found, and what each supplier that failed failed with.
class BookSearch {
  const BookSearch(this.hits, {this.google, this.openLibrary});
  final List<BookHit> hits;
  final LookupError? google, openLibrary;

  /// Nothing was found and a supplier failed: there is a failure to explain.
  bool get failed => hits.isEmpty && (google != null || openLibrary != null);
}

/// SearchBooks: by ISBN, else by title and author (then title alone), then merged, ranked and capped.
Future<BookSearch> searchBooks(
  LookupHttp http, {
  String isbn = '',
  String title = '',
  String author = '',
  String googleKey = '',
}) async {
  LookupError? gErr, olErr;
  Future<List<BookHit>> google(String q) async {
    try {
      gErr = null;
      return await searchGoogle(http, q, googleKey);
    } on LookupError catch (e) {
      gErr = e;
      return [];
    }
  }

  Future<List<BookHit>> openLibrary(
    Map<String, String> p, [
    String echo = '',
  ]) async {
    try {
      olErr = null;
      return await searchOpenLibrary(http, p, echo);
    } on LookupError catch (e) {
      olErr = e;
      return [];
    }
  }

  var out = <BookHit>[];
  if (isbn.isNotEmpty) {
    out = [
      ...await google('isbn:$isbn'),
      ...await openLibrary({'isbn': isbn}, isbn),
    ];
  } else {
    out = [
      ...await google(
        'intitle:$title${author.isEmpty ? '' : ' inauthor:$author'}',
      ),
      ...await openLibrary({
        'title': title,
        if (author.isNotEmpty) 'author': author,
      }),
    ];
    if (out.isEmpty && author.isNotEmpty) {
      out = [
        ...await google('intitle:$title'),
        ...await openLibrary({'title': title}),
      ];
    }
  }
  if (out.isEmpty && (gErr != null || olErr != null)) {
    return BookSearch(const [], google: gErr, openLibrary: olErr);
  }
  for (final c in out) {
    if (c.series.trim().isEmpty) {
      final (name, at) = deriveSeries(c.title, '');
      if (name.isNotEmpty) {
        c
          ..series = name
          ..seriesIndex = at;
      }
    }
  }
  if (isbn.isNotEmpty) {
    out = mergeSameBook(out);
  } else {
    _adoptFirstPublished(out);
    if (title.isNotEmpty) out = _rank(out, title, author);
  }
  if (out.length > maxBookHits) out = out.sublist(0, maxBookHits);
  return BookSearch(out, google: gErr, openLibrary: olErr);
}

/// The earliest year any provider gave for the same work, so a reprint's date does not stand for the book's. The
/// month and day go with the year they came with.
void _adoptFirstPublished(List<BookHit> hits) {
  final dates = [for (final c in hits) (c.publishedYear, c.publishedMd)];
  for (var i = 0; i < hits.length; i++) {
    final same = [
      for (var j = 0; j < hits.length; j++)
        if (i == j ||
            normalizeWork(hits[i].title) == normalizeWork(hits[j].title) &&
                sharesAuthorToken(hits[i].author, hits[j].author))
          dates[j],
    ];
    var best = 0;
    for (final (y, _) in same) {
      if (y != 0 && (best == 0 || y < best)) best = y;
    }
    if (best == 0) continue;
    var md = hits[i].publishedYear == best ? hits[i].publishedMd : '';
    for (final (y, other) in same) {
      if (y == best) md = PartialDate.fuller(md, other);
    }
    hits[i]
      ..publishedYear = best
      ..publishedMd = md;
  }
}

List<BookHit> _rank(List<BookHit> hits, String title, String author) {
  final nt = normalizeWork(title), na = normalizeWork(author);
  int score(BookHit c) {
    var s = 0;
    final ct = normalizeWork(c.title);
    if (ct == nt) {
      s += 4;
    } else if (ct.startsWith(nt)) {
      s += 2;
    } else if (ct.contains(nt)) {
      s += 1;
    }
    if (na.isNotEmpty && normalizeWork(c.author).contains(na)) s += 3;
    if (c.coverUrl.isNotEmpty) s += 1;
    return s;
  }

  // stable: a tie keeps the suppliers' order
  final order = [for (var i = 0; i < hits.length; i++) i]
    ..sort((a, b) {
      final d = score(hits[b]) - score(hits[a]);
      return d != 0 ? d : a - b;
    });
  return [for (final i in order) hits[i]];
}

List<String> _union(List<String> a, List<String> b) {
  final seen = <String>{};
  final out = <String>[];
  for (final raw in [...a, ...b]) {
    final g = raw.trim();
    if (g.isNotEmpty && seen.add(g.toLowerCase())) out.add(g);
  }
  return out.length > _maxMergedGenres ? out.sublist(0, _maxMergedGenres) : out;
}

/// One ISBN names one book: the suppliers' half-records made into one.
List<BookHit> mergeSameBook(List<BookHit> hits) {
  if (hits.length < 2) return hits;
  final first = hits.first;
  final out = BookHit(
    source: first.source,
    sourceId: first.sourceId,
    title: first.title,
    author: first.author,
    isbn13: first.isbn13,
    description: first.description,
    publishedYear: first.publishedYear,
    publishedMd: first.publishedMd,
    genres: first.genres,
    coverUrl: first.coverUrl,
    series: first.series,
    seriesIndex: first.seriesIndex,
    subtitle: first.subtitle,
    publisher: first.publisher,
    pages: first.pages,
    googleId: first.googleId,
    openLibraryId: first.openLibraryId,
  );
  for (final c in hits.skip(1)) {
    if (c.publishedYear != 0 &&
        (out.publishedYear == 0 || c.publishedYear < out.publishedYear)) {
      out
        ..publishedYear = c.publishedYear
        ..publishedMd = c.publishedMd;
    } else if (c.publishedYear == out.publishedYear) {
      out.publishedMd = PartialDate.fuller(out.publishedMd, c.publishedMd);
    }
    if (c.description.length > out.description.length) {
      out.description = c.description;
    }
    if (c.author.length > out.author.length) out.author = c.author;
    if (out.coverUrl.isEmpty ||
        (c.source == 'google' && c.coverUrl.isNotEmpty)) {
      out.coverUrl = c.coverUrl;
    }
    if (c.source == 'openlibrary' && c.title.trim().isNotEmpty) {
      out.title = c.title;
    }
    if (out.isbn13.isEmpty) out.isbn13 = c.isbn13;
    if (c.series.isNotEmpty &&
        (out.series.isEmpty || (out.seriesIndex == 0 && c.seriesIndex != 0))) {
      out
        ..series = c.series
        ..seriesIndex = c.seriesIndex;
    }
    // Google describes the edition in hand, so it wins the edition's facts
    final google = c.source == 'google';
    if (c.publisher.isNotEmpty && (google || out.publisher.isEmpty)) {
      out.publisher = c.publisher;
    }
    if (c.pages != 0 && (google || out.pages == 0)) out.pages = c.pages;
    if (c.subtitle.isNotEmpty && (google || out.subtitle.isEmpty)) {
      out.subtitle = c.subtitle;
    }
    out.genres = _union(out.genres, c.genres);
    if (c.googleId.isNotEmpty) out.googleId = c.googleId;
    if (c.openLibraryId.isNotEmpty) out.openLibraryId = c.openLibraryId;
  }
  if (out.source.isEmpty || out.sourceId.isEmpty) {
    if (out.googleId.isNotEmpty) {
      out
        ..source = 'google'
        ..sourceId = out.googleId;
    } else if (out.openLibraryId.isNotEmpty) {
      out
        ..source = 'openlibrary'
        ..sourceId = out.openLibraryId;
    }
  }
  out.sources = _credit(out, hits);
  return [out];
}

/// Which candidate each of the merged record's fields came from, where that is not its primary.
Map<String, String> _credit(BookHit out, List<BookHit> hits) {
  String n(num v) => v == 0 ? '' : '$v';
  final fields = <String, String Function(BookHit)>{
    'title': (c) => c.title,
    'author': (c) => c.author,
    'description': (c) => c.description,
    'isbn': (c) => c.isbn13,
    'cover': (c) => c.coverUrl,
    'series': (c) => c.series,
    'subtitle': (c) => c.subtitle,
    'publisher': (c) => c.publisher,
    'published_year': (c) => n(c.publishedYear),
    'series_index': (c) => n(c.seriesIndex),
    'pages': (c) => n(c.pages),
  };
  final credit = <String, String>{};
  fields.forEach((field, of) {
    final v = of(out);
    if (v.isEmpty) return;
    var from = '';
    for (final c in hits) {
      if (of(c) == v && (from.isEmpty || c.source == out.source)) {
        from = c.source;
      }
    }
    if (from.isNotEmpty && from != out.source) credit[field] = from;
  });
  return credit;
}
