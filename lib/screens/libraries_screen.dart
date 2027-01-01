import 'listen/bookmarks_links.dart';

import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../listen/listen_kit.dart';
import '../listen/listen_scope.dart';
import '../theme/tabler.dart';
import 'listen/abs_browse_screen.dart';
import 'listen/history_screen.dart';
import 'settings/settings_rows.dart';
import '../api/server_standing.dart';
import 'connect_screen.dart' show serverNeedsWords;

/// What the reader does with the audiobooks, at the head of the Listen tab: browse them, what was listened to, and the
/// bookmarks. Audiobookshelf is set up on the server only (ADR-0059), so while it is not connected this says so and
/// points to where it is.
class AbsEntries extends StatelessWidget {
  const AbsEntries({super.key, required this.kit, this.onPair});

  final ListenKit kit;

  /// Set while the phone has a server and is not paired with it: nothing of the server's Audiobookshelf can be reached,
  /// whatever it was last told, so the rows say to pair and offer it.
  final VoidCallback? onPair;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: kit.abs,
    builder: (context, _) {
      final available = kit.abs.available && onPair == null;
      void push(Widget screen) =>
          Navigator.of(context)
              .push(MaterialPageRoute<void>(builder: (_) => screen));
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!available)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: _prompt(context),
              ),
            ),
          SettingsCard(
            children: [
              if (available) ...[
                SettingsRow(
                  icon: Ti.book2,
                  title: context.tr('app.listen.browse'),
                  subtitle: context.tr('app.listen.browse_note'),
                  onTap: () => push(AbsBrowseScreen(kit: kit)),
                ),
                SettingsRow(
                  icon: Ti.history,
                  title: context.tr('app.listen.history'),
                  subtitle: context.tr('app.listen.history_note'),
                  onTap: () => push(HistoryScreen(kit: kit)),
                ),
              ],
              BookmarksLink(kit: kit, padded: true),
            ],
          ),
        ],
      );
    },
  );

  /// That Audiobookshelf is not connected, and where to connect it.
  List<Widget> _prompt(BuildContext context) {
    if (onPair != null) {
      return [
        Text(
          context.tr('app.listen.pair_for_abs'),
          style: Theme.of(context).textTheme.bodyLarge,
        ),
        const SizedBox(height: 12),
        FilledButton.tonal(
          onPressed: onPair,
          child: Text(context.tr('app.home.pair_this_phone')),
        ),
      ];
    }
    final open = ListenScope.of(context)?.openAbsSettings;
    // a server that answered without the gateway cannot connect Audiobookshelf at all: say which release can, in the
    // one sentence the Connections row says too, rather than send the reader to a form that only repeats it (ADR-0123)
    final lacks = ServerFeature.audiobookshelf.lackedBy(
      kit.abs.gateway.capabilities(),
    );
    return [
      Text(
        lacks
            ? serverNeedsWords(
                ServerFeature.audiobookshelf,
                kit.abs.gateway.capabilities(),
              )
            : context.tr('app.listen.connect_via_server'),
        key: const ValueKey('abs-connect-prompt'),
        style: Theme.of(context).textTheme.bodyLarge,
      ),
      if (open != null && !lacks) ...[
        const SizedBox(height: 12),
        FilledButton.tonal(
          key: const ValueKey('abs-open-server-settings'),
          onPressed: () => open(context),
          child: Text(context.tr('app.listen.open_server_settings')),
        ),
      ],
    ];
  }
}
