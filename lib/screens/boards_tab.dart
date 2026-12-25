import 'package:flutter/material.dart';

import '../anthologies/anthologies.dart';
import '../app_controller.dart';
import '../harness/harness.dart' show BackupPicker;
import '../l10n/l10n.dart';
import '../library/library_store.dart';
import '../quiz/quiz.dart';
import '../sync/auto_sync.dart';
import '../theme/danger.dart';
import '../theme/tabler.dart';
import '../theme/top_bar.dart';
import '../tools/work_lookup.dart';
import '../widgets/large_text.dart';
import '../widgets/swipe_pager.dart';
import 'anthologies_screen.dart';
import 'board_top.dart';
import 'conflicts_screen.dart';
import 'library_screen.dart';
import 'server_link.dart' show OfflineStrip;

/// The four boards of the Boards tab: the pages of the reader's collection.
enum BoardKind {
  library('nav.tab.library.label'),
  catalogue('nav.tab.movies.label'),
  quotes('nav.tab.quotes.label'),
  anthologies('nav.tab.anthologies.label');

  const BoardKind(this.label);

  /// The token for the board's name.
  final String label;

  LibrarySection? get section => switch (this) {
    library => LibrarySection.books,
    catalogue => LibrarySection.catalogue,
    quotes => LibrarySection.quotes,
    anthologies => null,
  };
}

/// The Boards tab: Library, Catalogue, Quotes and Anthologies as pages side by side. The header names the board you are
/// on, with an arrow each way and a dot for each board; a sideways swipe or drag (or an arrow, or a dot) moves to the next.
/// The swipe is for these pages only: the other tabs of the bar do not swipe.
///
/// The header is one surface (ADR-0121): the board's name, then the search every board shares, then what the board on
/// screen adds under it (a Quotes board's filters). The search is not swiped with the pages: the words stay in the box
/// and search whichever board is showing.
class BoardsTab extends StatefulWidget {
  const BoardsTab({
    super.key,
    required this.store,
    required this.picker,
    required this.boards,
    required this.goTo,
    this.searchTo,
    this.anthologies,
    this.lookup,
    this.auto,
    this.quiz,
    this.controller,
    this.onBoard,
    this.nameKey,
  });

  /// Told which board is shown when it changes.
  final ValueChanged<BoardKind>? onBoard;

  /// Hung on the board's name at the top, for the tour to point at.
  final Key? nameKey;

  final LibraryStore store;
  final BackupPicker picker;

  /// Which boards are shown, in order (the reader may hide some in Settings).
  final List<BoardKind> boards;

  /// Set to a board to bring it into view, from outside (a button on Home).
  final ValueNotifier<BoardKind?> goTo;

  /// Words for the Library board to search for, from outside (the search box on Home).
  final ValueNotifier<String?>? searchTo;
  final AnthologyService? anthologies;
  final WorkLookup? lookup;
  final AutoSync? auto;
  final QuizService? quiz;
  final AppController? controller;

  @override
  State<BoardsTab> createState() => _BoardsTabState();
}

class _BoardsTabState extends State<BoardsTab> {
  late final ValueNotifier<int> _page = ValueNotifier(0);

  /// The words every board is searched by.
  final _query = TextEditingController();

  /// Where each board puts what it adds to the header.
  final _slots = {for (final k in BoardKind.values) k: BoardTopSlot()};

  @override
  void initState() {
    super.initState();
    widget.goTo.addListener(_goTo);
    _page.addListener(_told);
    // The tab is built the first time it is opened, which can be by the very button that asked for a board (Home's
    // tiles, its search): the ask is already waiting.
    if (widget.goTo.value != null) _goTo();
  }

  @override
  void dispose() {
    widget.goTo.removeListener(_goTo);
    _page.dispose();
    _query.dispose();
    for (final s in _slots.values) {
      s.dispose();
    }
    super.dispose();
  }

  void _told() {
    final i = _page.value;
    if (i >= 0 && i < widget.boards.length) {
      widget.onBoard?.call(widget.boards[i]);
    }
  }

  void _goTo() {
    final k = widget.goTo.value;
    if (k == null) return;
    final i = widget.boards.indexOf(k);
    if (i >= 0) _page.value = i;
    widget.goTo.value = null;
  }

  Widget _board(BoardKind k) => switch (k) {
    BoardKind.anthologies => AnthologiesScreen(
      key: ValueKey(k),
      service: widget.anthologies!,
      picker: widget.picker,
      quiz: widget.quiz,
      controller: widget.controller,
      embedded: true,
      query: _query,
      top: _slots[k],
    ),
    _ => LibraryScreen(
      key: ValueKey(k),
      store: widget.store,
      picker: widget.picker,
      anthologies: widget.anthologies,
      lookup: widget.lookup,
      auto: widget.auto,
      section: k.section!,
      embedded: true,
      searchTo: k == BoardKind.library ? widget.searchTo : null,
      query: _query,
      top: _slots[k],
      // a search that finds nothing here can be taken to another shelf, with the words still in the box
      elsewhere: {
        for (final o in widget.boards)
          if (o != k && (o == BoardKind.library || o == BoardKind.catalogue))
            o.section!: () => widget.goTo.value = o,
      },
    ),
  };

  @override
  Widget build(BuildContext context) {
    final boards = widget.boards;
    if (boards.isEmpty) return const SizedBox.shrink();
    // the boards run under their header as every page runs under its bar: the header floats as one surface, the page
    // fades out under it and the shadow at the top of the screen falls over it (ADR-0119, ADR-0121)
    return UnderTopBar(
      bar: ValueListenableBuilder<int>(
        valueListenable: _page,
        builder: (context, i, _) {
          final at = i.clamp(0, boards.length - 1);
          final slot = _slots[boards[at]]!;
          return ListenableBuilder(
            listenable: slot,
            builder: (context, _) {
              final part = slot.partIn(context);
              // the name, then the search, always in these places: the box keeps its words and its cursor as the
              // boards go by under it
              final name = _header(context, at, part?.add);
              final sideways = isSideways(context);
              final search = TopBarSearch(
                controller: _query,
                part: part,
                beside: sideways,
              );
              return SearchTop(
                children: [
                  // on a phone on its side the two share one row, or the top takes the page (ADR-0149)
                  if (sideways)
                    Row(
                      children: [
                        // the search has the more of it: its hint is a sentence, the name one word
                        Expanded(flex: 5, child: name),
                        Expanded(flex: 7, child: search),
                      ],
                    )
                  else ...[
                    name,
                    search,
                  ],
                  ...?part?.under,
                  const OfflineStrip(),
                ],
              );
            },
          );
        },
      ),
      child: SwipePager(
        tab: _page,
        children: [for (final k in boards) _board(k)],
      ),
    );
  }

  /// A sync running, or the conflicts waiting for the reader (a press settles them).
  Widget _syncState(BuildContext context, AutoSync auto) => ListenableBuilder(
    listenable: auto,
    builder: (context, _) {
      final n = auto.conflicts.length;
      if (n > 0) {
        return IconButton(
          visualDensity: VisualDensity.compact,
          tooltip: trn('app.count.sync_conflicts', n),
          icon: Badge(
            backgroundColor: dangerColor(context),
            textColor: Theme.of(context).colorScheme.onError,
            label: Text(countText(n)),
            child: const Icon(Ti.refreshAlert),
          ),
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => ConflictsScreen(auto: auto),
            ),
          ),
        );
      }
      if (auto.syncing) {
        return const Padding(
          padding: EdgeInsets.all(10),
          child: SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        );
      }
      return const SizedBox.shrink();
    },
  );

  /// The name of the board you are on, an arrow each way and a dot for each board; a sync running or the conflicts
  /// waiting at its end, and the board's [add] button where it stands in the top (ADR-0144).
  Widget _header(BuildContext context, int at, Widget? add) {
    final boards = widget.boards;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        IconButton(
          key: const ValueKey('board-previous'),
          tooltip: context.tr('app.boards_tab.previous'),
          onPressed: at == 0 ? null : () => _page.value = at - 1,
          icon: const Icon(Ti.chevronLeft),
        ),
        // room as wide as the add button, so the name stays where it is on the other boards; large text needs the
        // width for the name
        if (add != null && !isLargeText(context))
          const Visibility(
            visible: false,
            maintainSize: true,
            maintainAnimation: true,
            maintainState: true,
            child: IconButton(onPressed: null, icon: Icon(Ti.plus)),
          ),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // at least as tall as the arrow buttons, so the arrows sit on the title's line and not on the title
              // with the dots under it
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Center(
                  widthFactor: 1,
                  // a name too wide for the room between the buttons is drawn smaller, never broken in two
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      key: widget.nameKey,
                      context.tr(boards[at].label),
                      style: theme.textTheme.titleLarge,
                    ),
                  ),
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var d = 0; d < boards.length; d++)
                    GestureDetector(
                      onTap: () => _page.value = d,
                      behavior: HitTestBehavior.opaque,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 3,
                          vertical: 4,
                        ),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          width: d == at ? 18 : 6,
                          height: 6,
                          decoration: BoxDecoration(
                            color: d == at
                                ? scheme.primary
                                : scheme.outlineVariant,
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 4),
            ],
          ),
        ),
        if (widget.auto != null) _syncState(context, widget.auto!),
        ?add,
        IconButton(
          key: const ValueKey('board-next'),
          tooltip: context.tr('app.boards_tab.next'),
          onPressed: at == boards.length - 1
              ? null
              : () => _page.value = at + 1,
          icon: const Icon(Ti.chevronRight),
        ),
      ],
    );
  }
}
