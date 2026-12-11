import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../../listen/listen_kit.dart';
import '../../theme/tabler.dart';
import '../imports_waiting_card.dart' show ImportsScope;
import 'bookmarks_screen.dart';

/// The way to the audiobook bookmarks. ONE row for Settings and for Pending imports, so both lead to the same screen
/// and say the same thing about it.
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

/// The way from the bookmarks to Import and checks, where their words are looked over and approved. Nothing when the
/// app has no way to open it.
class ImportsLink extends StatelessWidget {
  const ImportsLink({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = ImportsScope.of(context);
    if (scope == null) return const SizedBox.shrink();
    return ListTile(
      leading: const Icon(Ti.inbox),
      title: Text(context.tr('app.checks_entry.import_and_checks')),
      trailing: const Icon(Ti.chevronRight),
      onTap: () => scope.open(context),
    );
  }
}
