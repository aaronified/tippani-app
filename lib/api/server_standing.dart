/// Where this phone stands with its Tippani server, answered in one place (issue #253, ADR-0123).
///
/// Every screen that says something about the server (the Settings card, the server rows, Audiobooks, the screens
/// that set a server feature up) asks here rather than reading the pieces itself, so two of them cannot disagree: a
/// card saying "Connected" over a row saying "Update your Tippani server", or "Pair this phone" beside "Connected".
library;

import 'abs_gateway.dart';
import 'capabilities.dart';
import 'grimmory_gateway.dart';
import 'koreader_gateway.dart';
import 'offline_cache.dart';
import 'speech_models.dart';

/// A server feature the app offers a screen or a row for, and the first Tippani server release that has it.
///
/// Whether a server HAS the feature is always its own `features` list (or, for translation, whose name the list carries
/// only while it is switched on, its API revision as well): the server says what it can do. The release is the app's own
/// knowledge, read from the server's tags, and is used only to say which version to update to. The server keeps no
/// such table and a server too old for a feature cannot name the release that brings it (Tippani ADR-0979), so this
/// is the one place it is written; a sentence that names a version takes it from here.
enum ServerFeature {
  audiobookshelf(feature: absGatewayFeature, since: '3.12'),
  speechModels(feature: speechModelsFeature, since: '3.12'),
  translation(feature: 'translate', revision: 19, since: '3.14'),
  grimmory(feature: grimmoryFeature, since: '3.16'),
  grimmoryFiles(feature: grimmoryFilesFeature, since: '3.17'),
  koreader(feature: koreaderSetupFeature, since: '3.19');

  const ServerFeature({this.feature, this.revision, required this.since});

  /// The name in the server's `features` list.
  final String? feature;

  /// The API revision that brought it, for a feature the list does not always name: the server has it at this
  /// revision or later even while the list leaves the name out.
  final int? revision;

  /// The first Tippani server release that has it, for "update to … or newer".
  final String since;

  /// Whether [server] has it. A server not asked yet has nothing.
  bool on(Capabilities? server) {
    if (server == null) return false;
    final name = feature;
    if (name != null && server.has(name)) return true;
    final since = revision;
    return since != null && server.apiRevision >= since;
  }

  /// Whether [server] answered and does not have it. Unknown (not asked yet, or not answering) is not "lacks": a row
  /// is not greyed out over a question that has not been answered.
  bool lackedBy(Capabilities? server) => server != null && !on(server);
}

/// What the Settings card, and every other place that says how the server is, says.
enum ServerStanding {
  /// No server address is kept.
  noServer,

  /// The question "what are you" is on its way.
  checking,

  /// An address is kept and has not been asked yet.
  notChecked,

  /// The question failed: nothing answered, or something that is not a Tippani server, or a refusal.
  unanswered,

  /// The last request could not reach the server (ADR-0122).
  unreachable,

  /// The server answers the last requests with failures (ADR-0122).
  failing,

  /// A screen is showing the phone's copy because the server did not give a fresh one (ADR-0033).
  showingCopy,

  /// The server no longer serves this version of the app: the APP must be updated.
  appTooOld,

  /// The server is older than anything this app can speak to: the SERVER must be updated.
  serverTooOld,

  /// A Tippani server answers, and this phone is not paired with it.
  notPaired,

  /// Paired and answering, and the server lacks something the app offers: it works, and parts of it need an update.
  outdated,

  /// Paired, answering, and nothing the app offers is missing.
  connected,
}

/// Where the phone stands, with what the words need: the server's own version and the version to update to.
class ServerStatus {
  const ServerStatus(this.standing, {this.version = '', this.needs});

  final ServerStanding standing;

  /// The server's own version string, empty when it did not say or did not answer.
  final String version;

  /// The version to update to: the app's (for [ServerStanding.appTooOld], when the server named its minimum) or the
  /// server's (for [ServerStanding.outdated]). Null when nothing names one.
  final String? needs;

  /// Something is wrong that the reader has to act on: said in the danger colour, with a Try again.
  bool get trouble => switch (standing) {
    ServerStanding.unanswered ||
    ServerStanding.unreachable ||
    ServerStanding.failing ||
    ServerStanding.showingCopy ||
    ServerStanding.appTooOld ||
    ServerStanding.serverTooOld => true,
    _ => false,
  };

  @override
  String toString() => 'ServerStatus($standing, $version, $needs)';
}

/// The one answer. In order: no server; being asked; not asked; the question failed; the link is lost or failing
/// (ADR-0122), which outranks everything the last good answer said; a copy on screen; the app or the server too old
/// to talk; not paired; paired but the server lacks something the app offers; connected.
ServerStatus serverStatusOf({
  required bool hasServer,
  required bool checking,
  required Capabilities? capabilities,
  required bool asked,
  required ServerLink link,
  required bool showingCopy,
  required bool paired,
}) {
  if (!hasServer) return const ServerStatus(ServerStanding.noServer);
  if (checking) return const ServerStatus(ServerStanding.checking);
  if (!asked) return const ServerStatus(ServerStanding.notChecked);
  final caps = capabilities;
  if (caps == null) return const ServerStatus(ServerStanding.unanswered);
  final version = caps.version;
  switch (link) {
    case ServerLink.unreachable:
      return ServerStatus(ServerStanding.unreachable, version: version);
    case ServerLink.failing:
      return ServerStatus(ServerStanding.failing, version: version);
    case ServerLink.answering:
      break;
  }
  if (showingCopy) {
    return ServerStatus(ServerStanding.showingCopy, version: version);
  }
  switch (compatibilityOf(caps)) {
    case Compatibility.appTooOld:
      return ServerStatus(
        ServerStanding.appTooOld,
        version: version,
        needs: appIsBelowMinimum(caps) ? caps.minAppVersion : null,
      );
    case Compatibility.serverTooOld:
      return ServerStatus(ServerStanding.serverTooOld, version: version);
    case Compatibility.ok:
      break;
  }
  if (!paired) return ServerStatus(ServerStanding.notPaired, version: version);
  final needs = serverVersionNeeded(caps);
  if (needs != null) {
    return ServerStatus(
      ServerStanding.outdated,
      version: version,
      needs: needs,
    );
  }
  return ServerStatus(ServerStanding.connected, version: version);
}

/// The release to name where [feature] is missing: the one that brings everything [server] lacks, or, while the server
/// has not answered, the feature's own.
String versionToUpdateTo(ServerFeature feature, Capabilities? server) =>
    (server == null ? null : serverVersionNeeded(server)) ?? feature.since;

/// The release [server] must be updated to for everything the app offers, or null when it lacks nothing.
String? serverVersionNeeded(Capabilities server) {
  String? needs;
  for (final f in ServerFeature.values) {
    if (f.on(server)) continue;
    if (needs == null || compareVersions(f.since, needs) > 0) needs = f.since;
  }
  return needs;
}
