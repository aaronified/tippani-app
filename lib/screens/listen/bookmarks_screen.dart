import 'package:flutter/material.dart';

import '../../theme/danger.dart';

import '../../l10n/l10n.dart';
import '../../listen/listen_kit.dart';
import '../../listen/player/bookmark_clip.dart';
import '../../theme/material_surface.dart';
import '../../theme/tabler.dart';
import '../../listen/portion/portion.dart';
import 'bookmark_portion_screen.dart';
import 'bookmarks_links.dart' show ImportsLink;
import 'listen_format.dart';

/// The words for where a bookmark has got to. Pure, so each is tested.
String bookmarkStageToken(BookmarkStage s) => switch (s) {
  BookmarkStage.pending => 'app.listen.bm_pending',
  BookmarkStage.clipped => 'app.listen.bm_clipped',
  BookmarkStage.transcribed => 'app.listen.bm_transcribed',
  BookmarkStage.queued => 'app.listen.bm_queued',
  BookmarkStage.titled => 'app.listen.bm_titled',
};

/// The words for why a clip has no words yet, from the code the phone's speech service gave. An unknown code (and the
/// service's own `recogniser_<n>` ones) gets the general sentence. Pure, so each is tested.
String bookmarkErrorToken(String? code) => switch (code) {
  'unsupported' => 'app.listen.bm_err_unsupported',
  'permission' => 'app.listen.bm_err_permission',
  'no_speech' => 'app.listen.bm_err_no_speech',
  'language' => 'app.listen.bm_err_language',
  'network' => 'app.listen.bm_err_network',
  'no_recogniser' => 'app.listen.bm_err_no_recogniser',
  'online_not_allowed' => 'app.listen.bm_err_online_not_allowed',
  'timeout' => 'app.listen.bm_err_timeout',
  'decode' => 'app.listen.bm_err_decode',
  'too_short' => 'app.listen.bm_err_too_short',
  'no_audio' => 'app.listen.bm_err_no_audio',
  _ => 'app.listen.bm_error',
};

/// Server tab > Audiobookshelf > Bookmarks: every audiobook bookmark made on this phone with its clip and words, and what
/// is left to do for each. A transcript is text of a book, so each has Delete clip and words.
class BookmarksScreen extends StatelessWidget {
  const BookmarksScreen({super.key, required this.kit});

  final ListenKit kit;

  Future<void> _delete(BuildContext context, BookmarkClip b) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.tr('app.listen.bm_delete')),
        content: Text(context.tr('app.listen.bm_delete_body')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.tr('common.action.cancel.label')),
          ),
          FilledButton(
            style: dangerFilledStyle(context),
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.tr('app.listen.remove')),
          ),
        ],
      ),
    );
    if (yes == true) await kit.player.deleteClip(b.uuid);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: kit.player,
      builder: (context, _) {
        final list = kit.player.bookmarks;
        return Scaffold(
          appBar: ShellAppBar(
            title: Text(
              context.tr('app.listen.bookmarks_count', {'n': list.length}),
            ),
          ),
          body: list.isEmpty
              ? ListView(
                  children: [
                    const ImportsLink(),
                    Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        context.tr('app.listen.bm_none'),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ],
                )
              : ListView(
                  children: [
                    const ImportsLink(),
                    for (final b in list)
                      ListTile(
                        onTap: b.canChoosePortion
                            ? () => Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => BookmarkPortionScreen(
                                    kit: kit,
                                    uuid: b.uuid,
                                  ),
                                ),
                              )
                            : null,
                        leading: const Icon(Ti.bookmark),
                        title: Text(
                          b.bookTitle.isEmpty ? b.itemId : b.bookTitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${clock(b.position)}'
                              '${b.chapterTitle.isEmpty ? '' : ' · ${b.chapterTitle}'}',
                            ),
                            Text(context.tr(bookmarkStageToken(b.stage))),
                            if (b.canChoosePortion)
                              Text(
                                b.portionStart != null && b.portionEnd != null
                                    ? context.tr('app.listen.portion_row', {
                                        'range': portionRange(
                                          Portion(
                                            b.portionStart!,
                                            b.portionEnd!,
                                          ),
                                          clock,
                                        ),
                                      })
                                    : context.tr('app.listen.portion_choose'),
                              ),
                            if (b.hasWords)
                              Text(
                                b.transcript,
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            if (b.transcribeError != null && b.waitingForWords)
                              Text(
                                context.tr(
                                  bookmarkErrorToken(b.transcribeError),
                                ),
                                style: TextStyle(
                                  color: Theme.of(context).colorScheme.error,
                                ),
                              ),
                          ],
                        ),
                        isThreeLine: true,
                        trailing: b.hasClip || b.hasWords
                            ? IconButton(
                                tooltip: context.tr('app.listen.bm_delete'),
                                icon: Icon(
                                  Ti.trash,
                                  color: dangerColor(context),
                                ),
                                onPressed: () => _delete(context, b),
                              )
                            : null,
                      ),
                  ],
                ),
        );
      },
    );
  }
}
