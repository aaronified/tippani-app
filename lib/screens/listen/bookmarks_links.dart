import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../../listen/listen_kit.dart';
import '../../listen/listen_scope.dart';
import '../../theme/tabler.dart';
import '../checks_screen.dart';

/// The way to the audiobook bookmarks, which live in Import and checks beside Imports. ONE row, so every place that
/// leads there says the same thing about it; it opens that tab through [ListenScope.openBookmarks], which carries the
/// whole screen's services, and falls back to a bare Import and checks where the app has no such door.
class BookmarksLink extends StatelessWidget {
  const BookmarksLink({super.key, required this.kit, this.padded = false});

  final ListenKit kit;

  /// Whether the row sits in a screen that pads its rows (Settings does not; its sections do).
  final bool padded;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: kit.player,
    builder: (context, _) => ListTile(
      contentPadding: padded ? null : EdgeInsets.zero,
      leading: const Icon(Ti.bookmark),
      title: Text(
        context.tr('app.listen.bookmarks_count', {
          'n': kit.player.bookmarks.length,
        }),
      ),
      subtitle: Text(context.tr('app.listen.bookmarks_note')),
      trailing: const Icon(Ti.chevronRight),
      onTap: () {
        final open = ListenScope.of(context)?.openBookmarks;
        if (open != null) {
          open(context);
          return;
        }
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => const ChecksScreen(initialTab: ChecksTab.bookmarks),
          ),
        );
      },
    ),
  );
}
