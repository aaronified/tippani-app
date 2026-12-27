// The years a birth, a death, a quote's date and a work's date take. The rule is the observable unit: a field says why
// it refuses a year, or takes it. Reading dates and saved dates are held by date_field_test.dart.
import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/text/partial_date.dart';
import 'package:tippani/widgets/date_field.dart';

void main() {
  void takes(DateSpec spec, List<PartialDate> yes, List<PartialDate> no) {
    for (final d in yes) {
      expect(spec.refusal(d), isNull, reason: d.stored);
    }
    for (final d in no) {
      expect(spec.refusal(d), isNotNull, reason: d.stored);
    }
  }

  test('born, died and said: 3000 BCE to 3000', () {
    for (final spec in [DateSpec.lived, DateSpec.said]) {
      takes(
        spec,
        const [PartialDate(3000), PartialDate(3000, bce: true)],
        const [PartialDate(3001), PartialDate(3001, bce: true)],
      );
    }
  });

  test('a work: 4000 BCE to 3000, to the day or only the year', () {
    takes(
      DateSpec.workDate,
      const [
        PartialDate(3000, month: 12, day: 31),
        PartialDate(4000, month: 3, bce: true),
      ],
      const [PartialDate(3001), PartialDate(4001, bce: true)],
    );
    takes(
      DateSpec.workYear,
      const [PartialDate(1938)],
      const [PartialDate(1938, month: 11)],
    );
  });
}
