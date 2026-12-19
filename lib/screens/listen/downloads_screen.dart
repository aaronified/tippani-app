import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../../listen/listen_kit.dart';
import '../../listen/player/download_state.dart';
import '../../theme/material_surface.dart';
import '../../theme/danger.dart';
import '../../theme/tabler.dart';
import 'abs_cover.dart';
import 'book_files_section.dart';
import 'download_actions.dart';
import 'listen_format.dart';
import 'player_screen.dart';
import '../../text/text_direction.dart';

/// The words for why a download stopped. Pure, so each is tested.
String downloadProblemToken(DownloadProblem p) => switch (p) {
  DownloadProblem.storage => 'app.listen.dl_storage',
  DownloadProblem.network => 'app.listen.dl_network',
  DownloadProblem.unauthorised => 'app.listen.sign_in_again',
  DownloadProblem.wifi => 'app.listen.dl_wifi',
  DownloadProblem.other => 'app.listen.dl_other',
};

/// "Downloads (N)": the books on this phone, each with its size, a way to stop one that is coming and to delete
/// one that is here, and the total at the foot.
class DownloadsScreen extends StatefulWidget {
  const DownloadsScreen({super.key, required this.kit});

  final ListenKit kit;

  @override
  State<DownloadsScreen> createState() => _DownloadsScreenState();
}

/// The credit line of a download: its author and, when different, its narrator.
String downloadCredit(DownloadItem d) {
  final names = <String>[
    for (final n in [d.author, d.narrator])
      if (n.trim().isNotEmpty) n.trim(),
  ];
  return names.toSet().join(' · ');
}

class _DownloadsScreenState extends State<DownloadsScreen> {
  ListenKit get kit => widget.kit;
  @override
  void initState() {
    super.initState();
    // Books saved before posters and details were kept get them now, if the server answers.
    kit.player.backfillDownloads();
  }

  /// Loads the book paused and shows the player; a book still coming has nothing to play yet.
  Future<void> _open(DownloadItem d) async {
    if (!d.isDone) return;
    await kit.player.play(
      itemId: d.itemId,
      title: d.title,
      author: d.author,
      coverUrl: switch (kit.player.posterOf(d.itemId)) {
        final path? => Uri.file(path).toString(),
        null => null,
      },
      paused: true,
    );
    if (!mounted) return;
    await openPlayer(context, kit);
  }

  @override
  Widget build(BuildContext context) => BookFilesBuilder(
    builder: (context, files, flying) => ListenableBuilder(
      listenable: kit.player,
      builder: (context, _) {
        final list = kit.player.downloads;
        final total =
            list.fold<int>(0, (a, d) => a + d.bytesDone) +
            files.fold<int>(0, (a, f) => a + f.bytes);
        final count = list.length + files.length;
        return Scaffold(
          extendBodyBehindAppBar: true,
          appBar: ShellAppBar(
            title: Text(context.tr('app.listen.downloads_count', {'n': count})),
          ),
          body: UnderTheBar(
            builder: (context) => count == 0 && flying.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        context.tr('app.listen.no_downloads'),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  )
                : ListView(
                    padding: PageHead.under(
                      context,
                      EdgeInsets.only(
                        bottom: 24 + MediaQuery.paddingOf(context).bottom,
                      ),
                    ),
                    children: [
                      DownloadsTotal(bytes: total),
                      for (final d in list)
                        DownloadTile(kit: kit, item: d, onOpen: () => _open(d)),
                      ...bookFileRows(context, files, flying),
                    ],
                  ),
          ),
        );
      },
    ),
  );
}

/// What the downloads take on this phone, on a line of its own at the head of the list. Shared by this screen and the
/// Downloads tab, which had it at the foot here and squeezed beside a group's name there.
class DownloadsTotal extends StatelessWidget {
  const DownloadsTotal({super.key, required this.bytes});

  final int bytes;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Text(
        context.tr('app.listen.dl_total', {'size': bytesLabel(bytes)}),
        key: const ValueKey('downloads-total'),
        style: theme.textTheme.bodyMedium?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

/// One downloaded audiobook: its poster, title, credit, size or progress, and a way to stop it or delete it. Shared by
/// this screen and the Downloads tab so the two cannot drift.
class DownloadTile extends StatelessWidget {
  const DownloadTile({
    super.key,
    required this.kit,
    required this.item,
    required this.onOpen,
  });

  final ListenKit kit;
  final DownloadItem item;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      onTap: item.isDone ? onOpen : null,
      leading: AbsCover(
        uri: switch (kit.player.posterOf(item.itemId)) {
          final path? => Uri.file(path),
          null => null,
        },
      ),
      title: LibraryText(
        item.title,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (downloadCredit(item).isNotEmpty)
            LibraryText(
              downloadCredit(item),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          Text(
            style: item.problem != null && !item.isDone
                ? TextStyle(color: Theme.of(context).colorScheme.error)
                : null,
            item.isDone
                ? context.tr('app.listen.dl_tracks_size', {
                    'n': item.tracks,
                    'size': bytesLabel(item.bytesTotal),
                  })
                : item.problem != null
                ? context.tr(downloadProblemToken(item.problem!))
                : item.stage == DownloadStage.queued
                ? context.tr('app.listen.dl_queued')
                : item.stage == DownloadStage.downloading &&
                      item.bytesPerSecond > 0
                ? context.tr('app.listen.dl_progress_rate', {
                    'percent': (item.fraction * 100).round(),
                    'rate': rateLabel(item.bytesPerSecond),
                  })
                : context.tr('app.listen.dl_progress', {
                    'percent': (item.fraction * 100).round(),
                  }),
          ),
          if (item.isActive)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              // one style: a bar that moves on its own while nothing is known (waiting, or the size not yet sent), and
              // the share done once it is
              child: LinearProgressIndicator(
                value:
                    item.stage == DownloadStage.downloading &&
                        item.bytesTotal > 0
                    ? item.fraction
                    : null,
              ),
            ),
        ],
      ),
      trailing: item.isActive
          ? IconButton(
              tooltip: context.tr('app.listen.dl_cancel'),
              // stopping a download loses nothing kept: a plain cross; deleting one that finished is the red trash
              icon: const Icon(Ti.x),
              onPressed: () => stopDownloadAsking(context, kit, item),
            )
          : IconButton(
              tooltip: context.tr('app.listen.delete_download'),
              icon: Icon(Ti.trash, color: dangerColor(context)),
              onPressed: () => deleteDownloadAsking(context, kit, item),
            ),
    );
  }
}
