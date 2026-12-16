import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/library/era_bands.dart';

List<int> _n(int year, int count) => List.filled(count, year);

void main() {
  test(
    'a year is in its century, and years before 1 CE count back from it',
    () {
      expect(spanOf(1850, 100), const EraBand(1800, 1899));
      expect(spanOf(1800, 100), const EraBand(1800, 1899));
      expect(
        spanOf(42, 100),
        const EraBand(1, 99),
        reason: 'there is no year 0',
      );
      expect(spanOf(100, 100), const EraBand(100, 199));
      expect(spanOf(-1, 100), const EraBand(-100, -1));
      expect(spanOf(-100, 100), const EraBand(-100, -1));
      expect(spanOf(-101, 100), const EraBand(-200, -101));
      expect(spanOf(1957, 10), const EraBand(1950, 1959));
    },
  );

  test('a century with enough works is a band of its own', () {
    expect(eraBands([..._n(1805, 3), ..._n(1920, 4), ..._n(2005, 5)]), const [
      EraBand(1800, 1899),
      EraBand(1900, 1999),
      EraBand(2000, 2099),
    ]);
  });

  test('thin centuries join, and a stretch that is all joined is the era', () {
    expect(eraBands([1805, 1850, 1920, 2001]), [EraBand.modern]);
    // 1500s and 1600s are thin and join; 1700s has enough and stays
    expect(eraBands([1505, 1650, 1660, ..._n(1750, 3)]), const [
      EraBand(1500, 1699),
      EraBand(1700, 1799),
    ]);
  });

  test('a join goes to the thinner neighbour and never over an era edge', () {
    // 400s is alone in Ancient and 500s alone in Medieval: neither can join the other
    expect(eraBands([450, 550]), const [EraBand(400, 499), EraBand(500, 599)]);
  });

  test(
    'a century that is too full is cut into decades, thin decades joined',
    () {
      final bands = eraBands([
        ..._n(1951, 10),
        ..._n(1962, 10),
        ..._n(1973, 1),
        ..._n(1984, 6),
      ]);
      expect(bands, const [
        EraBand(1950, 1959),
        EraBand(1960, 1969),
        EraBand(1970, 1989),
      ]);
    },
  );

  test('years before 1 CE are bands too', () {
    expect(eraBands([..._n(-700, 3), ..._n(-400, 3), ..._n(180, 3)]), const [
      EraBand(-700, -601),
      EraBand(-400, -301),
      EraBand(100, 199),
    ]);
  });

  test('a band is kept as its years and read back', () {
    for (final b in [const EraBand(-100, -1), EraBand.modern, EraBand.noYear]) {
      expect(EraBand.fromKey(b.key), b);
    }
    expect(EraBand.fromKey('nonsense'), isNull);
  });
}
