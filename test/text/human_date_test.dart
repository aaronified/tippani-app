import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/text/human_date.dart';

void main() {
  test('a date kept to the year, the month or the day reads as a person '
      'says it', () {
    expect(humanPartialDate('1913'), '1913');
    expect(humanPartialDate('1913-11'), 'November 1913');
    expect(humanPartialDate('1913-11-02'), '2 November 1913');
    expect(humanPartialDate('about 1600'), 'about 1600');
  });

  test(
    'a moment the server keeps reads as a day, with its time when asked',
    () {
      final now = DateTime(2026, 12, 19);
      expect(humanStamp('2020-01-01 00:00:00', now: now), '1 January 2020');
      expect(
        humanStamp('2026-12-18 03:00:00', withTime: true, now: now),
        '18 December 2026, 03:00',
      );
    },
  );

  test('the epoch\'s zero and a year far ahead are left unsaid', () {
    final now = DateTime(2026, 12, 19);
    expect(humanStamp('1970-01-01 00:00:00', now: now), isNull);
    expect(humanStamp('2999-12-31 23:59:59', now: now), isNull);
    expect(humanStamp('', now: now), isNull);
  });
}
