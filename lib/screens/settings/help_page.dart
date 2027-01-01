import 'package:flutter/material.dart';

import '../../harness/backup_screen.dart';
import '../../harness/changelog_screen.dart';
import '../../harness/log_screen.dart';
import '../../harness/server_log_screen.dart';
import '../../harness/update_controller.dart';
import '../../harness/update_ui.dart';
import '../../harness/version.dart';
import '../../l10n/l10n.dart';
import '../../theme/tabler.dart';
import '../admin_update_screen.dart';
import '../prefs_widgets.dart';
import 'settings_doors.dart';
import 'settings_rows.dart';

/// Settings > Backup, updates & help. Two logs, kept apart: the app's log is this phone's own record; the server's is
/// the server's, kept there, and only an administrator can read it.
class BackupHelpPage extends StatelessWidget {
  const BackupHelpPage({super.key, required this.doors, this.focus});

  final SettingsDoors doors;
  final String? focus;

  @override
  Widget build(BuildContext context) {
    final h = doors.harness;
    final controller = doors.controller;
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final admin = controller.isAdmin;
        void backup() => SettingsDoors.push(context, BackupScreen(harness: h));
        final server = controller.check?.capabilities?.version;
        return SettingsPage(
          title: context.tr('app.hub.backup'),
          focus: focus,
          children: [
            PrefGroup(
              title: context.tr('app.hub.back_up'),
              children: [
                Marked(
                  'backup_phone',
                  child: SettingsRow(
                    icon: Ti.deviceMobile,
                    title: context.tr('app.hub.this_phone'),
                    subtitle: context.tr('app.hub.this_phone_note'),
                    onTap: backup,
                  ),
                ),
                if (admin && h.admin != null)
                  Marked(
                    'backup_server',
                    child: SettingsRow(
                      icon: Ti.databaseExport,
                      title: context.tr('app.hub.the_server'),
                      subtitle: context.tr('app.hub.the_server_note'),
                      onTap: () => doors.serverBackup(context),
                    ),
                  ),
                Marked(
                  'restore',
                  child: SettingsRow(
                    icon: Ti.restore,
                    title: context.tr('app.hub.restore'),
                    subtitle: context.tr('app.hub.restore_note'),
                    onTap: backup,
                  ),
                ),
              ],
            ),
            PrefGroup(
              title: context.tr('app.hub.updates'),
              children: [
                Marked('app_update', child: _AppUpdate(h.updates)),
                if (admin && h.admin != null)
                  Marked(
                    'server_update',
                    child: SettingsRow(
                      icon: Ti.reload,
                      title: context.tr('app.settings.server'),
                      subtitle: server == null
                          ? context.tr(
                              'app.admin.the_version_it_runs_and_updating',
                            )
                          : context.tr('app.hub.version', {'v': server}),
                      onTap: () => SettingsDoors.push(
                        context,
                        AdminUpdateScreen(service: h.admin!),
                      ),
                    ),
                  ),
              ],
            ),
            PrefGroup(
              title: context.tr('app.hub.help'),
              children: [
                Marked(
                  'whats_new',
                  child: SettingsRow(
                    icon: Ti.sparkles,
                    title: context.tr('app.changelog.what_s_new'),
                    subtitle: context.tr('app.settings.whats_new_note'),
                    onTap: () => SettingsDoors.push(
                      context,
                      ChangelogScreen(harness: h),
                    ),
                  ),
                ),
                if (doors.onTakeTour != null)
                  Marked(
                    'tour',
                    child: SettingsRow(
                      icon: Ti.mapPin,
                      title: context.tr('app.tour.take'),
                      subtitle: context.tr('app.tour.take_note'),
                      onTap: doors.onTakeTour,
                    ),
                  ),
                Marked(
                  'about',
                  child: SettingsRow(
                    icon: Ti.infoCircle,
                    title: context.tr('app.hub.about'),
                    subtitle: context.tr(
                      'app.settings.tippani_for_android_app_version',
                      {'app_version': appVersion},
                    ),
                    onTap: () => showLicensePage(
                      context: context,
                      applicationName: 'Tippani',
                      applicationVersion: appVersion,
                      // the licence, where the source is and whose the icons are, said on the page the row opens
                      applicationLegalese:
                          '${context.tr('app.settings.free_software_gpl_3_0_source')}\n${context.tr('app.settings.icons_by_tabler')}',
                    ),
                  ),
                ),
              ],
            ),
            PrefGroup(
              title: context.tr('app.hub.logs'),
              children: [
                Marked(
                  'phone_log',
                  child: SettingsRow(
                    icon: Ti.receipt,
                    title: context.tr('app.hub.phone_log'),
                    subtitle: context.tr(
                      'app.settings.what_this_app_did_on_this',
                    ),
                    onTap: () =>
                        SettingsDoors.push(context, LogScreen(log: h.log)),
                  ),
                ),
                if (admin)
                  Marked(
                    'server_log',
                    child: SettingsRow(
                      icon: Ti.article,
                      title: context.tr('app.server_log.server_log'),
                      subtitle: context.tr(
                        'app.settings.the_tippani_server_s_own_log',
                      ),
                      onTap: () => SettingsDoors.push(
                        context,
                        ServerLogScreen(controller: controller),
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

/// The app's own version, and the check for a newer one.
class _AppUpdate extends StatelessWidget {
  const _AppUpdate(this.updates);

  final UpdateController updates;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: updates,
    builder: (context, _) {
      final u = updates;
      // A download that finished (or an installer the reader backed out of) leaves the update waiting: the row offers
      // to install it rather than to check again.
      final waiting =
          u.release != null &&
          (u.stage == UpdateStage.installing || u.stage == UpdateStage.failed);
      final press = u.stage == UpdateStage.checking
          ? null
          : waiting
          ? () => showUpdateDialog(context, u, startNow: true)
          : () async {
              if (u.stage != UpdateStage.available) {
                await u.checkNow();
              }
              if (context.mounted && u.stage == UpdateStage.available) {
                await showUpdateDialog(context, u);
              }
            };
      return ListTile(
        leading: const Icon(Ti.circleArrowDown),
        // the words say when there is something to do, not only the button
        title: Text(
          context.tr(
            waiting
                ? 'app.update_ui.ready_to_install'
                : u.stage == UpdateStage.available
                ? 'app.settings.update_available'
                : 'app.hub.app',
          ),
        ),
        subtitle: Text(checkResultText(u)),
        trailing: FilledButton.tonal(
          onPressed: press,
          child: Text(
            context.tr(
              waiting
                  ? 'app.hub.install'
                  : u.stage == UpdateStage.available
                  ? 'app.hub.update'
                  : 'app.hub.check',
            ),
          ),
        ),
        onTap: press,
      );
    },
  );
}
