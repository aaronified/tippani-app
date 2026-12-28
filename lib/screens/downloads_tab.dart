import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../library/book_files.dart';
import '../listen/listen_kit.dart';
import '../listen/player/download_state.dart';
import '../listen/speech/speech_model_engine.dart';
import '../theme/danger.dart';
import '../theme/material_surface.dart';
import '../theme/icon_sizes.dart';
import '../theme/tabler.dart';
import '../widgets/row_card.dart';
import 'listen/book_files_section.dart';
import 'listen/downloads_screen.dart';
import 'listen/listen_format.dart';
import 'listen/player_screen.dart';
import '../listen/listen_scope.dart';
import 'libraries_screen.dart';
import 'pair_screen.dart';
import 'library_widgets.dart';

/// The Listen tab: the audiobooks to browse, what was listened to and the bookmarks, then everything this phone has
/// downloaded, whichever source it came from, grouped by source: the audiobooks from Audiobookshelf, then the speech
/// model that reads quotes aloud. A group with nothing in it is not drawn.
class DownloadsTab extends StatefulWidget {
  const DownloadsTab({super.key, required this.kit});

  final ListenKit kit;

  @override
  State<DownloadsTab> createState() => _DownloadsTabState();
}

class _DownloadsTabState extends State<DownloadsTab> {
  ListenKit get kit => widget.kit;

  @override
  void initState() {
    super.initState();
    kit.player.backfillDownloads();
  }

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
    builder: (context, files, flying) => _build(context, files, flying),
  );

  Widget _build(
    BuildContext context,
    List<BookFileEntry> files,
    List<InFlightBookFile> flying,
  ) {
    final models = kit.speechModels;
    return ListenableBuilder(
      listenable: Listenable.merge([kit.player, ?models]),
      builder: (context, _) {
        final books = kit.player.downloads;
        // book files count too, as on the Downloads screen
        final total =
            books.fold<int>(0, (a, d) => a + d.bytesDone) +
            files.fold<int>(0, (a, f) => a + f.bytes);
        final state = models?.state;
        final hasModel =
            models != null &&
            (state == SpeechModelState.ready ||
                state == SpeechModelState.downloading);
        final theme = Theme.of(context);
        final connection = ListenScope.of(context)?.controller;
        final nothing =
            books.isEmpty && !hasModel && files.isEmpty && flying.isEmpty;
        return Scaffold(
          extendBodyBehindAppBar: true,
          appBar: ShellAppBar(title: Text(context.tr('app.nav.listen'))),
          body: UnderTheBar(
            builder: (context) => ListView(
              padding: PageHead.under(
                context,
                EdgeInsets.only(
                  bottom: 24 + MediaQuery.paddingOf(context).bottom,
                ),
              ),
              children: [
                if (connection == null)
                  AbsEntries(kit: kit)
                else
                  ListenableBuilder(
                    listenable: connection,
                    builder: (context, _) => AbsEntries(
                      kit: kit,
                      onPair: connection.serverUrl != null && !connection.paired
                          ? () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) =>
                                    PairScreen(controller: connection),
                              ),
                            )
                          : null,
                    ),
                  ),
                if (nothing)
                  EmptyState(
                    icon: Ti.download,
                    hint: context.tr('app.listen.no_downloads'),
                  ),
                // a total that counts book files stands over both groups; of audiobooks alone, under their name
                if (files.isNotEmpty) DownloadsTotal(bytes: total),
                if (books.isNotEmpty) ...[
                  RowGroupHeading(context.tr('app.downloads.group_abs')),
                  if (files.isEmpty) DownloadsTotal(bytes: total),
                  for (final d in books)
                    DownloadTile(kit: kit, item: d, onOpen: () => _open(d)),
                ],
                ...bookFileRows(context, files, flying),
                if (hasModel) ...[
                  RowGroupHeading(context.tr('app.downloads.group_voice')),
                  RowCard(
                    buttonAtEnd: true,
                    child: ListTile(
                      key: const ValueKey('download-speech-model'),
                      leading: const Icon(Ti.microphone),
                      title: Text(context.tr('app.speech.title')),
                      subtitle: state == SpeechModelState.downloading
                          ? Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: LinearProgressIndicator(
                                value: models.progress == 0
                                    ? null
                                    : models.progress,
                              ),
                            )
                          : Text(
                              context.tr('app.speech.model_ready_words', {
                                'size': bytesLabel(models.sizeBytes),
                              }),
                              style: theme.textTheme.bodySmall,
                            ),
                      trailing: IconButton(
                        tooltip: context.tr(
                          state == SpeechModelState.downloading
                              ? 'app.speech.btn_cancel_download'
                              : 'app.speech.btn_remove_model',
                        ),
                        icon: Icon(
                          state == SpeechModelState.downloading
                              ? Ti.x
                              : Ti.trash,
                          size: IconSizes.dense,
                          color: dangerColor(context),
                        ),
                        onPressed: state == SpeechModelState.downloading
                            ? models.cancel
                            : models.remove,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}
