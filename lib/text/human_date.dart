import '../l10n/l10n.dart';

/// Dates as a person reads them, in the app's language: "18 December 2026", "November 1913", "1913". One place, so the
/// Home date line, a quote's noted date, the bin and the admin screens do not each print the ISO string the server
/// keeps ("2026-12-18", "2020-01-01 00:00:00").

String _month(int m) => tx('vocab.month.$m.label');

/// A day: "18 December 2026".
String humanDay(DateTime d) => tx('common.date.full.label', {
  'day': d.day,
  'month': _month(d.month),
  'year': d.year,
});

/// A day and its time: "18 December 2026, 03:00".
String humanDayTime(DateTime d) => tx('app.date.day_at_time', {
  'date': humanDay(d),
  'time':
      '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}',
});

/// A date the reader kept at the precision they knew it: "1913", "1913-11" or "1913-11-02", read back as "1913",
/// "November 1913" or "2 November 1913". Anything else (a reader's own "about 1600") is printed as they typed it.
String humanPartialDate(String raw) {
  final s = raw.trim();
  final m = RegExp(r'^(-?\d{1,4})(?:-(\d{1,2})(?:-(\d{1,2}))?)?$')
      .firstMatch(s);
  if (m == null) return s;
  final year = int.parse(m.group(1)!);
  final month = m.group(2) == null ? null : int.parse(m.group(2)!);
  final day = m.group(3) == null ? null : int.parse(m.group(3)!);
  if (month == null) return '$year';
  if (month < 1 || month > 12) return s;
  if (day == null) {
    return tx('common.date.month-year.label', {
      'month': _month(month),
      'year': year,
    });
  }
  if (day < 1 || day > 31) return s;
  return tx('common.date.full.label', {
    'day': day,
    'month': _month(month),
    'year': year,
  });
}

/// Whether [d] can be a real moment in a library's life: not the Unix epoch's zero (what a missing time becomes) nor
/// a date years ahead of [now] (a clock or a row gone wrong). Such a date is left unsaid rather than printed.
bool plausibleStamp(DateTime d, {DateTime? now}) {
  final today = now ?? DateTime.now();
  return d.year >= 1980 && d.isBefore(today.add(const Duration(days: 366)));
}

/// A moment the server keeps as text ("2020-01-01 00:00:00", "2026-12-18T03:00:00Z"), read for a person: the day, and
/// the time when [withTime]. Null when it is not a plausible moment (see [plausibleStamp]), so the screen can leave it
/// out; text that is not a date at all comes back as it is.
String? humanStamp(String raw, {bool withTime = false, DateTime? now}) {
  final s = raw.trim();
  if (s.isEmpty) return null;
  final parsed = DateTime.tryParse(s);
  if (parsed == null) return s;
  final d = parsed.isUtc ? parsed.toLocal() : parsed;
  if (!plausibleStamp(d, now: now)) return null;
  return withTime ? humanDayTime(d) : humanDay(d);
}
