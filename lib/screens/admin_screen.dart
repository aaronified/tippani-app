import 'package:flutter/material.dart';

import '../admin/admin_service.dart';
import '../app_controller.dart';
import 'admin_folders_screen.dart';
import 'admin_users_screen.dart';
import 'admin_widgets.dart' show attempt, say;
import '../l10n/l10n.dart';
import '../theme/tabler.dart';
import 'prefs_widgets.dart';
import 'settings/settings_rows.dart';
import 'translate_switch.dart';

/// Running the server: its users, the translation engine, library folders and the search index. Its backups and
/// updates are under Backup, updates & help, its jobs under Library tools and its lookups under Connections. Only an
/// admin account is offered this (Settings hides it for anyone else), and the server checks again on every call.
class AdminScreen extends StatelessWidget {
  const AdminScreen({
    super.key,
    this.service,
    this.myName = '',
    this.controller,
    this.focus,
  });

  /// Null where the app has no way to run the server (a test).
  final AdminService? service;
  final String myName;

  /// For the translation switch, which needs a paired phone; null leaves it out.
  final AppController? controller;

  /// The row asked for by name, lit as the page opens.
  final String? focus;

  @override
  Widget build(BuildContext context) {
    final service = this.service;
    final controller = this.controller;
    void push(Widget screen) =>
        Navigator.of(context)
            .push(MaterialPageRoute<void>(builder: (_) => screen));
    return SettingsPage(
      title: context.tr('app.hub.admin'),
      focus: focus,
      children: [
        if (service != null)
          PrefGroup(
            title: context.tr('app.hub.people'),
            children: [
              Marked(
                'users',
                child: SettingsRow(
                  icon: Ti.users,
                  title: context.tr('app.admin.users'),
                  subtitle: context.tr('app.admin.add_a_reader_make_an_admin'),
                  onTap: () =>
                      push(AdminUsersScreen(service: service, myName: myName)),
                ),
              ),
            ],
          ),
        PrefGroup(
          title: context.tr('app.settings.server'),
          children: [
            if (controller != null && controller.paired)
              Marked(
                'translation',
                child: TranslateSwitch(controller: controller),
              ),
            if (service != null) ...[
              Marked(
                'folders',
                child: SettingsRow(
                  icon: Ti.folderOpen,
                  title: context.tr('settings.library.folders.label'),
                  subtitle: context.tr('app.hub.folders_note'),
                  onTap: () => push(AdminFoldersScreen(service: service)),
                ),
              ),
              // the server's search: an action done here, not a page to open, so not drawn as the rows above are
              Marked(
                'index',
                child: Padding(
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
              ),
            ],
          ],
        ),
      ],
    );
  }
}
