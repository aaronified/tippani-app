/// The version handshake with a Tippani server.
///
/// An installed app and the server on a NAS update on separate schedules, so one is sooner or later
/// older than the other. `GET /capabilities` needs no credential and answers an `api_revision`
/// integer, so the app can say so plainly before it holds a token instead of failing halfway through
/// a save (Tippani ADR-0931 records why this check carries the contract between two repositories).
library;

import '../harness/version.dart' as build;

/// The API revision this build of the app was written against. Raise it when the app starts
/// depending on something a later revision added.
const int builtForRevision = 9;

/// The oldest server revision this app still works with. Device tokens and pairing arrived in
/// revision 1; raise it as screens come to need more, and the app will refuse an older server by
/// name rather than call a route it does not have.
const int minServerRevision = 1;

class Capabilities {
  const Capabilities({
    required this.version,
    required this.apiRevision,
    required this.minClientRevision,
    required this.features,
    this.incrementalSync,
    this.minAppVersion,
  });

  /// The server's own version string, for display.
  final String version;

  /// Increments when the API gains something a client can depend on.
  final int apiRevision;

  /// The oldest client revision the server still serves correctly.
  final int minClientRevision;

  /// Named capabilities, stable once published, so a screen can light up or hide on a string rather
  /// than probing for a 404.
  final Set<String> features;

  /// The version of the change feed `GET /sync/changes` speaks (`incremental_sync`), or null for a server that has none
  /// (Tippani ADR-0950; the app's side is ADR-0073).
  final int? incrementalSync;

  /// The lowest version of this app the server still serves (`min_app_version`, Tippani ADR-0979), as `x.y.z`, or null
  /// when the server names none: an older server, or a value that is not a version, which is read as no minimum rather
  /// than as a reason to refuse a server that may well work.
  final String? minAppVersion;

  bool has(String feature) => features.contains(feature);

  /// Whether the server holds the reader's ratings of a book and of its audiobook, and the ratings Grimmory and
  /// Audiobookshelf hold (`ratings`, Tippani ADR-0954; the app's ADR-0075).
  bool get hasRatings => has('ratings');

  /// Reads the server's JSON. Returns null for anything that is not a capabilities answer, so a web
  /// page or some other service at that address is "not a Tippani server" and not a crash.
  static Capabilities? fromJson(Object? json) {
    if (json is! Map) return null;
    final revision = json['api_revision'];
    if (revision is! int) return null;
    final min = json['min_client_revision'];
    final features = json['features'];
    return Capabilities(
      version: json['version'] is String ? json['version'] as String : '',
      apiRevision: revision,
      minClientRevision: min is int ? min : 1,
      features: features is List
          ? features.whereType<String>().toSet()
          : <String>{},
      incrementalSync: json['incremental_sync'] is int
          ? json['incremental_sync'] as int
          : null,
      minAppVersion: _version(json['min_app_version']),
    );
  }
}

enum Compatibility {
  /// The app and the server can talk.
  ok,

  /// The server is older than this app needs. The reader updates the server.
  serverTooOld,

  /// The server has moved past what this app can speak. The reader updates the app.
  appTooOld,
}

Compatibility compatibilityOf(
  Capabilities server, {
  int builtFor = builtForRevision,
  int minServer = minServerRevision,
  String app = build.appVersion,
}) {
  if (server.apiRevision < minServer) return Compatibility.serverTooOld;
  if (builtFor < server.minClientRevision) return Compatibility.appTooOld;
  if (appIsBelowMinimum(server, app: app)) return Compatibility.appTooOld;
  return Compatibility.ok;
}

/// Whether [server] names a lowest app version (`min_app_version`) above [app], this build's own version.
bool appIsBelowMinimum(Capabilities server, {String app = build.appVersion}) {
  final min = server.minAppVersion;
  if (min == null || parseVersion(app) == null) return false;
  return compareVersions(app, min) < 0;
}

/// A version written `x.y.z` (or `x.y`, or `x`, with an optional leading `v`) as its three numbers, or null for anything
/// else: a server's answer is never trusted to be well formed.
List<int>? parseVersion(Object? value) {
  if (value is! String) return null;
  final m = RegExp(r'^v?(\d{1,9})(?:\.(\d{1,9}))?(?:\.(\d{1,9}))?$')
      .firstMatch(value.trim());
  if (m == null) return null;
  return [for (var i = 1; i <= 3; i++) int.parse(m.group(i) ?? '0')];
}

/// Below zero when [a] is the older version, zero when they are the same, above zero when [a] is newer. Both must be
/// versions ([parseVersion]); one that is not counts as 0.0.0.
int compareVersions(String a, String b) {
  final x = parseVersion(a) ?? const [0, 0, 0];
  final y = parseVersion(b) ?? const [0, 0, 0];
  for (var i = 0; i < 3; i++) {
    if (x[i] != y[i]) return x[i].compareTo(y[i]);
  }
  return 0;
}

String? _version(Object? value) => parseVersion(value) == null
    ? null
    : (value as String).trim().replaceFirst(RegExp('^v'), '');

/// The version of the change feed this build reads. A server that numbers its feed differently is synced the old way,
/// by reading every list: a feed whose shape changed would be misread, and the old way still works on every server.
const int incrementalSyncProtocol = 1;

/// Whether [server] offers the change feed this app speaks (`GET /sync/changes`, ADR-0073): the feature named AND the
/// feed's own version this build reads. Null (not asked yet) or an older server: no.
bool serverHasIncrementalSync(Capabilities? server) =>
    server != null &&
    server.has('incremental-sync') &&
    server.incrementalSync == incrementalSyncProtocol;

/// The first server release with the date sweep (the job `dates`, Tippani ADR-0993).
const dateSweepRelease = '3.25.0';

/// Whether [server] has the date sweep. It names no feature and raised no API revision, so the release is what tells;
/// a build that names no release (`dev`) is taken not to have it, so that no button is drawn that would be refused.
bool serverHasDateSweep(Capabilities? server) {
  final release = RegExp(r'^v?\d+\.\d+\.\d+')
      .stringMatch(server?.version ?? '');
  return release != null && compareVersions(release, dateSweepRelease) >= 0;
}

/// Whether [server] can send a cover small (`GET /covers/{file}?w=N`, Tippani ADR-0951). An older server ignores `w`
/// and sends the original, so a small download is only counted on when this says so.
bool serverHasCoverThumbnails(Capabilities? server) =>
    server != null && server.has('cover-thumbnails');
