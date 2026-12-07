import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../listen/listen_kit.dart';
import '../listen/listen_scope.dart';
import '../theme/tabler.dart';
import 'listen/mirror_section.dart';
import 'listen/abs_browse_screen.dart';
import 'listen/bookmarks_screen.dart';
import 'listen/downloads_screen.dart';
import 'listen/history_screen.dart';
import 'listen/listen_settings_screen.dart';

/// The Audiobookshelf tab of the Server screen: the address and the sign-in (or who is signed in, and the mirror),
/// and under it what the app does with the library: browse it, the downloads, the bookmarks and the listening
/// settings. Audiobookshelf is the first server of its kind here; Grimmory and Jellyfin will be tabs beside it.
class AbsTab extends StatelessWidget {
  const AbsTab({super.key, required this.kit});

  final ListenKit kit;

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(16),
    children: [AbsEntries(kit: kit)],
  );
}

/// The Audiobookshelf rows themselves, with no scrolling of their own, so Settings can show them under its Audiobooks
/// group.
class AbsEntries extends StatelessWidget {
  const AbsEntries({super.key, required this.kit});

  final ListenKit kit;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: kit.abs,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ..._serverRoute(context),
          const SizedBox(height: 8),
          if (kit.abs.available)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Ti.book2),
              title: Text(context.tr('app.listen.browse')),
              subtitle: Text(context.tr('app.listen.browse_note')),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => AbsBrowseScreen(kit: kit),
                ),
              ),
            ),
          if (kit.abs.available)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Ti.history),
              title: Text(context.tr('app.listen.history')),
              subtitle: Text(context.tr('app.listen.history_note')),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => HistoryScreen(kit: kit),
                ),
              ),
            ),
          ListenableBuilder(
            listenable: kit.player,
            builder: (context, _) => ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Ti.cloudDownload),
              title: Text(
                context.tr('app.listen.downloads_count', {
                  'n': kit.player.downloads.length,
                }),
              ),
              subtitle: Text(context.tr('app.listen.downloads_note')),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => DownloadsScreen(kit: kit),
                ),
              ),
            ),
          ),
          ListenableBuilder(
            listenable: kit.player,
            builder: (context, _) => ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Ti.bookmark),
              title: Text(
                context.tr('app.listen.bookmarks_count', {
                  'n': kit.player.bookmarks.length,
                }),
              ),
              subtitle: Text(context.tr('app.listen.bookmarks_note')),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => BookmarksScreen(kit: kit),
                ),
              ),
            ),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Ti.settings),
            title: Text(context.tr('app.listen.settings_title')),
            subtitle: Text(context.tr('app.listen.settings_note')),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => ListenSettingsScreen(kit: kit),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// What stands at the top of the tab: that Audiobookshelf is connected through the Tippani server (with the mirror),
  /// or that it is not and where to connect it. Audiobookshelf is set up on the server only (ADR-0059), so there is no
  /// sign-in here.
  List<Widget> _serverRoute(BuildContext context) {
    final open = ListenScope.of(context)?.openAbsSettings;
    final button = open == null
        ? null
        : FilledButton.tonal(
            key: const ValueKey('abs-open-server-settings'),
            onPressed: () => open(context),
            child: Text(context.tr('app.listen.open_server_settings')),
          );
    if (kit.abs.available) {
      return [
        ListTile(
          key: const ValueKey('abs-via-server'),
          contentPadding: EdgeInsets.zero,
          title: Text(context.tr('app.listen.via_server')),
          subtitle: Text(kit.abs.gateway.address ?? ''),
        ),
        if (button != null) ...[const SizedBox(height: 8), button],
        if (kit.mirror != null) MirrorSection(kit: kit),
      ];
    }
    return [
      Text(
        context.tr('app.listen.connect_via_server'),
        key: const ValueKey('abs-connect-prompt'),
        style: Theme.of(context).textTheme.bodyLarge,
      ),
      if (button != null) ...[const SizedBox(height: 12), button],
    ];
  }
}
