import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/account/preferences.dart';
import 'package:tippani/account/prefs_effects.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/library/series_suggestions.dart';

int _n = 0;

Work _b(
  String title,
  String creator, {
  String series = '',
  int? year,
  WorkKind kind = WorkKind.book,
}) => Work(
  id: ++_n,
  kind: kind,
  title: title,
  creator: creator,
  year: year,
  language: '',
  createdAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
  details: WorkDetails(series: series),
);

void main() {
  tearDown(() => PrefsEffects.apply(ServerPrefs.empty));

  test('with the comma off, as the server does for Last, First libraries, that order is one author', () {
    PrefsEffects.apply(ServerPrefs({'creditSeparators': 'semicolon,amp,and'}));
    final s = findSeriesSuggestions([
      _b('Arsène Lupin, gentleman-cambrioleur', 'Maurice Leblanc'),
      _b('Arsène Lupin contre Herlock Sholmès', 'Leblanc, Maurice'),
      _b('Arsène Lupin: The Hollow Needle', 'Leblanc, Maurice'),
    ]);
    expect(s, hasLength(1));
    PrefsEffects.apply(ServerPrefs.empty);
    expect(
      findSeriesSuggestions([
        _b('Arsène Lupin, gentleman-cambrioleur', 'Maurice Leblanc'),
        _b('Arsène Lupin contre Herlock Sholmès', 'Leblanc, Maurice'),
        _b('Arsène Lupin: The Hollow Needle', 'Leblanc, Maurice'),
      ]),
      isEmpty,
      reason: 'with the comma on, "Leblanc, Maurice" is two people and the first is Leblanc',
    );
  });
  final lupin = [
    _b('Arsène Lupin, gentleman-cambrioleur', 'Maurice Leblanc', year: 1907),
    _b('Arsène Lupin contre Herlock Sholmès', 'Maurice Leblanc', year: 1908),
    _b('Arsène Lupin: The Hollow Needle', 'maurice  LEBLANC', year: 1909),
  ];

  test('three books by one author that open with one name are a series, named from the titles', () {
    final s = findSeriesSuggestions([...lupin, _b('813', 'Maurice Leblanc')]);
    expect(s, hasLength(1));
    expect(s.single.name, 'Arsène Lupin');
    expect(s.single.works.map((w) => w.title), isNot(contains('813')));
    expect(s.single.numbers.values.toList(), [1, 2, 3]);
  });

  test('the author must agree too: the same opening under different authors is not a series', () {
    final s = findSeriesSuggestions([
      _b('Death of a Salesman', 'Arthur Miller'),
      _b('Death in Venice', 'Thomas Mann'),
      _b('Death on the Nile', 'Agatha Christie'),
    ]);
    expect(s, isEmpty);
  });

  test('two books are not enough, unless one is already in the series', () {
    final two = lupin.take(2).toList();
    expect(findSeriesSuggestions(two), isEmpty);
    final withOne = [
      _b(
        'Arsène Lupin, gentleman-cambrioleur',
        'Maurice Leblanc',
        series: 'Arsène Lupin #4',
      ),
      two.last,
    ];
    final s = findSeriesSuggestions(withOne).single;
    expect(s.toChange.map((w) => w.title), [
      'Arsène Lupin contre Herlock Sholmès',
    ]);
    expect(
      s.numbers[s.toChange.single.id],
      1,
      reason: 'the next free number, and 4 is taken',
    );
  });

  test('a book already in another series is left out, and a series that is complete is not offered', () {
    final other = [
      lupin[0],
      lupin[1],
      _b(
        'Arsène Lupin the Third',
        'Maurice Leblanc',
        series: 'Something Else #2',
      ),
    ];
    expect(findSeriesSuggestions(other), isEmpty);
    final done = [
      for (final w in lupin) _b(w.title, w.creator, series: 'Arsène Lupin #1'),
    ];
    expect(findSeriesSuggestions(done), isEmpty);
  });

  test('a dismissed suggestion is not offered again, and films are never suggested', () {
    final s = findSeriesSuggestions(lupin).single;
    expect(findSeriesSuggestions(lupin, dismissed: {s.key}), isEmpty);
    expect(
      findSeriesSuggestions([
        for (final w in lupin) _b(w.title, w.creator, kind: WorkKind.film),
      ]),
      isEmpty,
    );
  });
}
