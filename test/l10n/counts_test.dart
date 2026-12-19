import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/l10n/l10n.dart';

/// A count reads the same on every screen: one plural rule ("1 work", "2 works") and one way of writing the
/// number ("11,034"), while a year, a page or a port keeps its plain digits.
void main() {
  test('a count is written with a comma between thousands', () {
    expect(countText(7), '7');
    expect(countText(999), '999');
    expect(countText(1000), '1,000');
    expect(countText(11034), '11,034');
    expect(countText(123456), '123,456');
    expect(countText(1234567), '1,234,567');
    expect(countText(-2000), '-2,000');
  });

  test('one thing is said in the singular, and many with their comma', () {
    expect(countWords('work', 1), '1 work');
    expect(countWords('work', 2000), '2,000 works');
    expect(countWords('quote', 11034), '11,034 quotes');
    expect(trn('app.stats.n_days', 1), '1 day');
    expect(trn('app.stats.n_days', 9999), '9,999 days');
  });

  test('a count in a sentence takes the comma; a year in one does not', () {
    expect(
      tx('app.works_view.n_of_total_works', {'n': 999, 'total': 2000}),
      '999 of 2,000 works',
    );
    // a count that travelled as a string, the way tok() carries it
    expect(tx(tok('settings.changed.count', {'n': 1234})), '1,234 changed');
    expect(fill('{year}', {'year': 1854}), '1854');
  });
}
