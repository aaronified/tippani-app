import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../../sync/auto_sync.dart';
import '../../theme/danger.dart';
import '../../theme/tabler.dart';
import '../../widgets/dialogs.dart';
import '../../widgets/outcome.dart';
import '../../widgets/toggles.dart';
import '../conflicts_screen.dart';
import '../devices_screen.dart';
import '../prefs_widgets.dart';
import '../sync_screen.dart';
import 'settings_doors.dart';
import 'settings_rows.dart';
import '../pull_screen.dart';

/// Settings > Connections > Server and sync: what keeps the phone and the Tippani server alike, and the connection
/// itself.
class ServerSyncPage extends StatelessWidget {
  const ServerSyncPage({super.key, required this.doors, this.focus});

  final SettingsDoors doors;
  final String? focus;

  @override
  Widget build(BuildContext context) {
    final h = doors.harness;
    final controller = doors.controller;
    return ListenableBuilder(
      listenable: Listenable.merge([
        controller,
        controller.offline.link,
        controller.offline.refusal,
        controller.offline.servedFrom,
      ]),
      builder: (context, _) {
        final url = controller.serverUrl;
        final paired = controller.paired;
        final auto = h.auto;
        return SettingsPage(
          title: context.tr('app.hub.server_sync'),
          focus: focus,
          children: [
            if (!paired) PairingNote(onPair: () => doors.pair(context)),
            if (paired)
              PrefGroup(
                title: context.tr('app.hub.sync'),
                footer: context.tr('app.pull.brings_down_what_is_new_or'),
                children: [
                  if (auto != null) _Sync(auto: auto),
                  Marked(
                    'keep',
                    child: StatefulBuilder(
                      builder: (context, set) => AppSwitchRow(
                        controlKey: const ValueKey('keep-all-offline'),
                        secondary: const Icon(Ti.download),
                        title: Text(context.tr('app.hub.keep')),
                        subtitle: Text(context.tr('app.hub.keep_note')),
                        value: h.settings.keepAllOffline,
                        onChanged: (on) async {
                          await h.settings.setKeepAllOffline(on);
                          set(() {});
                        },
                      ),
                    ),
                  ),
                  if (h.sync != null)
                    Marked(
                      'send',
                      child: SettingsRow(
                        icon: Ti.cloudUpload,
                        title: context.tr('app.hub.send'),
                        subtitle: context.tr(
                          'app.settings.adds_what_is_only_on_this',
                        ),
                        onTap: () => SettingsDoors.push(
                          context,
                          SyncScreen(sync: h.sync!),
                        ),
                      ),
                    ),
                ],
              ),
            PrefGroup(
              title: context.tr('app.hub.connection'),
              children: [
                Marked(
                  'address',
                  child: SettingsRow(
                    icon: Ti.server,
                    title: url == null
                        ? context.tr('app.home.connect_to_your_server')
                        : context.tr('app.hub.address'),
                    subtitle:
                        url ??
                        context.tr('app.home.not_connected_to_a_server_yet'),
                    onTap: () => doors.connect(context),
                  ),
                ),
                // where the server is in trouble the Settings screen offers Try again; while it is well, this asks
                if (url != null && !controller.revoked)
                  ListTile(
                    leading: const Icon(Ti.cloudCheck),
                    title: Text(context.tr('app.admin_update.check_again')),
                    enabled: !controller.checking,
                    onTap: controller.refresh,
                  ),
                if (url != null && !paired)
                  Marked(
                    'pair',
                    child: SettingsRow(
                      icon: Ti.deviceMobileCode,
                      title: context.tr('app.home.pair_this_phone'),
                      subtitle: context.tr('app.settings.needed_to_sync'),
                      onTap: () => doors.pair(context),
                    ),
                  ),
                if (paired)
                  Marked(
                    'paired_devices',
                    child: SettingsRow(
                      icon: Ti.devices,
                      title: context.tr('app.devices.paired_devices'),
                      subtitle: context.tr('app.settings.paired_as_name', {
                        'name': controller.username ?? '',
                      }),
                      onTap: () => SettingsDoors.push(
                        context,
                        DevicesScreen(controller: controller),
                      ),
                    ),
                  ),
                if (url != null)
                  Marked(
                    'disconnect',
                    child: dangerListTile(
                      context,
                      icon: Ti.unlink,
                      title: context.tr('app.hub.disconnect'),
                      subtitle: context.tr('app.hub.disconnect_note'),
                      trailing: const Icon(Ti.chevronRight),
                      onTap: () => SettingsDoors.push(
                        context,
                        DisconnectPage(doors: doors),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        );
      },
    );
  }
}

/// The sync itself: whether it runs by itself, running it now, what the last one did, and what waits to be settled.
class _Sync extends StatelessWidget {
  const _Sync({required this.auto});

  final AutoSync auto;

  String _when(DateTime t) {
    String two(int n) => n.toString().padLeft(2, '0');
    final l = t.toLocal();
    return '${l.year}-${two(l.month)}-${two(l.day)} ${two(l.hour)}:${two(l.minute)}';
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: auto,
    builder: (context, _) {
      final theme = Theme.of(context);
      final r = auto.lastResult;
      final n = auto.conflicts.length;
      final said = [
        if (auto.failure != null)
          context.tr('app.settings.the_last_try_did_not_finish'),
        if (auto.lastSynced != null)
          context.tr('app.pull.last_synced_when', {
            'when': _when(auto.lastSynced!),
          }),
        if (r != null && !auto.syncing) ...[
          syncResultWords(stoppedBy: r.stoppedBy, refused: r.refused.length),
          ...describePull(r, why: false),
        ],
      ];
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Marked(
            'sync_auto',
            child: AppSwitchRow(
              secondary: const Icon(Ti.arrowsUpDown),
              title: Text(context.tr('app.pull.sync_automatically')),
              subtitle: Text(
                context.tr('app.pull.a_few_seconds_after_you_change'),
              ),
              value: auto.enabled,
              onChanged: auto.setEnabled,
            ),
          ),
          Marked(
            'sync_now',
            child: ListTile(
              leading: auto.syncing
                  ? const SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Ti.refresh),
              title: Text(context.tr('app.pull.sync_now')),
              subtitle: said.isEmpty
                  ? null
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 4,
                      children: [for (final line in said) Text(line)],
                    ),
              enabled: !auto.syncing,
              onTap: auto.syncNow,
            ),
          ),
          Marked(
            'conflicts',
            child: SettingsRow(
              icon: Ti.refreshAlert,
              title: context.tr('app.hub.conflicts'),
              subtitle: n == 0
                  ? context.tr('app.settings.nothing_to_settle')
                  : trn('app.settings.waiting_for_you', n),
              trailing: n == 0
                  ? null
                  : Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Badge(
                          backgroundColor: dangerColor(context),
                          textColor: theme.colorScheme.onError,
                          label: Text(countText(n)),
                        ),
                        const SizedBox(width: 8),
                        const Icon(Ti.chevronRight),
                      ],
                    ),
              onTap: () =>
                  SettingsDoors.push(context, ConflictsScreen(auto: auto)),
            ),
          ),
        ],
      );
    },
  );
}

/// The two ways to leave the server: unpair this phone, or forget the server altogether.
class DisconnectPage extends StatelessWidget {
  const DisconnectPage({super.key, required this.doors});

  final SettingsDoors doors;

  Future<void> _unpair(BuildContext context) async {
    final yes = await confirmDialog(
      context,
      title: context.tr('app.settings.unpair_this_phone'),
      body: context.tr('app.settings.the_server_is_told_to_forget'),
      yes: context.tr('app.devices.unpair'),
      danger: true,
    );
    if (yes == true) await doors.controller.unpair();
  }

  Future<void> _forget(BuildContext context) async {
    final yes = await confirmDialog(
      context,
      title: context.tr('app.settings.forget_this_server'),
      body: context.tr('app.settings.the_app_forgets_the_server_address'),
      yes: context.tr('app.settings.forget'),
      danger: true,
    );
    if (yes != true) return;
    await doors.controller.forget();
    // there is no server left to disconnect from
    if (context.mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: doors.controller,
    builder: (context, _) => SettingsPage(
      title: context.tr('app.hub.disconnect'),
      children: [
        PrefGroup(
          children: [
            if (doors.controller.paired)
              dangerListTile(
                context,
                icon: Ti.deviceMobileOff,
                title: context.tr('app.settings.unpair_this_phone_2'),
                onTap: () => _unpair(context),
              ),
            if (doors.controller.serverUrl != null)
              dangerListTile(
                context,
                icon: Ti.unlink,
                title: context.tr('app.settings.forget_this_server_2'),
                onTap: () => _forget(context),
              ),
          ],
        ),
      ],
    ),
  );
}
