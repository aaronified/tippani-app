import 'package:flutter/material.dart';

import '../../api/server_standing.dart';
import '../../l10n/l10n.dart';
import '../../sync/auto_sync.dart';
import '../../text/soft_breaks.dart';
import '../../theme/danger.dart';
import '../../theme/tabler.dart';
import '../../widgets/problem_note.dart';
import '../conflicts_screen.dart';
import '../connect_screen.dart';
import '../server_link.dart' show retryServer;
import 'server_page.dart';
import 'settings_doors.dart';
import 'settings_rows.dart';

/// How the phone stands with its server, first on Settings: the address, whether it answers and when it last synced,
/// with what can be done about it beside it.
class StatusCard extends StatelessWidget {
  const StatusCard({
    super.key,
    required this.doors,
    this.serverKey,
    this.syncKey,
  });

  final SettingsDoors doors;

  /// Hung on the card and on its Sync now, for the tour to point at.
  final Key? serverKey;
  final Key? syncKey;

  @override
  Widget build(BuildContext context) {
    final controller = doors.controller;
    final auto = doors.harness.auto;
    return KeyedSubtree(
      key: serverKey,
      child: ListenableBuilder(
        // the reads' own state too: a server that answers "what are you" but refuses every read is not "connected" to
        // the reader, and the card says so rather than only the mark in a bar
        listenable: Listenable.merge([
          controller,
          controller.offline.servedFrom,
          controller.offline.refusal,
          controller.offline.link,
          ?auto,
        ]),
        builder: (context, _) {
          final url = controller.serverUrl;
          final conflicts = controller.paired ? auto?.conflicts.length ?? 0 : 0;
          return SettingsCard(
            children: [
              _server(context, url, auto),
              if (conflicts > 0)
                ListTile(
                  leading: Icon(Ti.refreshAlert, color: dangerColor(context)),
                  title: Text(trn('app.hub.conflicts', conflicts)),
                  subtitle: Text(context.tr('app.hub.conflicts_choose')),
                  trailing: const Icon(Ti.chevronRight),
                  onTap: () =>
                      SettingsDoors.push(context, ConflictsScreen(auto: auto!)),
                ),
              // while the card says the server unpaired this phone it carries its own Pair button
              if (url != null && !controller.paired && !_offersPairing(context))
                ListTile(
                  leading: const Icon(Ti.deviceMobileCode),
                  title: Text(context.tr('app.home.pair_this_phone')),
                  subtitle: Text(context.tr('app.settings.needed_to_sync')),
                  trailing: const Icon(Ti.chevronRight),
                  onTap: () => doors.pair(context),
                ),
            ],
          );
        },
      ),
    );
  }

  /// What is wrong with the server, in a sentence, or null while nothing is: the one answer ([AppController.status],
  /// ADR-0123) says whether the question failed, the link is lost or failing (ADR-0122), a screen shows the phone's
  /// copy, or the app or the server is too old to talk. Never "Connected" while any of these holds.
  String? _troubleLine(BuildContext context) => doors.controller.status.trouble
      ? serverStatusLine(context, doors.controller)
      : null;

  /// Whether the card says the server unpaired this phone, and carries the Pair button itself.
  bool _offersPairing(BuildContext context) =>
      doors.controller.revoked && _troubleLine(context) == null;

  /// "just now", "5 min ago": how long since the last sync.
  String _ago(BuildContext context, DateTime at) {
    final d = DateTime.now().difference(at);
    if (d.inMinutes < 1) return context.tr('app.abs_gateway.just_now');
    if (d.inHours < 1) {
      return context.tr('app.abs_gateway.minutes_ago', {'n': d.inMinutes});
    }
    if (d.inDays < 1) {
      return context.tr('app.abs_gateway.hours_ago', {'n': d.inHours});
    }
    return context.tr('app.abs_gateway.days_ago', {'n': d.inDays});
  }

  /// The server: its address and how it is. A failure (the server does not answer, is too old or too new, refused the
  /// question, or fails the reads) is said in a sentence in the danger colour with the warning mark and a Try again, in
  /// place of the healthy line, so it cannot be read as "Connected".
  Widget _server(BuildContext context, String? url, AutoSync? auto) {
    final controller = doors.controller;
    final red = dangerColor(context);
    final trouble = _troubleLine(context);
    final unpaired = _offersPairing(context);
    // a server that works and lacks something the app offers wears the warning mark without the red: nothing failed
    final outdated = controller.status.standing == ServerStanding.outdated;
    final syncs = controller.paired && auto != null;
    return ListTile(
      leading: trouble != null || unpaired
          ? Icon(Ti.alertTriangle, color: red)
          : Icon(outdated ? Ti.alertTriangle : Ti.server),
      // a long address breaks after a dot or a slash, never inside its port number
      title: url == null
          ? Text(context.tr('app.home.connect_to_your_server'))
          : BreakableText(url),
      subtitle: url == null
          ? Text(context.tr('app.home.not_connected_to_a_server_yet'))
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                ErrorLine(
                  unpaired
                      ? context.tr(
                          'app.settings.this_phone_was_unpaired_from_the',
                        )
                      : trouble ?? serverStatusLine(context, controller),
                  failed: trouble != null || unpaired,
                ),
                if (syncs && auto.lastSynced != null)
                  Text(
                    context.tr('app.hub.synced', {
                      'when': _ago(context, auto.lastSynced!),
                    }),
                  ),
                if (unpaired)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: FilledButton.icon(
                      onPressed: () => doors.pair(context),
                      icon: const Icon(Ti.deviceMobileCode),
                      label: Text(context.tr('app.home.pair_this_phone')),
                    ),
                  ),
                if (trouble != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: OutlinedButton.icon(
                      onPressed: controller.checking
                          ? null
                          : () => retryServer(
                              controller,
                              auto,
                              ScaffoldMessenger.of(context),
                            ),
                      icon: const Icon(Ti.refresh),
                      label: Text(context.tr('app.listen.try_again')),
                    ),
                  )
                else if (syncs && !unpaired)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: KeyedSubtree(
                      key: syncKey,
                      child: FilledButton.tonalIcon(
                        onPressed: auto.syncing ? null : auto.syncNow,
                        icon: const Icon(Ti.refresh),
                        label: Text(context.tr('app.pull.sync_now')),
                      ),
                    ),
                  ),
              ],
            ),
      // not isThreeLine: that pins the icon to the first line, off the centre of the three it sits beside
      trailing: const Icon(Ti.chevronRight),
      onTap: () => SettingsDoors.push(
        context,
        url == null
            ? ConnectScreen(controller: controller)
            : ServerSyncPage(doors: doors),
      ),
    );
  }
}
