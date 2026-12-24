import 'listen/bookmarks_links.dart';

import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../listen/listen_kit.dart';
import '../listen/listen_scope.dart';
import '../theme/material_surface.dart';
import '../theme/tabler.dart';
import 'listen/mirror_section.dart';
import 'listen/abs_browse_screen.dart';
import 'listen/downloads_screen.dart';
import 'listen/history_screen.dart';
import 'listen/listen_settings_screen.dart';
import '../api/server_standing.dart';
import 'connect_screen.dart' show serverNeedsWords;
import 'prefs_widgets.dart' show CardRows;
import '../text/soft_breaks.dart';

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
  const AbsEntries({
    super.key,
    required this.kit,
    this.more = const [],
    this.onPair,
  });

  final ListenKit kit;

  /// Set while the phone has a server and is not paired with it: nothing of the server's Audiobookshelf can be reached,
  /// whatever it was last told, so the rows say to pair and offer it.
  final VoidCallback? onPair;

  /// Rows of the page's own that belong with these (Settings' Read aloud). Given any, the rows stand on one card with
  /// them, as every other Settings page draws its rows, rather than half flat on the page and half on a card.
  final List<Widget> more;

  @override
  Widget build(BuildContext context) {
    final carded = more.isNotEmpty;
    final pad = carded ? null : EdgeInsets.zero;
    return ListenableBuilder(
      listenable: kit.abs,
      builder: (context, _) {
        final open = ListenScope.of(context)?.openAbsSettings;
        // On a Settings page the connection is the card's first row, drawn as every row that opens a page is, rather
        // than a line of text and a wide button above the card (F-048). Its name is the page it opens (F-050).
        final available = kit.abs.available && onPair == null;
        final settingsRow = carded && available && open != null;
        final rows = <Widget>[
          if (settingsRow)
            ListTile(
              key: const ValueKey('abs-open-server-settings'),
              leading: const Icon(Ti.server),
              title: Text(context.tr('app.listen.open_server_settings')),
              subtitle: Text(
                [
                  context.tr('app.listen.via_server_row'),
                  ?kit.abs.gateway.address,
                ].join('\n'),
              ),
              trailing: const Icon(Ti.chevronRight),
              onTap: () => open(context),
            ),
          if (available)
            ListTile(
              contentPadding: pad,
              leading: const Icon(Ti.book2),
              title: Text(context.tr('app.listen.browse')),
              subtitle: Text(context.tr('app.listen.browse_note')),
              trailing: const Icon(Ti.chevronRight),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => AbsBrowseScreen(kit: kit),
                ),
              ),
            ),
          if (available)
            ListTile(
              contentPadding: pad,
              leading: const Icon(Ti.history),
              title: Text(context.tr('app.listen.history')),
              subtitle: Text(context.tr('app.listen.history_note')),
              trailing: const Icon(Ti.chevronRight),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => HistoryScreen(kit: kit),
                ),
              ),
            ),
          ListenableBuilder(
            listenable: kit.player,
            builder: (context, _) => ListTile(
              contentPadding: pad,
              leading: const Icon(Ti.cloudDownload),
              title: Text(
                context.tr('app.listen.downloads_count', {
                  'n': kit.player.downloads.length,
                }),
              ),
              subtitle: Text(context.tr('app.listen.downloads_note')),
              trailing: const Icon(Ti.chevronRight),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => DownloadsScreen(kit: kit),
                ),
              ),
            ),
          ),
          BookmarksLink(kit: kit, padded: carded),
          ListTile(
            contentPadding: pad,
            leading: const Icon(Ti.playerTrackNext),
            title: Text(context.tr('app.listen.settings_title')),
            subtitle: Text(context.tr('app.listen.settings_note')),
            trailing: const Icon(Ti.chevronRight),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => ListenSettingsScreen(kit: kit),
              ),
            ),
          ),
          ...more,
        ];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (settingsRow) ...[
              if (kit.mirror != null) MirrorSection(kit: kit),
            ] else ...[
              ..._serverRoute(context),
              const SizedBox(height: 8),
            ],
            if (carded)
              SurfaceCard(
                child: CardRows(
                  child: Column(mainAxisSize: MainAxisSize.min, children: rows),
                ),
              )
            else
              ...rows,
          ],
        );
      },
    );
  }

  /// What stands at the top of the tab: that Audiobookshelf is connected through the Tippani server (with the mirror),
  /// or that it is not and where to connect it. Audiobookshelf is set up on the server only (ADR-0059), so there is no
  /// sign-in here.
  List<Widget> _serverRoute(BuildContext context) {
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
          subtitle: BreakableText(kit.abs.gateway.address ?? ''),
        ),
        if (button != null) ...[const SizedBox(height: 8), button],
        if (kit.mirror != null) MirrorSection(kit: kit),
      ];
    }
    // a server that answered without the gateway cannot connect Audiobookshelf at all: say which release can, in the
    // one sentence the Servers row says too, rather than send the reader to a form that only repeats it (ADR-0123)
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
      if (button != null && !lacks) ...[const SizedBox(height: 12), button],
    ];
  }
}
