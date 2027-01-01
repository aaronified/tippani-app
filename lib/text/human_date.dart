import '../l10n/l10n.dart';
import 'partial_date.dart';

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

/// A date the reader kept, in words: "1913", "November 1913", "2 November 1913", "c. 375 BCE". The one formatter for
/// every stored date on a screen, whichever way it was written ([PartialDate.read]); [circa] is for a value whose
/// "about" is kept beside it. Anything else (a reader's own "Third Age 2968") is printed as they typed it.
String humanPartialDate(String raw, {bool circa = false}) {
  final d = PartialDate.read(raw);
  return d == null ? raw.trim() : dateWords(d, circa: circa);
}

/// [humanPartialDate] for a date already read.
String dateWords(PartialDate d, {bool circa = false}) {
  final year = d.bce ? tx('app.year.bce', {'year': d.year}) : '${d.year}';
  final date = d.month == null
      ? year
      : d.day == null
      ? tx('common.date.month-year.label', {
          'month': _month(d.month!),
          'year': year,
        })
      : tx('common.date.full.label', {
          'day': d.day!,
          'month': _month(d.month!),
          'year': year,
        });
  return circa || d.circa ? tx('app.detail.circa_short', {'year': date}) : date;
}

/// A work's year, kept as a number that is negative before the common era: "400 BCE" for -400, and "c. " before it
/// when the reader said it is a guess.
String yearText(int year, {bool circa = false}) =>
    dateWords(PartialDate(year.abs(), bce: year < 0), circa: circa);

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
