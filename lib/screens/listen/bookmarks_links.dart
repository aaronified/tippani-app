import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../../listen/listen_kit.dart';
import '../../theme/tabler.dart';
import 'bookmarks_screen.dart';

/// The way to the audiobook bookmarks. ONE row, so every place that leads there says the same thing about it.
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
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => BookmarksScreen(kit: kit)),
      ),
    ),
  );
}
