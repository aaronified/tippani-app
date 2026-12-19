import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../library/book_files.dart';
import '../listen/listen_kit.dart';
import '../listen/player/download_state.dart';
import '../listen/speech/speech_model_engine.dart';
import '../theme/danger.dart';
import '../theme/material_surface.dart';
import '../theme/tabler.dart';
import 'listen/book_files_section.dart';
import 'listen/downloads_screen.dart';
import 'listen/listen_format.dart';
import 'listen/player_screen.dart';

/// Everything this phone has downloaded, whichever source it came from, as one list grouped by source: the audiobooks
/// from Audiobookshelf, then the speech model that reads quotes aloud. A group with nothing in it is not drawn.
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
        final total = books.fold<int>(0, (a, d) => a + d.bytesDone);
        final state = models?.state;
        final hasModel =
            models != null &&
            (state == SpeechModelState.ready ||
                state == SpeechModelState.downloading);
        final theme = Theme.of(context);
        return Scaffold(
          appBar: ShellAppBar(title: Text(context.tr('app.nav.downloads'))),
          body: books.isEmpty && !hasModel && files.isEmpty && flying.isEmpty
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
                  padding: EdgeInsets.only(
                    bottom: 24 + MediaQuery.paddingOf(context).bottom,
                  ),
                  children: [
                    if (books.isNotEmpty) ...[
                      _GroupHeader(
                        title: context.tr('app.downloads.group_abs'),
                        trailing: context.tr('app.listen.dl_total', {
                          'size': bytesLabel(total),
                        }),
                      ),
                      for (final d in books)
                        DownloadTile(kit: kit, item: d, onOpen: () => _open(d)),
                    ],
                    ...bookFileRows(context, files, flying),
                    if (hasModel) ...[
                      _GroupHeader(
                        title: context.tr('app.downloads.group_voice'),
                      ),
                      ListTile(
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
                            color: dangerColor(context),
                          ),
                          onPressed: state == SpeechModelState.downloading
                              ? models.cancel
                              : models.remove,
                        ),
                      ),
                    ],
                  ],
                ),
        );
      },
    );
  }
}

class _GroupHeader extends StatelessWidget {
  const _GroupHeader({required this.title, this.trailing});

  final String title;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.labelSmall?.copyWith(
      letterSpacing: 0.8,
      color: theme.colorScheme.onSurfaceVariant,
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      // the total moves under the name where the two do not fit on one line, so the name is never broken mid-word
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        spacing: 12,
        runSpacing: 2,
        children: [
          Text(title.toUpperCase(), style: style),
          if (trailing != null) Text(trailing!, style: style),
        ],
      ),
    );
  }
}
