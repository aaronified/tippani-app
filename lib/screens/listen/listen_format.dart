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

/// Time as the player shows it at [speed]: the same stretch of the book takes less time at 2x, and the
/// official app shows the time it will take.
double atSpeed(double seconds, double speed, {bool scale = true}) =>
    scale && speed > 0 ? seconds / speed : seconds;

/// `5h 20m left`-style length: hours and minutes, or minutes alone. The words come from the caller.
({int hours, int minutes}) hoursMinutes(double seconds) {
  final total = seconds.isFinite && seconds > 0 ? (seconds / 60).round() : 0;
  return (hours: total ~/ 60, minutes: total % 60);
}

/// The label on a jump button: `30s` below two minutes and `5m` from there, as the official app writes it.
String jumpLabel(int seconds) =>
    seconds < 120 ? '${seconds}s' : '${(seconds / 60).round()}m';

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
