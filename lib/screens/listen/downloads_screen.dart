import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../../library/book_files.dart';
import '../../listen/listen_scope.dart';
import '../admin_widgets.dart' show confirmDialog;
import '../../reader/reader_screen.dart' show isReadable;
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
  List<BookFileEntry> _files = const [];
  BookFiles? _bookFiles;

  Future<void> _readFiles() async {
    final f = _bookFiles;
    if (f == null) return;
    final l = await f.listAll();
    if (mounted) setState(() => _files = l);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final f = ListenScope.of(context)?.bookFiles;
    if (!identical(f, _bookFiles)) {
      _bookFiles?.removeListener(_readFiles);
      _bookFiles = f;
      f?.addListener(_readFiles);
      _readFiles();
    }
  }

  @override
  void dispose() {
    _bookFiles?.removeListener(_readFiles);
    super.dispose();
  }

  Future<void> _openFile(BookFileEntry e) async {
    final open = ListenScope.of(context)?.openBook;
    final w = e.work;
    if (open != null && w != null && isReadable(e.format)) {
      open(context, w, e.format, e.path);
    } else {
      await _bookFiles?.open(e.path);
    }
  }

  Future<void> _deleteFile(BookFileEntry e) async {
    final ok = await confirmDialog(
      context,
      title: context.tr('app.listen.delete_download'),
      body: e.work?.title ?? e.format,
      yes: context.tr('app.listen.delete_download'),
      danger: true,
    );
    if (ok) await _bookFiles?.remove(e.workId, e.format);
  }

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
        final flying = _bookFiles?.inFlight ?? const [];
        final total =
            list.fold<int>(0, (a, d) => a + d.bytesDone) +
            _files.fold<int>(0, (a, f) => a + f.bytes);
        final count = list.length + _files.length;
        return Scaffold(
          appBar: ShellAppBar(
            title: Text(context.tr('app.listen.downloads_count', {'n': count})),
          ),
          body: count == 0 && flying.isEmpty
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
                            DownloadTile(
                              kit: kit,
                              item: d,
                              onOpen: () => _open(d),
                            ),
                          if (_files.isNotEmpty || flying.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                              child: Text(
                                context.tr('app.listen.book_files'),
                                style: Theme.of(context).textTheme.labelLarge,
                              ),
                            ),
                          for (final (id, format, st) in flying)
                            ListTile(
                              leading: const Icon(Ti.book2),
                              title: Text('$format · #$id'),
                              subtitle: Text(
                                st.stage == BookFileStage.failed
                                    ? (st.error == null || st.error!.isEmpty
                                          ? context.tr('app.work.dl_no_ticket')
                                          : context.tr(
                                              'app.work.dl_failed_why',
                                              {'why': st.error!},
                                            ))
                                    : context.tr('app.listen.dl_progress', {
                                        'percent': (st.fraction * 100).round(),
                                      }),
                              ),
                            ),
                          for (final e in _files)
                            ListTile(
                              key: ValueKey('bookfile-${e.workId}-${e.format}'),
                              leading: const Icon(Ti.book2),
                              title: Text(
                                e.work?.title ?? '#${e.workId}',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              subtitle: Text(
                                '${e.format} · ${bytesLabel(e.bytes)}',
                              ),
                              onTap: () => _openFile(e),
                              trailing: IconButton(
                                tooltip: context.tr(
                                  'app.listen.delete_download',
                                ),
                                icon: Icon(
                                  Ti.trash,
                                  color: dangerColor(context),
                                ),
                                onPressed: () => _deleteFile(e),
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
      title: Text(item.title, maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (downloadCredit(item).isNotEmpty)
            Text(
              downloadCredit(item),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          Text(
            item.isDone
                ? context.tr('app.listen.dl_tracks_size', {
                    'n': item.tracks,
                    'size': bytesLabel(item.bytesTotal),
                  })
                : item.problem != null
                ? context.tr(downloadProblemToken(item.problem!))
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
              child: LinearProgressIndicator(
                value: item.fraction == 0 ? null : item.fraction,
              ),
            ),
        ],
      ),
      trailing: item.isActive
          ? IconButton(
              tooltip: context.tr('app.listen.dl_cancel'),
              icon: Icon(Ti.x, color: dangerColor(context)),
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
