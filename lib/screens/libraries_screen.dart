import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../listen/listen_kit.dart';
import '../theme/material_surface.dart';
import '../theme/tabler.dart';
import 'abs_screen.dart';
import 'listen/abs_browse_screen.dart';
import 'listen/bookmarks_screen.dart';
import 'listen/downloads_screen.dart';
import 'listen/listen_settings_screen.dart';

/// Settings > Libraries: the places the app listens to, reads from and watches. Audiobookshelf is the first.
class LibrariesScreen extends StatelessWidget {
  const LibrariesScreen({super.key, required this.kit});

  final ListenKit kit;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: ShellAppBar(title: Text(context.tr('app.listen.libraries'))),
      body: ListenableBuilder(
        listenable: kit.abs,
        builder: (context, _) => ListView(
          children: [
            ListTile(
              leading: const Icon(Ti.books),
              title: Text(context.tr('app.listen.abs_title')),
              subtitle: Text(
                kit.abs.signedIn
                    ? context.tr('app.listen.signed_in_to', {
                        'name': kit.abs.username ?? '',
                        'server': kit.abs.serverUrl ?? '',
                      })
                    : context.tr('app.listen.not_signed_in'),
              ),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => AbsScreen(abs: kit.abs, kit: kit),
                ),
              ),
            ),
            if (kit.abs.signedIn)
              ListTile(
                leading: const Icon(Ti.book2),
                title: Text(context.tr('app.listen.browse')),
                subtitle: Text(context.tr('app.listen.browse_note')),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => AbsBrowseScreen(kit: kit),
                  ),
                ),
              ),
            ListenableBuilder(
              listenable: kit.player,
              builder: (context, _) => ListTile(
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
              leading: const Icon(Ti.settings),
              title: Text(context.tr('app.listen.settings_title')),
              subtitle: Text(context.tr('app.listen.settings_note')),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => ListenSettingsScreen(kit: kit),
                ),
              ),
            ),
            if (kit.abs.signedIn)
              ListTile(
                leading: const Icon(Ti.book2),
                title: Text(context.tr('app.listen.browse')),
                subtitle: Text(context.tr('app.listen.browse_note')),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => AbsBrowseScreen(kit: kit),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
