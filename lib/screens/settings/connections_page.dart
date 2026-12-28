import 'package:flutter/material.dart';

import '../../api/server_standing.dart';
import '../../l10n/l10n.dart';
import '../../theme/tabler.dart';
import '../prefs_widgets.dart';
import '../supplier_keys_screen.dart';
import 'server_page.dart';
import 'settings_doors.dart';
import 'settings_rows.dart';

/// Settings > Connections: the Tippani server, and the services this phone reaches (ADR-0079, ADR-0162).
class ConnectionsPage extends StatelessWidget {
  const ConnectionsPage({super.key, required this.doors, this.focus});

  final SettingsDoors doors;
  final String? focus;

  @override
  Widget build(BuildContext context) {
    final h = doors.harness;
    final controller = doors.controller;
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final url = controller.serverUrl;
        final paired = controller.paired;
        final lookups = h.keys != null;
        return SettingsPage(
          title: context.tr('app.hub.connections'),
          focus: focus,
          children: [
            PrefGroup(
              title: context.tr('app.hub.your_server'),
              children: [
                if (url == null)
                  Marked(
                    'connect',
                    child: SettingsRow(
                      icon: Ti.server,
                      title: context.tr('app.home.connect_to_your_server'),
                      subtitle: context.tr(
                        'app.home.not_connected_to_a_server_yet',
                      ),
                      onTap: () => doors.connect(context),
                    ),
                  )
                else
                  Marked(
                    'server_sync',
                    child: SettingsRow(
                      icon: Ti.server,
                      title: context.tr('app.hub.server_sync'),
                      subtitle: url,
                      onTap: () => SettingsDoors.push(
                        context,
                        ServerSyncPage(doors: doors),
                      ),
                    ),
                  ),
              ],
            ),
            // Unpaired, say what pairing would bring here rather than leave it unexplained (F-064), and offer to do it
            if (url != null && !paired)
              PairingNote(onPair: () => doors.pair(context)),
            if (paired || lookups)
              PrefGroup(
                title: context.tr('app.hub.other_services'),
                children: [
                  if (paired) ...[
                    Marked(
                      'abs',
                      child: SettingsRow(
                        icon: Ti.headphones,
                        title: context.tr('app.abs_gateway.title'),
                        subtitle: context.tr('app.abs_gateway.row_subtitle'),
                        whyNot: doors.serverLacks(ServerFeature.audiobookshelf),
                        onTap: () => doors.audiobookshelf(context),
                      ),
                    ),
                    Marked(
                      'grimmory',
                      child: SettingsRow(
                        icon: Ti.stack2,
                        title: context.tr('app.grimmory_gateway.title'),
                        subtitle: context.tr(
                          'app.grimmory_gateway.row_subtitle',
                        ),
                        whyNot: doors.serverLacks(ServerFeature.grimmory),
                        onTap: () => doors.grimmory(context),
                      ),
                    ),
                    if (h.koreader != null)
                      Marked(
                        'ereaders',
                        child: SettingsRow(
                          icon: Ti.notebook,
                          title: context.tr('app.hub.ereaders'),
                          subtitle: context.tr('app.hub.ereaders_note'),
                          whyNot: doors.serverLacks(ServerFeature.koreader),
                          onTap: () => doors.ereaders(context),
                        ),
                      ),
                  ],
                  // the suppliers' keys are kept on the phone, so this row needs no server (ADR-0155)
                  if (lookups)
                    Marked(
                      'lookups',
                      child: SettingsRow(
                        icon: Ti.key,
                        title: context.tr('app.hub.lookups'),
                        subtitle: context.tr('app.hub.lookups_note'),
                        onTap: () => openLookups(context, doors),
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

/// Book and film lookups: the keys kept on this phone, and for an admin who the server asks.
Future<void> openLookups(BuildContext context, SettingsDoors doors) =>
    SettingsDoors.push(
      context,
      SupplierKeysScreen(
        keys: doors.harness.keys!,
        controller: doors.controller,
        title: context.tr('app.hub.lookups'),
        more: [
          if (doors.controller.isAdmin && doors.harness.admin != null)
            Builder(
              builder: (context) => SettingsRow(
                icon: Ti.worldSearch,
                title: context.tr('metadata.help.metadata-sources.term'),
                subtitle: context.tr('app.hub.sources_note'),
                onTap: () => doors.metadataSources(context),
              ),
            ),
        ],
      ),
    );
