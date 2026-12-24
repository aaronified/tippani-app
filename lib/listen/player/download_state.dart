/// What the native side says about the books on this phone for offline listening.
library;

enum DownloadStage { queued, downloading, done, failed, paused }

/// Why a download stopped, as the native side names it.
enum DownloadProblem { storage, network, unauthorised, wifi, other }

class DownloadItem {
  const DownloadItem({
    required this.itemId,
    this.title = '',
    this.author = '',
    this.stage = DownloadStage.queued,
    this.bytesDone = 0,
    this.bytesTotal = 0,
    this.bytesPerSecond = 0,
    this.tracks = 0,
    this.problem,
    this.narrator = '',
  });

  final String itemId, title, author, narrator;
  final DownloadStage stage;
  final int bytesDone, bytesTotal, tracks;

  /// How fast it is coming in right now, in bytes a second; 0 when it is not downloading.
  final int bytesPerSecond;
  final DownloadProblem? problem;

  bool get isDone => stage == DownloadStage.done;
  bool get isActive =>
      stage == DownloadStage.queued || stage == DownloadStage.downloading;

  /// Held until the phone is on Wi-Fi: the native side starts it again by itself.
  bool get isWaitingForWifi => !isDone && problem == DownloadProblem.wifi;

  /// 0 to 1, or 0 while the size is not known.
  double get fraction =>
      bytesTotal <= 0 ? 0 : (bytesDone / bytesTotal).clamp(0.0, 1.0);

  static int _i(Object? v) => v is num ? v.toInt() : 0;
  static String _s(Object? v) => v == null ? '' : '$v';

  static DownloadItem? fromMap(Object? raw) {
    if (raw is! Map) return null;
    final id = _s(raw['itemId']);
    if (id.isEmpty) return null;
    return DownloadItem(
      itemId: id,
      title: _s(raw['title']),
      author: _s(raw['author']),
      stage: switch (_s(raw['state'])) {
        'downloading' => DownloadStage.downloading,
        'done' => DownloadStage.done,
        'failed' => DownloadStage.failed,
        'paused' => DownloadStage.paused,
        _ => DownloadStage.queued,
      },
      bytesDone: _i(raw['bytesDone']),
      bytesTotal: _i(raw['bytesTotal']),
      bytesPerSecond: _i(raw['bytesPerSecond']),
      tracks: _i(raw['tracks']),
      problem: switch (_s(raw['error'])) {
        '' => null,
        'storage' => DownloadProblem.storage,
        'network' => DownloadProblem.network,
        'unauthorised' => DownloadProblem.unauthorised,
        'wifi' => DownloadProblem.wifi,
        _ => DownloadProblem.other,
      },
      narrator: _s(raw['narrator']),
    );
  }

  /// The whole list the native side sends; anything that is not a download is skipped.
  static List<DownloadItem> listFrom(Object? raw) => [
    if (raw is List)
      for (final m in raw) ?fromMap(m),
  ];
}
