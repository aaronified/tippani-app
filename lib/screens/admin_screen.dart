import 'package:flutter/material.dart';

import '../admin/admin_service.dart';
import '../admin/server_files.dart';
import 'admin_backup_screen.dart';
import 'admin_folders_screen.dart';
import 'admin_jobs_screen.dart';
import 'admin_sources_screen.dart';
import 'admin_update_screen.dart';
import 'admin_users_screen.dart';
import 'admin_widgets.dart' show attempt, say;
import '../l10n/l10n.dart';
import '../theme/tabler.dart';
import '../theme/material_surface.dart';
import 'prefs_widgets.dart';

/// Running the server: its users, jobs, backups, updates, library folders and metadata sources. Only an admin
/// account is offered this (Settings hides it for anyone else), and the server checks again on every call.
class AdminScreen extends StatelessWidget {
  const AdminScreen({
    super.key,
    required this.service,
    required this.files,
    this.myName = '',
  });

  final AdminService service;
  final ServerFiles files;
  final String myName;

  @override
  Widget build(BuildContext context) {
    Widget row(
      IconData icon,
      String title,
      String hint,
      Widget Function() to,
    ) => ListTile(
      leading: Icon(icon),
      title: Text(title),
      subtitle: Text(hint),
      trailing: const Icon(Ti.chevronRight),
      onTap: () =>
          Navigator.of(context)
              .push(MaterialPageRoute<void>(builder: (_) => to())),
    );
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: ShellAppBar(
        title: Text(context.tr('app.admin.server_administration')),
      ),
      body: UnderTheBar(
        builder: (context) => ListView(
          padding: PageHead.under(
            context,
            const EdgeInsets.only(top: 8, bottom: 24),
          ),
          children: [
            // one card of rows, as the page that leads here and every other settings page draws them
            PrefGroup(
              children: [
                row(
                  Ti.users,
                  context.tr('app.admin.users'),
                  context.tr('app.admin.add_a_reader_make_an_admin'),
                  () => AdminUsersScreen(service: service, myName: myName),
                ),
                row(
                  Ti.history,
                  context.tr('settings.section.jobs.label'),
                  context.tr('app.admin.what_is_running_and_waiting_what'),
                  () => AdminJobsScreen(service: service),
                ),
                row(
                  Ti.databaseExport,
                  context.tr('app.admin_backup.server_backup'),
                  context.tr('app.admin.make_a_backup_keep_it_on'),
                  () => AdminBackupScreen(service: service, files: files),
                ),
                row(
                  Ti.circleArrowDown,
                  context.tr('app.admin_update.server_updates'),
                  context.tr('app.admin.the_version_it_runs_and_updating'),
                  () => AdminUpdateScreen(service: service),
                ),
                row(
                  Ti.folderOpen,
                  context.tr('settings.library.folders.label'),
                  context.tr('app.admin.folders_on_the_server_that_quotes'),
                  () => AdminFoldersScreen(service: service),
                ),
                row(
                  Ti.worldSearch,
                  context.tr('metadata.help.metadata-sources.term'),
                  context.tr('app.admin.who_the_server_asks_for_details'),
                  () => AdminSourcesScreen(service: service),
                ),
              ],
            ),
            // the server's search, kept here rather than under Metadata sources, which have nothing to do with it
            PrefGroup(
              title: context.tr('common.help.topbar.search.term'),
              children: [
                // an action done here, not a page to open, so not drawn as the rows above are
                Padding(
                  padding: const EdgeInsets.all(prefInset),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 8,
                    children: [
                      Text(
                        context.tr(
                          'app.admin_sources.rebuild_the_search_index',
                        ),
                        style: settingTitleStyle(context),
                      ),
                      Text(
                        context.tr(
                          'app.admin_sources.if_a_quote_does_not_turn',
                        ),
                      ),
                      FilledButton.tonal(
                        onPressed: () async {
                          final ok = await attempt(
                            context,
                            service.reindexSearch,
                          );
                          if (ok && context.mounted) {
                            say(
                              context,
                              context.tr(
                                'app.admin_sources.the_search_index_is_rebuilt',
                              ),
                            );
                          }
                        },
                        child: Text(context.tr('account.reindex.action')),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
