import 'package:flutter/material.dart';

import '../detail/detail_frame.dart' show showDetailSheet;

import '../anthologies/anthologies.dart';
import '../boards/board_service.dart';
import '../harness/harness.dart' show BackupPicker, SystemBackupPicker;
import '../library/library_store.dart';
import '../library/models.dart';
import 'boards_screen.dart' show BoardPicture;
import 'quote_menu.dart';
import 'library_widgets.dart';
import 'add_kind.dart';
import 'quote_form_screen.dart'
    show QuoteFormScreen, quoteColour, quoteColourName;
import '../text/language_names.dart';
import 'quote_screen.dart';
import '../l10n/l10n.dart';
import '../widgets/check_item.dart';
import '../theme/tabler.dart';
import '../theme/material_surface.dart';
import '../widgets/chip_wrap.dart';

/// How the quotes of a board are put in order.
enum BoardSort {
  newest('app.board.newest_first'),
  oldest('app.board.oldest_first'),
  text('app.board.a_to_z'),
  speaker('anthologies.form.fields.credit.label'),
  colour('common.field.colour.label'),
  favourites('app.board.favourites_first');

  const BoardSort(this.label);
  final String label;
}

/// How the quotes of a board are gathered under headings.
enum BoardGroup {
  none('app.board.no_groups'),
  speaker('anthologies.form.fields.credit.label'),
  language('common.field.language.label'),
  colour('common.field.colour.label');

  const BoardGroup(this.label);
  final String label;
}

/// The quotes in [quotes] in the order [sort] gives.
List<Quote> sortBoardQuotes(List<Quote> quotes, BoardSort sort) {
  int byText(Quote a, Quote b) =>
      a.text.toLowerCase().compareTo(b.text.toLowerCase());
  int bySpeaker(Quote a, Quote b) {
    // quotes with nobody named go last
    if (a.speaker.isEmpty != b.speaker.isEmpty) {
      return a.speaker.isEmpty ? 1 : -1;
    }
    final c = a.speaker.toLowerCase().compareTo(b.speaker.toLowerCase());
    return c != 0 ? c : byText(a, b);
  }

  final list = [...quotes];
  switch (sort) {
    case BoardSort.newest:
      list.sort((a, b) => b.notedAt.compareTo(a.notedAt));
    case BoardSort.oldest:
      list.sort((a, b) => a.notedAt.compareTo(b.notedAt));
    case BoardSort.text:
      list.sort(byText);
    case BoardSort.speaker:
      list.sort(bySpeaker);
    case BoardSort.colour:
      list.sort((a, b) {
        final c = quoteColors
            .indexOf(a.color)
            .compareTo(quoteColors.indexOf(b.color));
        return c != 0 ? c : byText(a, b);
      });
    case BoardSort.favourites:
      list.sort((a, b) {
        if (a.favorite != b.favorite) return a.favorite ? -1 : 1;
        return b.notedAt.compareTo(a.notedAt);
      });
  }
  return list;
}

/// The heading a quote falls under when grouped by [group] ('' for the group of those with none).
String boardGroupOf(Quote q, BoardGroup group) => switch (group) {
  BoardGroup.none => '',
  BoardGroup.speaker => q.speaker.trim(),
  BoardGroup.language => q.language.trim(),
  BoardGroup.colour => q.color,
};

/// One board: its picture and what it is for, then its quotes, sorted and grouped as the reader likes.
class BoardScreen extends StatefulWidget {
  const BoardScreen({
    super.key,
    required this.store,
    required this.boardId,
    this.picker,
    this.anthologies,
  });

  final LibraryStore store;
  final int boardId;
  final BackupPicker? picker;
  final AnthologyService? anthologies;

  @override
  State<BoardScreen> createState() => _BoardScreenState();
}

class _BoardScreenState extends State<BoardScreen> {
  /// Whether the bar had to cut the board's name short.
  bool _nameCut = false;

  Board? _board;
  List<Quote> _quotes = const [];
  Map<int, Work> _works = const {};
  bool _loaded = false;
  BoardSort _sort = BoardSort.newest;
  BoardGroup _group = BoardGroup.none;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final boards = await widget.store.boards();
    final board = boards.where((b) => b.id == widget.boardId).firstOrNull;
    // every quote on the board: it is sorted and grouped here, so it is read whole (no cap)
    final quotes = await widget.store.quotes(boardId: widget.boardId);
    final works = (await widget.store.worksIndex()).byId;
    if (!mounted) return;
    setState(() {
      _board = board;
      _quotes = quotes;
      _works = works;
      _loaded = true;
    });
  }

  Future<void> _open(Quote q) async {
    await showDetailSheet<Object?>(
      context,
      (_) => QuoteScreen(
        store: widget.store,
        quoteId: q.id,
        picker: widget.picker ?? const SystemBackupPicker(),
        anthologies: widget.anthologies,
      ),
    );
    await _load();
  }

  /// A new quote of its own, already filed on this board.
  Future<void> _addQuote() async {
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => QuoteFormScreen(
          store: widget.store,
          kind: AddKind.loose,
          boardId: widget.boardId,
        ),
      ),
    );
    await _load();
  }

  Widget _tile(Quote q) => QuoteTile(
    quote: q,
    work: _works[q.workId],
    onTap: () => _open(q),
    onFavourite: () async {
      await widget.store.setFavorite(q.id, !q.favorite);
      await _load();
    },
    menu: QuoteMenu(
      store: widget.store,
      quote: q,
      work: _works[q.workId],
      picker: widget.picker ?? const SystemBackupPicker(),
      anthologies: widget.anthologies,
      onChanged: _load,
    ),
  );

  String _headingOf(String key) {
    if (key.isEmpty) {
      return switch (_group) {
        BoardGroup.speaker => context.tr('app.board.nobody_named'),
        BoardGroup.language => context.tr(
          'quotes.group.residual.language.label',
        ),
        _ => context.tr('vocab.quote-kind.other.label'),
      };
    }
    return switch (_group) {
      BoardGroup.colour => quoteColourName(key),
      BoardGroup.language => languageName(key),
      _ => key,
    };
  }

  /// The board's rows, each made only when the list scrolls to it: a board can hold thousands of quotes.
  List<Widget Function()> _body(BuildContext context) {
    final theme = Theme.of(context);
    final sorted = sortBoardQuotes(_quotes, _sort);
    if (_group == BoardGroup.none) {
      return [for (final q in sorted) () => _tile(q)];
    }
    // groups in the order their first quote comes in the sorted list, those with none last
    final groups = <String, List<Quote>>{};
    for (final q in sorted) {
      groups.putIfAbsent(boardGroupOf(q, _group), () => []).add(q);
    }
    final keys = groups.keys.toList()
      ..sort((a, b) {
        if (a.isEmpty != b.isEmpty) return a.isEmpty ? 1 : -1;
        return 0;
      });
    return [
      for (final k in keys) ...[
        () => Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 16, 4),
          child: Row(
            children: [
              if (_group == BoardGroup.colour && k.isNotEmpty) ...[
                CircleAvatar(radius: 6, backgroundColor: quoteColour(k)),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: Text(
                  '${_headingOf(k)} · ${groups[k]!.length}',
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: theme.colorScheme.primary,
                  ),
                ),
              ),
            ],
          ),
        ),
        for (final q in groups[k]!) () => _tile(q),
      ],
    ];
  }

  @override
  Widget build(BuildContext context) {
    final b = _board;
    final theme = Theme.of(context);
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: ShellAppBar(
        title: Text(b?.name ?? context.tr('common.field.board.label')),
        onTitleCut: (cut) {
          if (mounted && cut != _nameCut) setState(() => _nameCut = cut);
        },
        actions: [
          // nothing to put in order or in groups on a board with no quotes
          if (_quotes.isNotEmpty) ...[
            // an empty board offers this in its middle; a list of quote cards adds from its top (ADR-0144)
            IconButton(
              tooltip: context.tr('app.add.standalone_quote'),
              icon: const Icon(Ti.plus),
              onPressed: _addQuote,
            ),
            PopupMenuButton<BoardSort>(
              tooltip: context.tr('common.filters.sort.aria'),
              icon: const Icon(Ti.arrowsSort),
              onSelected: (s) => setState(() => _sort = s),
              itemBuilder: (_) => [
                for (final s in BoardSort.values)
                  CheckItem(
                    value: s,
                    checked: s == _sort,
                    child: Text(context.tr(s.label)),
                  ),
              ],
            ),
            PopupMenuButton<BoardGroup>(
              tooltip: context.tr('app.board.group'),
              // the glyph a work's page and the shelves group by
              icon: const Icon(Ti.layoutRows),
              onSelected: (g) => setState(() => _group = g),
              itemBuilder: (_) => [
                for (final g in BoardGroup.values)
                  CheckItem(
                    value: g,
                    checked: g == _group,
                    child: Text(context.tr(g.label)),
                  ),
              ],
            ),
          ],
        ],
      ),
      body: UnderTheBar(
        builder: (context) => !_loaded
            ? const Center(child: CircularProgressIndicator())
            : b == null
            ? Center(child: Text(context.tr('app.board.this_board_is_gone')))
            : _rows(context, [
                // the buttons leave a long name no room in the bar: it is said whole here, as an anthology's is
                if (_nameCut)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
                    child: Text(b.name, style: theme.textTheme.titleLarge),
                  ),
                if (b.imagePath.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: BoardPicture(
                        name: b.imagePath,
                        width: double.infinity,
                        height: 180,
                        fallback: const SizedBox(height: 180),
                      ),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
                  child: ChipWrap(
                    compact: true,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      // an empty board says so below; "0 quotes" would say it twice
                      if (_quotes.isNotEmpty)
                        Text(
                          // a board holds quotes on their own
                          countWords('standalone_quote', _quotes.length),
                          style: theme.textTheme.labelLarge,
                        ),
                      if (b.kind != 'plain')
                        Chip(
                          label: Text(boardKindLabel(b.kind)),
                          visualDensity: VisualDensity.compact,
                        ),
                      for (final l in b.languages)
                        Chip(
                          label: Text(languageName(l)),
                          visualDensity: VisualDensity.compact,
                        ),
                      if (b.hidden)
                        Chip(
                          label: Text(context.tr('app.board.hidden')),
                          visualDensity: VisualDensity.compact,
                        ),
                    ],
                  ),
                ),
                if (b.description.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                    child: Text(
                      b.description,
                      style: theme.textTheme.bodyMedium,
                    ),
                  ),
                if (_quotes.isEmpty)
                  EmptyState(
                    icon: Ti.quote,
                    title: context.tr('app.board.no_quotes_on_this_board_yet'),
                    actions: [
                      FilledButton.icon(
                        onPressed: _addQuote,
                        icon: const Icon(Ti.plus),
                        label: Text(context.tr('app.add.standalone_quote')),
                      ),
                    ],
                  ),
              ], _body(context)),
      ),
    );
  }

  Widget _rows(
    BuildContext context,
    List<Widget> head,
    List<Widget Function()> body,
  ) => ListView.builder(
    padding: PageHead.under(context, const EdgeInsets.only(bottom: 32)),
    itemCount: head.length + body.length,
    itemBuilder: (context, i) =>
        i < head.length ? head[i] : body[i - head.length](),
  );
}
