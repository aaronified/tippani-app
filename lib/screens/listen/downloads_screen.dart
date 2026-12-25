import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../../listen/listen_kit.dart';
import '../../listen/player/download_state.dart';
import '../../theme/material_surface.dart';
import '../../theme/danger.dart';
import '../../theme/icon_sizes.dart';
import '../../theme/tabler.dart';
import '../../widgets/row_card.dart';
import 'abs_cover.dart';
import 'book_files_section.dart';
import 'download_actions.dart';
import 'listen_format.dart';
import 'listen_settings_screen.dart';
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
          // the tab's own heading: the two show the same downloads (#332)
          appBar: ShellAppBar(title: Text(context.tr('app.nav.downloads'))),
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
      padding: const EdgeInsets.fromLTRB(
        RowCard.textEdge,
        8,
        RowCard.textEdge,
        4,
      ),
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

/// What a download that is not yet here says of itself: why it stopped or waits, or how far it has come.
String downloadStatusText(BuildContext context, DownloadItem d) =>
    d.problem != null
    ? context.tr(downloadProblemToken(d.problem!))
    : d.stage == DownloadStage.queued
    ? context.tr('app.listen.dl_queued')
    : d.stage == DownloadStage.downloading && d.bytesPerSecond > 0
    ? context.tr('app.listen.dl_progress_rate', {
        'percent': (d.fraction * 100).round(),
        'rate': rateLabel(d.bytesPerSecond),
      })
    : context.tr('app.listen.dl_progress', {
        'percent': (d.fraction * 100).round(),
      });

/// The moving bar of a download that is queued or coming. One style: it moves on its own while nothing is known
/// (waiting, or the size not yet sent), and shows the share done once it is.
Widget downloadProgressBar(DownloadItem d) => LinearProgressIndicator(
  value: d.stage == DownloadStage.downloading && d.bytesTotal > 0
      ? d.fraction
      : null,
);

/// What the reader can do about a download that stopped or waits, beside the words that say so: try a failed one
/// again, and open the setting the words name (the Wi-Fi switch, the storage limit). Empty when there is nothing to do.
/// [retry] is false where the screen has its own button to try again.
List<Widget> downloadRemedies(
  BuildContext context,
  ListenKit kit,
  DownloadItem d, {
  bool retry = true,
}) {
  final problem = d.problem;
  if (d.isDone || problem == null) return const [];
  // no side padding, so the words start on the same edge as the line that says what is wrong
  final style = TextButton.styleFrom(
    padding: EdgeInsets.zero,
    alignment: AlignmentDirectional.centerStart,
  );
  return [
    if (retry && !d.isWaitingForWifi)
      TextButton(
        style: style,
        onPressed: () => kit.player.download(d.itemId),
        child: Text(context.tr('app.listen.try_again')),
      ),
    if (problem == DownloadProblem.wifi || problem == DownloadProblem.storage)
      TextButton(
        style: style,
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => ListenSettingsScreen(kit: kit, atDownloads: true),
          ),
        ),
        child: Text(context.tr('app.listen.settings_title')),
      ),
  ];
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
    // waiting for Wi-Fi is a wait like the queue's, not a fault: plain words, and the cross that stops it
    final waiting = item.isWaitingForWifi;
    final failed = !item.isDone && item.problem != null && !waiting;
    final remedies = downloadRemedies(context, kit, item);
    return RowCard(
      buttonAtEnd: true,
      child: ListTile(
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
              style: failed
                  ? TextStyle(color: Theme.of(context).colorScheme.error)
                  : null,
              item.isDone
                  ? context.tr('app.listen.dl_tracks_size', {
                      'n': item.tracks,
                      'size': bytesLabel(item.bytesTotal),
                    })
                  : downloadStatusText(context, item),
            ),
            if (item.isActive)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: downloadProgressBar(item),
              ),
            if (remedies.isNotEmpty) Wrap(spacing: 16, children: remedies),
          ],
        ),
        trailing: item.isActive || waiting
            ? IconButton(
                tooltip: context.tr('app.listen.dl_cancel'),
                // stopping a download loses nothing kept: a plain cross; deleting one that finished is the red trash
                icon: const Icon(Ti.x, size: IconSizes.dense),
                onPressed: () => stopDownloadAsking(context, kit, item),
              )
            : IconButton(
                tooltip: context.tr('app.listen.delete_download'),
                icon: Icon(
                  Ti.trash,
                  size: IconSizes.dense,
                  color: dangerColor(context),
                ),
                onPressed: () => deleteDownloadAsking(context, kit, item),
              ),
      ),
    );
  }
}
