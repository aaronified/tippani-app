import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/library/work_filters.dart';
import 'package:tippani/library/work_rating.dart';

// The Suggested lens ("well rated, unread") is built on what the sites say of a book, as the server sends it
// (`provider_ratings` on a book row, Tippani ADR-0963). This knows that row's shape and nothing else of the server.

int _n = 0;

Work _book(String title, Map<String, Object?> row) => Work(
  id: ++_n,
  kind: WorkKind.book,
  title: title,
  creator: '',
  year: 2000,
  language: '',
  createdAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
  details: WorkDetails.fromServer(row),
);

Map<String, Object?> _row({
  String status = '',
  List<Map<String, Object?>> sites = const [],
  int own = 0,
}) => {
  'status': status,
  'provider_ratings': sites,
  'ratings': {
    'book': {'own': own, 'inherited': null},
    'audio': {'own': 0, 'inherited': null},
  },
};

Map<String, Object?> _site(String p, double v, int scale, [int count = 0]) => {
  'provider': p,
  'value': v,
  'scale': scale,
  'count': count,
  'source': 'grimmory',
};

void main() {
  final loved = _book('Loved', _row(sites: [_site('goodreads', 4.4, 5, 900)]));
  final lovedOutOfTen = _book(
    'Out of ten',
    _row(sites: [_site('douban', 8.6, 10)]),
  );
  final meh = _book('Meh', _row(sites: [_site('goodreads', 3.1, 5, 900)]));
  final started = _book(
    'Started',
    _row(status: 'reading', sites: [_site('goodreads', 4.6, 5, 10)]),
  );
  final unrated = _book('Unrated', _row());
  final ownOnly = _book('Own five, no sites', _row(own: 10));
  final all = [loved, lovedOutOfTen, meh, started, unrated, ownOnly];

  List<String> suggested() => [
    for (final w in WorkLens.wellRatedUnread.filters.apply(
      all,
      WorkFormSets.none,
    ))
      w.title,
  ];

  test(
    'the lens offers unread books the sites rate 4.0 and up, on either scale',
    () {
      expect(suggested(), ['Loved', 'Out of ten']);
    },
  );

  test('the reader\'s own rating does not make a book suggested', () {
    expect(suggested(), isNot(contains('Own five, no sites')));
  });

  test('the sites are not read as the reader\'s rating', () {
    expect(loved.details.rating, 0);
    expect(loved.details.bookRating, isNull);
    expect(WorkFilters.ratingOf(loved), 0);
  });

  test('many ratings outweigh few where the sites disagree', () {
    final w = _book(
      'Split',
      _row(
        sites: [_site('goodreads', 4.8, 5, 5000), _site('amazon', 2.0, 5, 10)],
      ),
    );
    expect(
      WorkFilters.ratingOf(w, RatingScope.community),
      inInclusiveRange(9, 10),
    );
  });

  test('what the sites say survives being stored and read back', () {
    final again = WorkDetails.fromJson(loved.details.toJson());
    expect(again.providerRatings, loved.details.providerRatings);
    expect(again.sameShelf(loved.details), isTrue);
  });

  test('a server that sends none leaves what the phone holds', () {
    final kept = loved.details.withShelf(ServerShelf.read({'status': ''}));
    expect(
      WorkFilters.ratingOf(
        Work(
          id: 99,
          kind: WorkKind.book,
          title: 'x',
          creator: '',
          year: 1,
          language: '',
          createdAt: DateTime.utc(2026),
          updatedAt: DateTime.utc(2026),
          details: kept,
        ),
        RatingScope.community,
      ),
      9,
    );
  });
}
