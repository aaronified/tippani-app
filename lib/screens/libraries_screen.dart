import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../listen/listen_kit.dart';
import '../listen/listen_scope.dart';
import '../theme/tabler.dart';
import 'abs_screen.dart';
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
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: kit.abs,
      builder: (context, _) => AbsScreen(
        abs: kit.abs,
        kit: kit,
        embedded: true,
        openServerSettings: ListenScope.of(context)?.openAbsSettings == null
            ? null
            : () => ListenScope.of(context)!.openAbsSettings!(context),
        footer: [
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
}
