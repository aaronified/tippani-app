import 'package:flutter/material.dart';

import '../app_controller.dart';
import '../harness/harness.dart';
import '../l10n/l10n.dart';
import 'libraries_screen.dart';
import 'settings_screen.dart';

/// The Server tab: one tab per server the app works with. Tippani's own server is the first (the connection, sync,
/// the library on the server, administration); Audiobookshelf is the second, with its sign-in and what the app does
/// with that library. With no listening kit (a test of the server screens alone) there is only the first, with no
/// bar.
class ServerTab extends StatelessWidget {
  const ServerTab({super.key, required this.controller, required this.harness});

  final AppController controller;
  final Harness harness;

  @override
  Widget build(BuildContext context) {
    final server = SettingsScreen(
      controller: controller,
      harness: harness,
      part: SettingsPart.server,
    );
    final kit = harness.listen;
    if (kit == null) return server;
    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          Padding(
            padding: EdgeInsets.only(top: MediaQuery.paddingOf(context).top),
            child: TabBar(
              tabs: [
                Tab(text: context.tr('app.server.tab_tippani')),
                Tab(text: context.tr('app.listen.abs_title')),
              ],
            ),
          ),
          Expanded(
            child: MediaQuery.removePadding(
              context: context,
              removeTop: true,
              child: TabBarView(
                children: [
                  server,
                  AbsTab(kit: kit),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
