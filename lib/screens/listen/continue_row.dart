import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../../listen/abs/abs_client.dart';
import '../../listen/abs/abs_models.dart';
import '../../listen/listen_kit.dart';
import 'abs_cover.dart';
import 'play_item.dart';
import 'progress_actions.dart';
import '../../theme/tabler.dart';
import '../../widgets/edge_fade_row.dart';
import '../../widgets/section_heading.dart';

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
      // as tall as its title needs, and scrolled where that is more than the screen
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                // said whole, as under its cover
                child: Text(
                  b.title,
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
      ),
    );
    if (choice == null || !context.mounted) return;
    if (choice == 'resume') {
      await playItem(context, widget.kit, b.id, known: b);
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

  /// How wide a book's tile is: its cover's [side]; more where the longest word of [title] would otherwise be broken
  /// in two, or where a long title would make a tall thin column (up to twice the cover). Never past the page.
  double _tileWidth(BuildContext context, String title, double side) {
    var style = DefaultTextStyle.of(context).style
        .merge(Theme.of(context).textTheme.labelMedium);
    if (MediaQuery.boldTextOf(context)) {
      style = style.copyWith(fontWeight: FontWeight.bold);
    }
    final painter = TextPainter(
      text: TextSpan(text: title, style: style),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final most = MediaQuery.sizeOf(context).width - 32;
    var width = math.min(
      math.max(side, painter.minIntrinsicWidth.ceilToDouble()),
      most,
    );
    final widest = math.min(side * 2, most);
    painter.layout(maxWidth: width);
    while (painter.computeLineMetrics().length > 4 && width < widest) {
      width = math.min(width + side / 2, widest);
      painter.layout(maxWidth: width);
    }
    painter.dispose();
    return width;
  }

  /// Whether a lone book's [title] is set beside its cover, not under it: when under the cover it would run past
  /// three lines while the rest of the row stands empty, and the room beside the cover holds its longest word whole.
  bool _beside(BuildContext context, String title, double side) {
    final room = MediaQuery.sizeOf(context).width - 32 - side - 12;
    if (room <= 0) return false;
    var style = DefaultTextStyle.of(context).style
        .merge(Theme.of(context).textTheme.labelMedium);
    if (MediaQuery.boldTextOf(context)) {
      style = style.copyWith(fontWeight: FontWeight.bold);
    }
    final painter = TextPainter(
      text: TextSpan(text: title, style: style),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final fits = painter.minIntrinsicWidth <= room;
    painter.layout(maxWidth: _tileWidth(context, title, side));
    final tall = painter.computeLineMetrics().length > 3;
    painter.dispose();
    return fits && tall;
  }

  @override
  Widget build(BuildContext context) =>
      // a poster the phone saves later (a download, or the book just played) redraws the row
      ListenableBuilder(
        listenable: widget.kit.player,
        builder: (context, _) => _shelf(context),
      );

  Widget _cover(AbsClient c, AbsBook b, double side) => AbsCover(
    // a poster already on the phone shows with no network
    uri: switch (widget.kit.player.posterOf(b.id)) {
      final path? => Uri.file(path),
      null => c.coverUri(b.id, width: (side * 2.5).round(), stamp: b.updatedAt),
    },
    size: side,
  );

  Widget _shelf(BuildContext context) {
    final c = _client;
    if (_books.isEmpty || c == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    // a title is read under its cover, so the tile widens with the reader's text: at the normal width a long word
    // ("Extraordinarily") was broken in two by large text
    final side = math.max(96.0, MediaQuery.textScalerOf(context).scale(96));
    final only = _books.length == 1 ? _books.single : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeading(context.tr('app.listen.continue_listening')),
        // one book with a long title: the title takes the empty width beside the cover, where under the cover it
        // ran to eight short lines
        if (only != null && _beside(context, only.title, side))
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 5, 16, 0),
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onLongPress: () => _menu(context, only),
              onTap: () => openBook(context, widget.kit, only),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 12,
                children: [
                  _cover(c, only, side),
                  Expanded(
                    child: Text(only.title, style: theme.textTheme.labelMedium),
                  ),
                ],
              ),
            ),
          )
        else
          EdgeFade(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              // the same air under the heading as a quote card leaves under its own
              padding: const EdgeInsets.fromLTRB(16, 5, 16, 0),
              // as tall as its tallest title at the reader's text size
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 12,
                children: [
                  for (final b in _books)
                    InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onLongPress: () => _menu(context, b),
                      onTap: () => openBook(context, widget.kit, b),
                      child: SizedBox(
                        width: _tileWidth(context, b.title, side),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _cover(c, b, side),
                            const SizedBox(height: 4),
                            // said whole: the reader is choosing what to resume, and a cut title ends mid-word
                            Text(b.title, style: theme.textTheme.labelMedium),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
