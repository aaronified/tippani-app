/// A date as far as the reader knows it: a year, a month of a year, or a day, before or after the common era, and
/// whether it is only about right. Pure: the field that takes one is `widgets/date_field.dart`, and the words it is
/// shown in are `human_date.dart`'s.
///
/// Kept as the server keeps it, `YYYY[-MM[-DD]]` with a leading "-" before the common era ([stored]). A person's and a
/// character's born and died have no circa column, so theirs keeps "c. " in front ([lived]).
library;

enum DatePrecision { year, month, day }

class PartialDate {
  const PartialDate(
    this.year, {
    this.month,
    this.day,
    this.bce = false,
    this.circa = false,
  });

  /// Always positive: there is no year 0, and [bce] says which side of it.
  final int year;
  final int? month, day;
  final bool bce, circa;

  DatePrecision get precision => month == null
      ? DatePrecision.year
      : day == null
      ? DatePrecision.month
      : DatePrecision.day;

  /// The year as the server's integer columns keep it: negative before the common era.
  int get signedYear => bce ? -year : year;

  static String _two(int n) => n.toString().padLeft(2, '0');

  String get stored => [
    '${bce ? '-' : ''}${year.toString().padLeft(4, '0')}',
    if (month != null) _two(month!),
    if (month != null && day != null) _two(day!),
  ].join('-');

  String get lived => circa ? 'c. $stored' : stored;

  /// As the field shows it for changing: day first, "10/11/1938", "11/1938" or "1938". The era and "about" are the
  /// field's switches, not characters.
  String get typed => [
    if (month != null && day != null) _two(day!),
    if (month != null) _two(month!),
    '$year',
  ].join('/');

  PartialDate copyWith({bool? bce, bool? circa}) => PartialDate(
    year,
    month: month,
    day: day,
    bce: bce ?? this.bce,
    circa: circa ?? this.circa,
  );

  /// How many days a month has. Before the common era February's length goes by the year's own number, as the server
  /// and the web count it, so that no date taken here is refused at a sync.
  static int daysIn(int year, int month) {
    if (month == 2) {
      return year % 4 == 0 && (year % 100 != 0 || year % 400 == 0) ? 29 : 28;
    }
    return const [4, 6, 9, 11].contains(month) ? 30 : 31;
  }

  /// The month and day alone as the server keeps them beside a work's year (its ADR-0993): "", "11" or "11-10".
  String get monthDay => [
    if (month != null) _two(month!),
    if (month != null && day != null) _two(day!),
  ].join('-');

  /// A work's year (negative before the common era) with the month and day kept beside it; null with no year. A month
  /// and day the year does not have are left out.
  static PartialDate? ofWork(int? year, String monthDay, {bool circa = false}) {
    if (year == null || year == 0) return null;
    final md = isMonthDay(monthDay, year) ? monthDay.split('-') : const [''];
    return PartialDate(
      year.abs(),
      month: int.tryParse(md[0]),
      day: md.length > 1 ? int.parse(md[1]) : null,
      bce: year < 0,
      circa: circa,
    );
  }

  /// A year and its month and day as one partial date, "-0399-03-04" or "1938-11", and "" with no month: how a check
  /// shows the pair and takes it back, so that a month and day never travel without their year (the server's workDate).
  static String workDate(int? year, String md) =>
      md.isEmpty ? '' : ofWork(year, md)?.stored ?? '';

  static final _monthDay = RegExp(r'^\d{2}(-\d{2})?$');

  /// Whether [md] is a month, or a month and day, that [year] has: the server's own test before it keeps one.
  static bool isMonthDay(String md, int year) {
    if (year == 0 || !_monthDay.hasMatch(md)) return false;
    final month = int.parse(md.substring(0, 2));
    if (month < 1 || month > 12) return false;
    if (md.length == 2) return true;
    final day = int.parse(md.substring(3));
    return day >= 1 && day <= daysIn(year.abs(), month);
  }

  static final _supplied = RegExp(
    r'^\s*(\d{4})(?:-(\d{2})(?:-(\d{2}))?)?(?:[T ].*)?\s*$',
  );

  /// The month and day a supplier's date ("1954-07-29", "1954-07") gives for [year], as far as it goes and never
  /// further: "" for a bare year, for another year's date, and for a month the calendar lacks (the server's MonthDay).
  static String monthDayIn(String supplied, int year) {
    final m = _supplied.firstMatch(supplied);
    if (m == null || m[2] == null) return '';
    if (year == 0 || int.parse(m[1]!) != year) return '';
    if (!isMonthDay(m[2]!, year)) return '';
    final full = '${m[2]}-${m[3]}';
    return m[3] != null && isMonthDay(full, year) ? full : m[2]!;
  }

  /// The fuller of two answers about one year: a day over a month, a month over nothing.
  static String fuller(String a, String b) => b.length > a.length ? b : a;

  static final _parts = RegExp(r'^(\d+)(?:([/.\-])(\d+)(?:\2(\d+))?)?$');

  /// The numbers in [text] by the shapes a date is written in: YYYY, MM/YYYY, DD/MM/YYYY (day first), YYYY-MM and
  /// YYYY-MM-DD, with "." or "-" read as "/" where the year's place is plain. Null when it is none of them. The
  /// numbers are not checked against a calendar.
  static ({int year, int? month, int? day})? split(String text) {
    final m = _parts.firstMatch(text);
    if (m == null) return null;
    final a = m[1]!, divider = m[2], b = m[3], c = m[4];
    if (b == null) {
      return a.length > 4 ? null : (year: int.parse(a), month: null, day: null);
    }
    final last = c ?? b;
    final yearFirst =
        (a.length >= 3 && a.length <= 4 && last.length <= 2) ||
        (a.length <= 2 && last.length <= 2 && divider == '-');
    final year = yearFirst ? a : last;
    if (year.length > 4) return null;
    if (c == null) {
      final month = yearFirst ? b : a;
      if (month.length > 2) return null;
      return (year: int.parse(year), month: int.parse(month), day: null);
    }
    final day = yearFirst ? c : a;
    if (day.length > 2 || b.length > 2) return null;
    return (year: int.parse(year), month: int.parse(b), day: int.parse(day));
  }

  static final _about = RegExp(
    r'^(?:circa\s+|ca\.?\s+|c\.\s*|~\s*)',
    caseSensitive: false,
  );
  static final _era = RegExp(
    r'\s*(b\.?\s*c\.?(?:\s*e\.?)?|a\.?\s*d\.?|c\.?\s*e\.?)\.?$',
    caseSensitive: false,
  );

  /// A date as something kept it: the server's form, or what a reader or another program wrote ("c. 1881",
  /// "384 BCE", "-375", "10/11/1938"). Null for anything else, and for a day that never was: such a value is shown
  /// as it is kept and never rewritten unless the reader changes it.
  static PartialDate? read(String kept) {
    var s = kept.trim();
    final about = _about.firstMatch(s);
    if (about != null) s = s.substring(about.end).trim();
    var bce = false;
    final era = _era.firstMatch(s);
    if (era != null) {
      bce = era[1]!.toLowerCase().startsWith('b');
      s = s.substring(0, era.start).trim();
    }
    if (s.startsWith('-')) {
      if (era != null) return null;
      bce = true;
      s = s.substring(1);
    }
    final n = split(s);
    if (n == null || n.year == 0) return null;
    final month = n.month, day = n.day;
    if (month != null && (month < 1 || month > 12)) return null;
    if (day != null && (day < 1 || day > daysIn(n.year, month!))) {
      return null;
    }
    return PartialDate(
      n.year,
      month: month,
      day: day,
      bce: bce,
      circa: about != null,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is PartialDate &&
      other.year == year &&
      other.month == month &&
      other.day == day &&
      other.bce == bce &&
      other.circa == circa;

  @override
  int get hashCode => Object.hash(year, month, day, bce, circa);
}
