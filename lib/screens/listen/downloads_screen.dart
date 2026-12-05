import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../../listen/listen_kit.dart';
import '../../listen/player/download_state.dart';
import '../../theme/material_surface.dart';
import '../../theme/danger.dart';
import '../../theme/tabler.dart';
import 'abs_cover.dart';
import 'download_actions.dart';
import 'listen_format.dart';
import 'player_screen.dart';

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
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: kit.player,
      builder: (context, _) {
        final list = kit.player.downloads;
        final total = list.fold<int>(0, (a, d) => a + d.bytesDone);
        return Scaffold(
          appBar: ShellAppBar(
            title: Text(
              context.tr('app.listen.downloads_count', {'n': list.length}),
            ),
          ),
          body: list.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      context.tr('app.listen.no_downloads'),
                      textAlign: TextAlign.center,
                    ),
                  ),
                )
              : Column(
                  children: [
                    Expanded(
                      child: ListView(
                        children: [
                          for (final d in list)
                            ListTile(
                              onTap: d.isDone ? () => _open(d) : null,
                              leading: AbsCover(
                                uri: switch (kit.player.posterOf(d.itemId)) {
                                  final path? => Uri.file(path),
                                  null => null,
                                },
                              ),
                              title: Text(
                                d.title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              subtitle: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (downloadCredit(d).isNotEmpty)
                                    Text(
                                      downloadCredit(d),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  Text(
                                    d.isDone
                                        ? context.tr(
                                            'app.listen.dl_tracks_size',
                                            {
                                              'n': d.tracks,
                                              'size': bytesLabel(d.bytesTotal),
                                            },
                                          )
                                        : d.problem != null
                                        ? context.tr(
                                            downloadProblemToken(d.problem!),
                                          )
                                        : d.stage ==
                                                  DownloadStage.downloading &&
                                              d.bytesPerSecond > 0
                                        ? context.tr(
                                            'app.listen.dl_progress_rate',
                                            {
                                              'percent': (d.fraction * 100)
                                                  .round(),
                                              'rate': rateLabel(
                                                d.bytesPerSecond,
                                              ),
                                            },
                                          )
                                        : context.tr('app.listen.dl_progress', {
                                            'percent': (d.fraction * 100)
                                                .round(),
                                          }),
                                  ),
                                  if (d.isActive)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 4),
                                      child: LinearProgressIndicator(
                                        value: d.fraction == 0
                                            ? null
                                            : d.fraction,
                                      ),
                                    ),
                                ],
                              ),
                              trailing: d.isActive
                                  ? IconButton(
                                      tooltip: context.tr(
                                        'app.listen.dl_cancel',
                                      ),
                                      icon: Icon(
                                        Ti.x,
                                        color: dangerColor(context),
                                      ),
                                      onPressed: () =>
                                          stopDownloadAsking(context, kit, d),
                                    )
                                  : IconButton(
                                      tooltip: context.tr(
                                        'app.listen.delete_download',
                                      ),
                                      icon: Icon(
                                        Ti.trash,
                                        color: dangerColor(context),
                                      ),
                                      onPressed: () =>
                                          deleteDownloadAsking(context, kit, d),
                                    ),
                            ),
                        ],
                      ),
                    ),
                    SafeArea(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(
                          context.tr('app.listen.dl_total', {
                            'size': bytesLabel(total),
                          }),
                          style: Theme.of(context).textTheme.labelLarge,
                        ),
                      ),
                    ),
                  ],
                ),
        );
      },
    );
  }
}
