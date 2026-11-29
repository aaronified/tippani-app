import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../../listen/listen_kit.dart';
import '../../listen/player/download_state.dart';
import '../../theme/material_surface.dart';
import '../../theme/tabler.dart';
import 'abs_cover.dart';
import 'listen_format.dart';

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
class DownloadsScreen extends StatelessWidget {
  const DownloadsScreen({super.key, required this.kit});

  final ListenKit kit;

  Future<void> _delete(BuildContext context, DownloadItem d) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.tr('app.listen.delete_download')),
        content: Text(
          context.tr('app.listen.delete_download_body', {
            'title': d.title,
            'size': bytesLabel(d.bytesDone),
          }),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.tr('common.action.cancel.label')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.tr('app.listen.remove')),
          ),
        ],
      ),
    );
    if (yes == true) await kit.player.deleteDownload(d.itemId);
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
                              leading: AbsCover(
                                uri: d.coverPath == null
                                    ? null
                                    : Uri.file(d.coverPath!),
                              ),
                              title: Text(
                                d.title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              subtitle: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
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
                                      icon: const Icon(Ti.x),
                                      onPressed: () =>
                                          kit.player.cancelDownload(d.itemId),
                                    )
                                  : IconButton(
                                      tooltip: context.tr(
                                        'app.listen.delete_download',
                                      ),
                                      icon: const Icon(Ti.trash),
                                      onPressed: () => _delete(context, d),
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
