import 'package:flutter/material.dart';

import '../../theme/danger.dart';

import '../../l10n/l10n.dart';
import '../../listen/listen_kit.dart';
import '../../listen/player/bookmark_clip.dart';
import '../../theme/tabler.dart';
import '../../listen/portion/portion.dart';
import '../../theme/icon_sizes.dart';
import '../../theme/material_surface.dart';
import 'bookmark_portion_screen.dart';
import 'listen_format.dart';

/// The words for where a bookmark has got to. Pure, so each is tested.
String bookmarkStageToken(BookmarkStage s) => switch (s) {
  BookmarkStage.pending => 'app.listen.bm_pending',
  BookmarkStage.clipped => 'app.listen.bm_clipped',
  BookmarkStage.transcribed => 'app.listen.bm_transcribed',
  BookmarkStage.queued => 'app.listen.bm_queued',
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

/// Import and checks > Bookmarks: every audiobook bookmark made on this phone with its clip and words, and what is
/// left to do for each. A transcript is text of a book, so each has Delete clip and words. It is a body, not a screen:
/// the tab holds it, and Settings > Audiobooks and voice > Bookmarks opens that tab, so there is one list and two doors.
class BookmarksList extends StatelessWidget {
  const BookmarksList({super.key, required this.kit});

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
        return list.isEmpty
            ? ListView(
                children: [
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
                padding: EdgeInsets.fromLTRB(
                  16,
                  12,
                  16,
                  32 + MediaQuery.paddingOf(context).bottom,
                ),
                children: [
                  for (final b in list)
                    _BookmarkCard(
                      clip: b,
                      // Every row opens, the one with no words and no audio too: that screen is where they are typed.
                      onOpen: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) =>
                              BookmarkPortionScreen(kit: kit, uuid: b.uuid),
                        ),
                      ),
                      // Every row can be deleted, the one still recording too: the phone stops the recording and
                      // drops the row, so a bookmark that will never be wanted is not left waiting (F-032).
                      onDelete: () => _delete(context, b),
                    ),
                ],
              );
      },
    );
  }
}

/// One bookmark, on the card the other tabs draw: its glyph and book on the first line with the menu that holds
/// Delete (ADR-0029, red as anything that deletes is, ADR-0060), and what is known of it under the title.
class _BookmarkCard extends StatelessWidget {
  const _BookmarkCard({
    required this.clip,
    required this.onOpen,
    required this.onDelete,
  });

  final BookmarkClip clip;
  final VoidCallback onOpen;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final b = clip;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final quiet = theme.textTheme.bodyMedium?.copyWith(
      color: scheme.onSurfaceVariant,
    );
    final glyph = IconTheme.of(context).size ?? IconSizes.standard;
    return SurfaceCard(
      margin: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 4, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Ti.bookmark, size: glyph),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      b.bookTitle.isEmpty ? b.itemId : b.bookTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall,
                    ),
                  ),
                  PopupMenuButton<bool>(
                    tooltip: context.tr('common.more.aria'),
                    icon: Icon(
                      Ti.dotsVertical,
                      size: IconSizes.dense,
                      color: scheme.onSurfaceVariant,
                    ),
                    onSelected: (_) => onDelete(),
                    itemBuilder: (context) => [
                      PopupMenuItem(
                        value: true,
                        child: Text(
                          context.tr('app.listen.bm_delete'),
                          style: TextStyle(color: dangerColor(context)),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              Padding(
                padding: EdgeInsetsDirectional.only(start: glyph + 12, end: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${clock(b.position)}'
                      '${b.chapterTitle.isEmpty ? '' : ' · ${b.chapterTitle}'}',
                      style: quiet,
                    ),
                    // a press whose clip could not be made is not still recording it: the line below says why
                    if (b.stage != BookmarkStage.pending ||
                        b.transcribeError == null)
                      Text(
                        context.tr(bookmarkStageToken(b.stage)),
                        style: quiet,
                      ),
                    if (b.hasWords)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          b.transcript,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                    if (b.transcribeError != null && b.waitingForWords)
                      Text(
                        context.tr(bookmarkErrorToken(b.transcribeError)),
                        style: TextStyle(color: scheme.error),
                      ),
                    // the card opens the portion screen too; the button says so, and what it is for (F-032). An added
                    // clip has nothing left to choose
                    if (b.stage != BookmarkStage.queued &&
                        (b.canChoosePortion || b.waitingForWords))
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: FilledButton.tonal(
                          onPressed: onOpen,
                          child: Text(
                            // with no words there are none to choose from: the screen is for typing them
                            b.waitingForWords
                                ? context.tr('app.listen.portion_type')
                                : b.portionStart != null && b.portionEnd != null
                                ? context.tr('app.listen.portion_row', {
                                    'range': portionRange(
                                      Portion(b.portionStart!, b.portionEnd!),
                                      clock,
                                    ),
                                  })
                                : context.tr('app.listen.portion_choose'),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
