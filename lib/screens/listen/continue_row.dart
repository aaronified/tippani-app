import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../../listen/abs/abs_client.dart';
import '../../listen/abs/abs_models.dart';
import '../../listen/listen_kit.dart';
import 'abs_book_screen.dart';
import 'abs_cover.dart';
import 'player_screen.dart';
import 'progress_actions.dart';
import '../../theme/tabler.dart';

/// Home's "Continue listening": the books the listener is partway through, as a row of covers. It is there only
/// while an Audiobookshelf sign-in exists, and says nothing when the server cannot be reached or nothing is
/// started: Home is not the place to report a server's trouble.
class ContinueListeningRow extends StatefulWidget {
  const ContinueListeningRow({super.key, required this.kit});

  final ListenKit kit;

  @override
  State<ContinueListeningRow> createState() => _ContinueListeningRowState();
}

class _ContinueListeningRowState extends State<ContinueListeningRow> {
  AbsClient? _client;
  List<AbsBook> _books = const [];

  @override
  void initState() {
    super.initState();
    widget.kit.abs.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    widget.kit.abs.removeListener(_load);
    _client?.close();
    super.dispose();
  }

  Future<void> _load() async {
    final c = widget.kit.abs.client();
    if (c == null) {
      if (mounted) setState(() => _books = const []);
      return;
    }
    _client?.close();
    _client = c;
    try {
      final books = await c.inProgress();
      if (mounted && _client == c) {
        setState(() => _books = books.take(8).toList());
      }
    } on AbsException {
      // quiet: the Library page says what is wrong
    }
  }

  /// A long press on a book: pick it up where it was left, take it off Continue listening, or reset where
  /// the listener is in it. The last two are done on the Audiobookshelf server.
  Future<void> _menu(BuildContext context, AbsBook b) async {
    final c = _client;
    if (c == null) return;
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(
                b.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            ListTile(
              leading: const Icon(Ti.playerPlayFilled),
              title: Text(context.tr('app.listen.resume')),
              onTap: () => Navigator.pop(context, 'resume'),
            ),
            ListTile(
              leading: const Icon(Ti.playlistX),
              title: Text(context.tr('app.listen.remove_from_continue')),
              onTap: () => Navigator.pop(context, 'remove'),
            ),
            ListTile(
              leading: const Icon(Ti.restore),
              title: Text(context.tr('app.listen.reset_progress')),
              onTap: () => Navigator.pop(context, 'reset'),
            ),
          ],
        ),
      ),
    );
    if (choice == null || !context.mounted) return;
    if (choice == 'resume') {
      await widget.kit.player.play(
        itemId: b.id,
        title: b.title,
        author: b.author,
        coverUrl: c.coverUri(b.id, width: 600, stamp: b.updatedAt).toString(),
      );
      if (context.mounted) await openPlayer(context, widget.kit);
      return;
    }
    final done = await runProgressAction(
      context,
      widget.kit,
      c,
      b.id,
      choice == 'reset'
          ? ProgressAction.reset
          : ProgressAction.removeFromContinue,
    );
    if (done) await _load();
  }

  @override
  Widget build(BuildContext context) =>
      // a poster the phone saves later (a download, or the book just played) redraws the row
      ListenableBuilder(
        listenable: widget.kit.player,
        builder: (context, _) => _shelf(context),
      );

  Widget _shelf(BuildContext context) {
    final c = _client;
    if (_books.isEmpty || c == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
          child: Text(
            context.tr('app.listen.continue_listening'),
            style: theme.textTheme.titleMedium,
          ),
        ),
        SizedBox(
          height: 148,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: _books.length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (context, i) {
              final b = _books[i];
              return InkWell(
                borderRadius: BorderRadius.circular(8),
                onLongPress: () => _menu(context, b),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        AbsBookScreen(kit: widget.kit, itemId: b.id, known: b),
                  ),
                ),
                child: SizedBox(
                  width: 96,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AbsCover(
                        // a poster already on the phone shows with no network
                        uri: switch (widget.kit.player.posterOf(b.id)) {
                          final path? => Uri.file(path),
                          null => c.coverUri(
                            b.id,
                            width: 240,
                            stamp: b.updatedAt,
                          ),
                        },
                        size: 96,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        b.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelMedium,
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 8),
      ],
    );
  }
}
