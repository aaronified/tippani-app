/// How times are written on the listening screens. Pure, so every rule is tested.
library;

/// `1:05:09` or `5:09`: a clock reading. Negative and non-finite values read as zero.
String clock(double seconds) {
  final total = seconds.isFinite && seconds > 0 ? seconds.floor() : 0;
  final h = total ~/ 3600;
  final m = (total % 3600) ~/ 60;
  final s = total % 60;
  String two(int n) => n.toString().padLeft(2, '0');
  return h > 0 ? '$h:${two(m)}:${two(s)}' : '$m:${two(s)}';
}

/// The time left, as the players write it: `-12:04`, and `0:00` at the end, where `-0:00` would be no time at all.
String remainingClock(double seconds) {
  final left = clock(seconds);
  return left == clock(0) ? left : '-$left';
}

/// Time as the player shows it at [speed]: the same stretch of the book takes less time at 2x, and the
/// official app shows the time it will take.
double atSpeed(double seconds, double speed, {bool scale = true}) =>
    scale && speed > 0 ? seconds / speed : seconds;

/// How the app's words are looked up: `context.tr`, or a test's own table.
typedef Words = String Function(String token, [Map<String, Object?>? args]);

/// An amount of time, written one way wherever the app writes one: `45 s` below two minutes, `5 min` below an hour,
/// then `2 h 5 min`, or `12 h` on the hour. A book's length, a jump, the sleep timer's countdown. A place in the book
/// is a [clock] reading instead: the two answer different questions, and each is written one way.
String spanWords(Words tr, double seconds) {
  final total = seconds.isFinite && seconds > 0 ? seconds.round() : 0;
  if (total < 120) return tr('app.listen.seconds_short', {'n': total});
  final minutes = (total / 60).round();
  if (minutes < 60) return tr('app.listen.minutes_short', {'n': minutes});
  final h = minutes ~/ 60;
  final m = minutes % 60;
  return m == 0
      ? tr('app.listen.hours_short', {'n': h})
      : tr('app.listen.length', {'hours': h, 'minutes': m});
}

/// The label on a jump button: a jump is an amount of time, so it is written as [spanWords] writes one.
String jumpLabel(Words tr, int seconds) => spanWords(tr, seconds.toDouble());

/// A speed as the player writes it: `1.2x`, `1x`.
String speedLabel(double speed) {
  final r = (speed * 10).round() / 10;
  return '${r == r.roundToDouble() ? r.round() : r}x';
}

/// The note a new bookmark starts with: the date and time, `Nov 28, 2026 14:05`.
String bookmarkDefaultTitle(DateTime now) {
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  String two(int n) => n.toString().padLeft(2, '0');
  return '${months[now.month - 1]} ${two(now.day)}, ${now.year} '
      '${two(now.hour)}:${two(now.minute)}';
}

/// Which chapter holds [position], or -1. A position past the last chapter's end is in the last.
int chapterAt(List<({double start, double end})> chapters, double position) {
  if (chapters.isEmpty) return -1;
  for (var i = 0; i < chapters.length; i++) {
    if (position >= chapters[i].start && position < chapters[i].end) return i;
  }
  return position >= chapters.last.end ? chapters.length - 1 : 0;
}

/// A size as people read it: `640 KB`, `12.4 MB`, `1.2 GB`.
String bytesLabel(int bytes) {
  if (bytes < 1024) return '$bytes B';
  const units = ['KB', 'MB', 'GB', 'TB'];
  var v = bytes / 1024;
  var i = 0;
  while (v >= 1024 && i < units.length - 1) {
    v /= 1024;
    i++;
  }
  final text = v >= 100 ? v.toStringAsFixed(0) : v.toStringAsFixed(1);
  return '$text ${units[i]}';
}

/// A download's speed in megabytes a second ("12.4 MB/s", "0.78 MB/s").
String rateLabel(int bytesPerSecond) {
  final mb = bytesPerSecond / (1024 * 1024);
  return '${mb >= 10 ? mb.toStringAsFixed(1) : mb.toStringAsFixed(2)} MB/s';
}
