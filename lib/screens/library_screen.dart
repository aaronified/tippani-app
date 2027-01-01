import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../widgets/floating_button.dart';

import '../detail/detail_frame.dart' show showDetailSheet;

import '../harness/harness.dart' show BackupPicker;
import '../library/follow_library.dart';
import '../library/library_store.dart';
import '../library/works_index.dart';
import '../anthologies/anthologies.dart';
import '../library/models.dart';
import '../tools/work_lookup.dart';
import 'series_add.dart';
import '../sync/auto_sync.dart';
import 'conflicts_screen.dart';
import 'boards_screen.dart';
import '../library/quote_chips.dart';
import '../widgets/edge_fade_row.dart';
import '../widgets/fitting_segments.dart';
import 'quote_chips_row.dart' show PersonChip, pressChip;
import 'board_top.dart';
import 'bulk_bar.dart';
import 'quote_menu.dart';
import 'filtered_quotes_screen.dart';
import 'library_widgets.dart';
import '../tags/tag_service.dart';
import 'quote_form_screen.dart';
import '../people/people_directory.dart';
import '../listen/listen_scope.dart';
import '../widgets/did_you_mean.dart';
import '../widgets/token_search.dart';
import 'tags_screen.dart';
import 'quote_screen.dart';
import '../search/search_service.dart' show LocalSearch;
import 'work_form_screen.dart';
import 'work_screen.dart';
import 'work_filter_ui.dart' show ShelfNoun;
import 'works_view.dart';
import 'server_link.dart' show OfflineStrip;
import '../l10n/l10n.dart';
import '../theme/danger.dart';
import '../theme/tabler.dart';
import '../theme/material_surface.dart';
import '../theme/icon_sizes.dart';
import '../theme/elevation.dart';
import '../widgets/page_foot.dart';
import '../text/soft_breaks.dart';
import '../widgets/app_chip.dart';

enum _Mode { quotes, works }

/// Which part of the library a [LibraryScreen] shows. The app's navigation has one screen for each of the first three
/// (as the web app has its Library, Catalogue and Quotes); [all] is the whole library with a switch between quotes and
/// works.
enum LibrarySection {
  all,

  /// Books (and works of no particular kind).
  books,

  /// Films, shows and games.
  catalogue,

  /// Quotes, with their boards.
  quotes,
}

/// The library on the phone: every quote and work, searchable, with the way to add, open, favourite and
/// export them. It reads only the local [LibraryStore], so it works with no server.
class LibraryScreen extends StatefulWidget {
  const LibraryScreen({
    super.key,
    required this.store,
    required this.picker,
    this.anthologies,
    this.lookup,
    this.auto,
    this.section = LibrarySection.all,
    this.embedded = false,
    this.searchTo,
    this.query,
    this.top,
    this.elsewhere = const {},
  });

  /// The other shelves a search that found nothing here can be taken to, each with what brings it on screen.
  final Map<LibrarySection, VoidCallback> elsewhere;

  /// The box's words, when they are shared with other boards (the Boards tab's one search); null: its own.
  final TextEditingController? query;

  /// Where a board puts its part of the Boards tab's header: the search's hint, what the words found, the filters,
  /// the selection's actions. Null: the screen draws its own top.
  final BoardTopSlot? top;

  /// Set to words to have this screen search for them, from outside (the search box on Home). Cleared once taken.
  final ValueNotifier<String?>? searchTo;

  /// Drawn inside the Boards tab, whose header names the board and holds the search: no top of its own, and Manage
  /// boards is a chip.
  final bool embedded;

  /// Which part is shown; the default is all of it.
  final LibrarySection section;

  final LibraryStore store;
  final BackupPicker picker;
  final AnthologyService? anthologies;
  final WorkLookup? lookup;

  /// Shows that a sync is running and how many conflicts wait; null hides both.
  final AutoSync? auto;

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen>
    with FollowsLibrary<LibraryScreen> {
  /// How many quotes are read at a time: the list reads the next page as the reader nears the end of it.
  static const _pageSize = 60;

  /// How long the box waits after a key before it searches: typing a word quickly is one search, not one per letter.
  static const _typingPause = Duration(milliseconds: 250);

  late _Mode _mode = switch (widget.section) {
    LibrarySection.books || LibrarySection.catalogue => _Mode.works,
    _ => _Mode.quotes,
  };

  bool _inSection(Work w) {
    final screen =
        w.kind == WorkKind.film ||
        w.kind == WorkKind.show ||
        w.kind == WorkKind.game;
    return switch (widget.section) {
      LibrarySection.books => !screen,
      LibrarySection.catalogue => screen,
      _ => true,
    };
  }

  late final TextEditingController _search =
      widget.query ?? TextEditingController();

  /// The words this screen last saw in the box: the box also tells of a cursor moved, which is not a search.
  late String _seen = _search.text;
  bool _favourites = false;
  String? _tag;

  /// null: every board; [_noBoard]: quotes on no board; otherwise a board's id.
  int? _boardFilter;
  static const _noBoard = -1;
  bool _groupByBoard = false;
  List<Board> _boards = const [];
  List<String> _knownTags = const [];
  List<Quote> _quotes = const [];

  /// Every quote the narrowing matches, however many of them [_quotes] has read so far.
  int _total = 0;

  /// Reads more of the same list from [offset] ([limit] null: all the rest); null before the first load.
  Future<List<Quote>> Function(int offset, int? limit)? _more;

  /// What the list was narrowed by when it was read: a load for the same narrowing keeps as many quotes as were
  /// already read (so the reader keeps their place), a load for a new one starts at one page.
  String? _narrowedBy;
  bool _readingMore = false;

  /// Bumped by every load, so a page read for an older list is not added to a newer one.
  int _listGen = 0;
  Timer? _typing;
  List<Work> _works = const [];
  Map<int, int> _quoteCounts = const {};

  /// What the lists on screen were searched for, to mark in them.
  String _highlight = '';

  /// The words the lists were searched for instead, when what was typed found nothing and its typos were
  /// corrected; '' otherwise.
  String _corrected = '';

  /// The people and the tags the words name, offered as buttons under the box: one box finds them as well as titles
  /// and lines.
  List<QuoteChip> _people = const [];

  /// The words last searched for, and what they found elsewhere where they found nothing here.
  String _asked = '';
  int _quotesElsewhere = 0;
  Map<LibrarySection, int> _worksElsewhere = const {};
  List<String> _tagHits = const [];

  /// The text the reader asked to have searched exactly as typed ("Search instead for"); typing more ends it.
  String? _exactFor;

  /// What was typed, when [_corrected] stands in for it.
  String _typed = '';

  /// The quotes (or, in the works list, the works) the reader has selected, by id. Empty: not selecting.
  final _picked = <int>{};
  bool get _selecting => _picked.isNotEmpty;

  void _toggle(int id) => setState(() {
    if (!_picked.add(id)) _picked.remove(id);
  });

  void _endSelecting() => setState(_picked.clear);

  /// A bulk change is done: leave selecting and read the library again.
  void _bulkDone() {
    if (!mounted) return;
    setState(_picked.clear);
    _load();
  }

  WorksIndex _shelf = WorksIndex(const []);
  Map<int, Work> get _byId => _shelf.byId;
  LibraryCounts? _counts;
  bool _loaded = false;

  /// Only the newest request may fill the list: a slow search must not overwrite a faster, newer one.
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _search.addListener(_queryChanged);
    widget.top?.part = _boardPart;
    widget.searchTo?.addListener(_searchFromOutside);
    if (widget.searchTo?.value != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _searchFromOutside());
    }
    _load();
    // The sections are separate screens over one library: a change made in one (or by a sync) shows in the others,
    // through FollowsLibrary, which listens to the store's updates.
    widget.auto?.addListener(_onSync);
  }

  @override
  LibraryStore get library => widget.store;

  bool _wasSyncing = false;

  /// Reads the library again: one load at a time, however often it is asked (FollowsLibrary).
  Future<void> _load() {
    _typing?.cancel();
    _typing = null;
    return reload();
  }

  /// Whatever changed the box's words (a key, a suggestion, its clear button, another board), search for them.
  void _queryChanged() {
    if (_search.text == _seen) return;
    _seen = _search.text;
    _keyTyped();
  }

  /// The header of the Boards tab draws this screen's part from its state, so it is drawn again with every change.
  @override
  void setState(VoidCallback fn) {
    super.setState(fn);
    widget.top?.changed();
  }

  /// A key in the search box: search once the reader pauses. An emptied box (its clear button) waits for nothing.
  void _keyTyped() {
    _typing?.cancel();
    _typing = Timer(_search.text.isEmpty ? Duration.zero : _typingPause, () {
      _typing = null;
      _load();
    });
  }

  void _searchFromOutside() {
    final words = widget.searchTo?.value;
    if (words == null || !mounted) return;
    widget.searchTo!.value = null;
    _search.text = words;
    _exactFor = null;
    _load();
  }

  void _onSync() {
    final syncing = widget.auto?.syncing ?? false;
    if (_wasSyncing && !syncing) _load();
    _wasSyncing = syncing;
  }

  @override
  void dispose() {
    _typing?.cancel();
    widget.auto?.removeListener(_onSync);
    widget.searchTo?.removeListener(_searchFromOutside);
    _search.removeListener(_queryChanged);
    widget.top?.part = null;
    if (widget.query == null) _search.dispose();
    super.dispose();
  }

  @override
  Future<void> loadLibrary() async {
    final me = ++_request;
    // the shelf every screen shares, read once until a work changes
    final shelf = await widget.store.worksIndex();
    final all = shelf.works;
    final counts = await widget.store.counts();
    final quoteCounts = await widget.store.quoteCounts();
    // suggestions only: a store that cannot list its tags just suggests none
    var knownTags = <String>[];
    try {
      knownTags = await widget.store.tags();
    } on Object {
      // none to suggest
    }
    // in the order the reader put them in (the server's), the rest by name
    final boards = await widget.store.boards()
      ..sort((x, y) {
        final p = (x.pos ?? 1 << 30).compareTo(y.pos ?? 1 << 30);
        return p != 0
            ? p
            : x.name.toLowerCase().compareTo(y.name.toLowerCase());
      });
    final sq = parseSearch(_search.text);
    final byWord = [sq.text, ?sq.by].where((s) => s.isNotEmpty).join(' ');
    final inWork = sq.inWork == null
        ? null
        : all
              .where(
                (w) => w.title.toLowerCase().contains(sq.inWork!.toLowerCase()),
              )
              .map((w) => w.id)
              .firstOrNull;
    final mode = _mode;
    final narrowedBy = [
      mode,
      _search.text,
      _favourites,
      _tag,
      _boardFilter,
      _groupByBoard,
    ].join('\u0000');
    // A page; or, for the same narrowing, as many as were read already (a reload keeps the reader's place); or every
    // one when grouped by board, where each board's heading counts its own.
    final int? want = _groupByBoard
        ? null
        : narrowedBy == _narrowedBy
        ? math.max(_pageSize, _quotes.length)
        : _pageSize;
    Future<List<Quote>> readQuotes(String words, int offset, int? limit) =>
        widget.store.quotes(
          query: words,
          workId: sq.inWork != null ? (inWork ?? -1) : null,
          favouritesOnly: _favourites,
          tag: sq.tag ?? _tag,
          boardId: _boardFilter != null && _boardFilter != _noBoard
              ? _boardFilter
              : null,
          unfiled: _boardFilter == _noBoard,
          standalone: widget.section == LibrarySection.quotes,
          limit: limit,
          offset: offset,
        );
    Future<int> countQuotes(String words) => widget.store.countQuotes(
      query: words,
      workId: sq.inWork != null ? (inWork ?? -1) : null,
      favouritesOnly: _favourites,
      tag: sq.tag ?? _tag,
      boardId: _boardFilter != null && _boardFilter != _noBoard
          ? _boardFilter
          : null,
      unfiled: _boardFilter == _noBoard,
      standalone: widget.section == LibrarySection.quotes,
    );
    Future<List<Quote>> findQuotes(String words) => mode == _Mode.quotes
        ? readQuotes(words, 0, want)
        : Future.value(const <Quote>[]);
    Future<List<Work>> findWorks(String words) async => _mode == _Mode.works
        ? [
            for (final w in await widget.store.works(query: words))
              if (_inSection(w)) w,
          ]
        : const <Work>[];
    var quotes = await findQuotes(byWord);
    var works = await findWorks(byWord);
    // nothing found: try once more with the typos in the words corrected, and say so
    var shown = byWord;
    var corrected = '';
    if (quotes.isEmpty &&
        works.isEmpty &&
        byWord.isNotEmpty &&
        _exactFor != _search.text) {
      final fixed = await LocalSearch(widget.store)
          .correctedWords(byWord, includeQuotes: _mode == _Mode.quotes);
      if (fixed != null) {
        final q2 = await findQuotes(fixed);
        final w2 = await findWorks(fixed);
        if (q2.isNotEmpty || w2.isNotEmpty) {
          quotes = q2;
          works = w2;
          shown = fixed;
          corrected = fixed;
        }
      }
    }
    // the whole count only when a page came back full: a short page is all there is
    final total = mode != _Mode.quotes
        ? 0
        : want == null || quotes.length < want
        ? quotes.length
        : await countQuotes(shown);
    // words that found nothing here: what they find on the other shelves and among the quotes, to offer as a way on
    var quotesElsewhere = 0;
    final worksElsewhere = <LibrarySection, int>{};
    final nothing = mode == _Mode.quotes ? quotes.isEmpty : works.isEmpty;
    if (nothing && byWord.isNotEmpty) {
      quotesElsewhere = await widget.store.countQuotes(query: byWord);
      if (widget.elsewhere.isNotEmpty) {
        for (final w in await widget.store.works(query: byWord)) {
          final screen =
              w.kind == WorkKind.film ||
              w.kind == WorkKind.show ||
              w.kind == WorkKind.game;
          final at = screen ? LibrarySection.catalogue : LibrarySection.books;
          if (widget.elsewhere.containsKey(at)) {
            worksElsewhere[at] = (worksElsewhere[at] ?? 0) + 1;
          }
        }
      }
    }
    final named = await LocalSearch(widget.store).lookups(byWord);
    // a newer ask is waiting (a key, a change): what this read is already out of date
    if (!mounted || me != _request || reloadPending) return;
    setState(() {
      _people = named.people;
      _asked = byWord;
      _quotesElsewhere = quotesElsewhere;
      _worksElsewhere = worksElsewhere;
      _tagHits = named.tags;
      _shelf = shelf;
      _total = total;
      _narrowedBy = narrowedBy;
      _listGen++;
      _more = (offset, limit) => readQuotes(shown, offset, limit);
      _knownTags = knownTags;
      _boards = boards;
      _counts = counts;
      _quoteCounts = quoteCounts;
      _quotes = quotes;
      _works = works;
      _highlight = shown;
      _corrected = corrected;
      _typed = byWord;
      _loaded = true;
    });
  }

  /// What the search box can suggest after `tag:`, `by:` and `in:`. Asked on every key, so it is made once per
  /// shelf, from the names the shared index already split out of the credits.
  SearchSources _searchSources() {
    final dir = PeopleDirectoryScope.of(context);
    final kept = _sources;
    if (kept != null &&
        identical(kept.shelf, _shelf) &&
        identical(kept.dir, dir) &&
        identical(kept.tags, _knownTags)) {
      return kept.sources;
    }
    final seen = <String>{};
    final people = <String>[];
    void add(String n) {
      final t = n.trim();
      if (t.isNotEmpty && seen.add(t.toLowerCase())) people.add(t);
    }

    _shelf.people.forEach(add);
    for (final k in const ['author', 'director', 'speaker', 'actor']) {
      (dir?.names(k) ?? const <String>[]).forEach(add);
    }
    final made = SearchSources(
      tags: _knownTags,
      people: people,
      works: _shelf.titles,
    );
    _sources = (shelf: _shelf, dir: dir, tags: _knownTags, sources: made);
    return made;
  }

  ({WorksIndex shelf, Object? dir, List<String> tags, SearchSources sources})?
  _sources;

  Future<void> _addQuote() async {
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => QuoteFormScreen(store: widget.store)),
    );
    await _load();
  }

  Future<void> _mergeSeries(String series) async {
    await offerSeriesMerge(context, store: widget.store, series: series);
    await _load();
  }

  Future<void> _addToSeries(String series) async {
    await offerSeriesAdd(
      context,
      store: widget.store,
      lookup: widget.lookup,
      series: series,
    );
    await _load();
  }

  Future<void> _addWork() async {
    await Navigator.of(context).push<Work>(
      MaterialPageRoute(
        builder: (_) => WorkFormScreen(
          store: widget.store,
          lookup: widget.lookup,
          initialKind: widget.section == LibrarySection.catalogue
              ? WorkKind.film
              : WorkKind.book,
        ),
      ),
    );
    await _load();
  }

  /// Shows the library for a name pressed on a chip: the search box holds it and every other narrowing is cleared.
  Future<void> _applyChip(Object? result) async {
    if (result is! ChipFilter) return;
    setState(() {
      _mode = _Mode.quotes;
      _search.text = result.name;
      _favourites = false;
      _tag = null;
      _boardFilter = null;
    });
  }

  Future<void> _openQuote(Quote q) async {
    final result = await showDetailSheet<Object?>(
      context,
      (_) => QuoteScreen(
        store: widget.store,
        quoteId: q.id,
        picker: widget.picker,
        anthologies: widget.anthologies,
      ),
    );
    await _applyChip(result);
    await _load();
  }

  Future<void> _openWork(Work w) async {
    final result = await showWorkSheet<Object?>(
      context,
      store: widget.store,
      workId: w.id,
      picker: widget.picker,
      anthologies: widget.anthologies,
      lookup: widget.lookup,
    );
    await _applyChip(result);
    await _load();
  }

  Future<void> _manageBoards() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => BoardsScreen(
          store: widget.store,
          picker: widget.picker,
          anthologies: widget.anthologies,
          auto: widget.auto,
        ),
      ),
    );
    // a board may have been deleted while it was the filter
    if (_boardFilter != null &&
        _boardFilter != _noBoard &&
        !(await widget.store.boards()).any((b) => b.id == _boardFilter)) {
      _boardFilter = null;
    }
    await _load();
  }

  Future<void> _pickBoard() async {
    final picked = await showModalBottomSheet<int>(
      context: context,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            ListTile(
              title: Text(context.tr('app.bulk_bar.no_board')),
              selected: _boardFilter == _noBoard,
              onTap: () => Navigator.of(context).pop(_noBoard),
            ),
            if (_boards.isEmpty)
              ListTile(
                title: Text(
                  context.tr('app.library.no_boards_yet_make_one_from'),
                ),
              )
            else
              // a hidden board is left out, unless it is the one being filtered by
              for (final b in _boards.where(
                (b) => !b.hidden || b.id == _boardFilter,
              ))
                ListTile(
                  title: Text(b.name),
                  trailing: Text(
                    context.tr('app.library.quotes', {'quotes': b.quotes}),
                  ),
                  selected: b.id == _boardFilter,
                  onTap: () => Navigator.of(context).pop(b.id),
                ),
          ],
        ),
      ),
    );
    if (picked == null) return;
    setState(() => _boardFilter = picked);
    await _load();
  }

  Future<void> _pickTag() async {
    final tags = await widget.store.tags();
    if (!mounted) return;
    const manage = '\u0000manage';
    final picked = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            if (tags.isEmpty)
              ListTile(title: Text(context.tr('app.library.no_tags_yet')))
            else
              for (final t in tags)
                ListTile(
                  title: BreakableText('#$t'),
                  selected: t == _tag,
                  onTap: () => Navigator.of(context).pop(t),
                ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Ti.tag),
              title: Text(context.tr('app.library.manage_tags')),
              subtitle: Text(
                context.tr('app.library.rename_colour_merge_delete'),
              ),
              onTap: () => Navigator.of(context).pop(manage),
            ),
          ],
        ),
      ),
    );
    if (picked == null || !mounted) return;
    if (picked == manage) {
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => TagsScreen(
            store: widget.store,
            picker: widget.picker,
            service: TagServiceScope.of(context),
            anthologies: widget.anthologies,
          ),
        ),
      );
      if (_tag != null && !(await widget.store.tags()).contains(_tag)) {
        _tag = null;
      }
      await _load();
      return;
    }
    setState(() => _tag = picked);
    await _load();
  }

  void _share() =>
      shareLibrary(context, store: widget.store, picker: widget.picker);

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_selecting,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _endSelecting();
      },
      child: _scaffold(context),
    );
  }

  /// While selecting: the selection's own bar (how many, select all, what to do with them), as a row of the top.
  Widget? _selectionRow(BuildContext context) {
    if (!_selecting) return null;
    final quoteMode = _mode == _Mode.quotes;
    final chosenQuotes = [
      for (final q in _quotes)
        if (_picked.contains(q.id)) q,
    ];
    final chosenWorks = [
      for (final w in _works)
        if (_picked.contains(w.id)) w,
    ];
    final bar = bulkAppBar(
      context,
      count: quoteMode ? chosenQuotes.length : chosenWorks.length,
      // every quote that matches, not only the ones read so far
      total: quoteMode ? _total : _works.length,
      onClose: _endSelecting,
      onAll: _selectAll,
      actions: quoteMode
          ? QuoteBulkActions(
              store: widget.store,
              anthologies: widget.anthologies,
              quotes: chosenQuotes,
              picker: widget.picker,
              done: _bulkDone,
            ).bar(context)
          : WorkBulkActions(
              store: widget.store,
              editions: ListenScope.of(context)?.editions,
              works: chosenWorks,
              all: _works,
              done: _bulkDone,
            ).bar(context),
    );
    return ShellBarRow(
      leading: bar.leading,
      title: bar.title,
      actions: bar.actions,
    );
  }

  /// What this screen adds to the search of the Boards tab's header (or of its own top).
  BoardTopPart _boardPart(BuildContext context) => BoardTopPart(
    hint: _mode == _Mode.quotes
        ? context.tr('app.library.search_words_people_works_and_tags')
        : context.tr('app.metadata_tools.search_titles_and_creators'),
    sources: _searchSources,
    onSubmitted: (_) => _load(),
    // on a board the share has no bar to sit in: it sits at the end of the box
    trailing: widget.embedded ? _shareButton(context) : null,
    add: _addInTop && !_selecting ? _topAddButton(context) : null,
    under: [
      if (widget.embedded) ?_selectionRow(context),
      ..._pinned(context, _counts),
    ],
  );

  /// Selects everything the list holds: the quotes not read yet are read first, so "all" is all, not a page.
  Future<void> _selectAll() async {
    if (_mode == _Mode.works) {
      setState(() => _picked.addAll(_works.map((w) => w.id)));
      return;
    }
    final more = _more;
    if (more != null && _quotes.length < _total) {
      final gen = _listGen;
      final rest = await more(_quotes.length, null);
      if (!mounted || gen != _listGen) return;
      final have = {for (final q in _quotes) q.id};
      setState(() {
        _quotes = [
          ..._quotes,
          for (final q in rest)
            if (have.add(q.id)) q,
        ];
        _total = _quotes.length;
      });
    }
    if (mounted) setState(() => _picked.addAll(_quotes.map((q) => q.id)));
  }

  /// The next page of the list, as the reader nears the end of what is read.
  Future<void> _readMore() async {
    final more = _more;
    if (more == null || _readingMore || _quotes.length >= _total) return;
    _readingMore = true;
    final gen = _listGen;
    try {
      final page = await more(_quotes.length, _pageSize);
      if (!mounted || gen != _listGen) return;
      final have = {for (final q in _quotes) q.id};
      setState(() {
        _quotes = [
          ..._quotes,
          for (final q in page)
            if (have.add(q.id)) q,
        ];
        // the library shrank under the list: what is read is all there is
        if (page.isEmpty) _total = _quotes.length;
      });
    } finally {
      _readingMore = false;
    }
  }

  /// The bar of the screen shown on its own: its name and its actions, the top row of its top.
  Widget _normalRow(BuildContext context) {
    return ShellBarRow(
      title: Text(switch (widget.section) {
        LibrarySection.catalogue => context.tr('nav.tab.movies.label'),
        LibrarySection.quotes => context.tr('nav.tab.quotes.label'),
        _ => context.tr('nav.tab.library.label'),
      }),
      actions: [
        if (widget.section == LibrarySection.all ||
            widget.section == LibrarySection.quotes)
          IconButton(
            tooltip: context.tr('tour.step.boards.name'),
            icon: const Icon(Ti.layoutBoard),
            onPressed: _manageBoards,
          ),
        if (widget.auto != null)
          ListenableBuilder(
            listenable: widget.auto!,
            builder: (context, _) {
              final auto = widget.auto!;
              final n = auto.conflicts.length;
              if (n > 0) {
                return IconButton(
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
                  padding: EdgeInsets.symmetric(horizontal: 12),
                  child: SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                );
              }
              return const SizedBox.shrink();
            },
          ),
        _shareButton(context),
        if (_addInTop) _topAddButton(context),
      ],
    );
  }

  /// A list of quote cards has its add button in the top: each card ends in buttons, and one floating at the foot
  /// lies on them (ADR-0128, ADR-0144). The list with no quote yet keeps it at the foot, where its words point.
  bool get _addInTop =>
      _mode == _Mode.quotes &&
      (!_loaded ||
          _quotes.isNotEmpty ||
          _favourites ||
          _tag != null ||
          _boardFilter != null ||
          _search.text.trim().isNotEmpty);

  /// What the add button says: a quote, or the kind of work this shelf holds.
  String _addLabel(BuildContext context) => _mode == _Mode.quotes
      ? context.tr(
          widget.section == LibrarySection.quotes
              ? 'app.add.standalone_quote'
              : 'app.work.add_a_quote',
        )
      : switch (widget.section) {
          LibrarySection.books => context.tr('app.library.add_a_book'),
          LibrarySection.catalogue => context.tr(
            'app.library.add_a_film_show_or_game',
          ),
          _ => context.tr('identity.works.add.label'),
        };

  Widget _topAddButton(BuildContext context) => IconButton(
    tooltip: _addLabel(context),
    icon: const Icon(Ti.plus),
    onPressed: _addQuote,
  );

  /// Share the library: the one share screen, with every quote.
  Widget _shareButton(BuildContext context) => IconButton(
    tooltip: context.tr('common.action.share.label'),
    icon: const Icon(Ti.share2),
    onPressed: _share,
  );

  Widget _scaffold(BuildContext context) {
    final scaffold = Scaffold(
      // the page runs under its top (ADR-0119), which is one floating surface (ADR-0121): on a board the boards'
      // header, which holds this screen's search; on its own, its bar with the search and the choices under it
      extendBodyBehindAppBar: true,
      floatingActionButtonLocation: FloatingButton.location,
      floatingActionButton: _selecting || _addInTop
          ? null
          : FloatingButton(
              heroTag: 'add-${widget.section.name}',
              onPressed: _mode == _Mode.quotes ? _addQuote : _addWork,
              icon: const Icon(Ti.plus),
              tooltip: _addLabel(context),
            ),
      body: widget.embedded
          ? UnderTheBar(builder: _list)
          : UnderTopBar(
              bar: SearchTop(
                children: [
                  _selectionRow(context) ?? _normalRow(context),
                  TopBarSearch(controller: _search, part: _boardPart(context)),
                  ..._pinned(context, _counts),
                  const OfflineStrip(),
                ],
              ),
              child: Builder(builder: _list),
            ),
    );
    if (!widget.embedded) return scaffold;
    // on a board, the boards' header floats over the page
    return UnderAnotherBar(child: scaffold);
  }

  /// What [name] is to the works that credit it: "Author", "Director", both where it is both. Null for a name no work
  /// credits.
  String? _creditedAs(String name) {
    final on = _shelf.byPerson[name.toLowerCase()];
    return on == null
        ? null
        : {for (final w in on) creatorLabel(w.kind)}.join(', ');
  }

  /// [_filters] as the first row of the list: as wide as the top over it, so the row ends where the search box does
  /// and its fade falls on a chip as it did there.
  Widget _filtersRow(BuildContext context) => Padding(
    padding: EdgeInsets.symmetric(horizontal: TopBarUnit.margin.left),
    child: _filters(context),
  );

  /// The filters over the quotes: favourites, a tag, a board, grouping. The first row of the list of quotes, which
  /// scrolls away with it; a row of the top only where no quote is found, so a filter can still be taken off.
  Widget _filters(BuildContext context) => EdgeFadeRow(
    // a chip keeps a thumb's height round itself, which is room enough for its shadow
    padding: const EdgeInsets.symmetric(horizontal: 12),
    // wide enough to reach into the chip before the edge: where the next one starts just past it, the usual
    // fade lay on the gap and a chip's round end, and nothing said there was more
    fade: 2 * edgeFadeX,
    children: [
      AppChip.filter(
        label: Text(context.tr('stats.overview.favourites.label')),
        selected: _favourites,
        onSelected: (v) {
          setState(() => _favourites = v);
          _load();
        },
      ),
      AppChip.input(
        label: Text(
          _tag == null ? context.tr('common.field.tag.label') : '#$_tag',
        ),
        selected: _tag != null,
        onPressed: _pickTag,
        onDeleted: _tag == null
            ? null
            : () {
                setState(() => _tag = null);
                _load();
              },
      ),
      AppChip.input(
        label: Text(
          _boardFilter == null
              ? context.tr('common.field.board.label')
              : _boardFilter == _noBoard
              ? context.tr('app.bulk_bar.no_board')
              : _boards
                        .where((b) => b.id == _boardFilter)
                        .map((b) => b.name)
                        .firstOrNull ??
                    context.tr('common.field.board.label'),
        ),
        selected: _boardFilter != null,
        onPressed: _pickBoard,
        onDeleted: _boardFilter == null
            ? null
            : () {
                setState(() => _boardFilter = null);
                _load();
              },
      ),
      AppChip.filter(
        label: Text(context.tr('app.library.group_by_board')),
        selected: _groupByBoard,
        onSelected: (v) {
          // grouped, every quote is read: each board's heading counts its own
          setState(() => _groupByBoard = v);
          _load();
        },
      ),
      if (widget.embedded)
        AppChip.action(
          avatar: const Icon(Ti.layoutBoard, size: IconSizes.inline),
          label: Text(context.tr('app.library.manage_boards')),
          onPressed: _manageBoards,
        ),
    ],
  );

  /// What stays put over the shelf while it scrolls, under the search: the people and tags the words found, and the
  /// choices. Rows of the top's one surface, which draw no surface of their own.
  List<Widget> _pinned(BuildContext context, LibraryCounts? counts) {
    return [
      if (_people.isNotEmpty || _tagHits.isNotEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 0, 8, 2),
          child: EdgeFadeRow(
            padding: Elevation.room,
            children: [
              for (final c in _people)
                PersonChip(
                  chip: c,
                  // every name a search finds is a credit on some work: a screen reader says which, by its kind
                  what: _creditedAs(c.name),
                  dense: true,
                  onTap: () => pressChip(context, c, (f) async {
                    await _applyChip(f);
                    await _load();
                  }),
                ),
              for (final t in _tagHits)
                AppChip.action(
                  label: BreakableText('#$t'),
                  compact: true,
                  onPressed: () {
                    setState(() {
                      _mode = _Mode.quotes;
                      _search.clear();
                      _tag = t;
                    });
                    _load();
                  },
                ),
            ],
          ),
        ),
      if (widget.section == LibrarySection.all)
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
          child: Row(
            children: [
              Flexible(
                child: FittingSegments<_Mode>(
                  values: _Mode.values,
                  label: (m) => switch (m) {
                    _Mode.quotes =>
                      counts == null
                          ? context.tr('account.widget.field.quotes')
                          : context.tr('app.library.quotes_n', {
                              'n': counts.quotes,
                            }),
                    _Mode.works =>
                      counts == null
                          ? context.tr('app.library.works')
                          : context.tr('app.library.works_n', {
                              'n': counts.works,
                            }),
                  },
                  selected: _mode,
                  onChanged: (m) {
                    setState(() => _mode = m);
                    _load();
                  },
                ),
              ),
            ],
          ),
        ),
      // the filters stay put only while there is nothing under them to scroll: over quotes they are the list's first
      // row and leave with it, so a small phone shows quotes and not a screen of controls
      if (_mode == _Mode.quotes && _quotes.isEmpty) _filters(context),
      // a mended search says so over the list, and stays put with the search
      if (_corrected.isNotEmpty &&
          _loaded &&
          (_mode == _Mode.quotes ? _quotes : _works).isNotEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 0, 8, 4),
          child: DidYouMean(
            corrected: _corrected,
            typed: _typed,
            onUseCorrected: () {
              _search.text = _corrected;
              _load();
            },
            onKeepTyped: () {
              _exactFor = _search.text;
              _load();
            },
          ),
        ),
    ];
  }

  Widget _quoteTile(Quote q) => QuoteTile(
    quote: q,
    highlight: _highlight,
    // the tag being filtered by, from its chip or typed as tag:, comes first as on the tag's own page
    leadTag: parseSearch(_search.text).tag ?? _tag,
    work: _byId[q.workId],
    onChip: (f) {
      _applyChip(f);
      _load();
    },
    selected: _picked.contains(q.id),
    onLongPress: () => _toggle(q.id),
    onTap: () => _selecting ? _toggle(q.id) : _openQuote(q),
    onFavourite: () async {
      await widget.store.setFavorite(q.id, !q.favorite);
      await _load();
    },
    menu: QuoteMenu(
      store: widget.store,
      quote: q,
      work: _byId[q.workId],
      picker: widget.picker,
      anthologies: widget.anthologies,
      onChanged: _load,
      onFilter: (f) {
        _applyChip(f);
        _load();
      },
    ),
  );

  /// The quotes under a heading per board (in name order), then the rest under "Not on a board". Every quote is read
  /// while grouped, so each heading's count is the board's whole count. Built lazily, as the list scrolls.
  Widget _groupedQuotes(BuildContext context) {
    final rows = <Object>[];
    for (final b in _boards) {
      final here = [
        for (final q in _quotes)
          if (q.boardId == b.id) q,
      ];
      if (here.isEmpty) continue;
      rows
        ..add((
          text: b.name,
          n: here.length,
          dot: b.color.isEmpty ? null : quoteColour(b.color),
        ))
        ..addAll(here);
    }
    final rest = [
      for (final q in _quotes)
        if (q.boardId == null) q,
    ];
    if (rest.isNotEmpty) {
      rows
        ..add((
          text: context.tr('app.library.not_on_a_board'),
          n: rest.length,
          dot: null,
        ))
        ..addAll(rest);
    }
    return ListView.builder(
      padding: EdgeInsets.only(
        top: PageHead.of(context),
        bottom: PageFoot.of(context, withButton: !_selecting && !_addInTop),
      ),
      itemCount: 1 + rows.length,
      itemBuilder: (context, at) => at == 0
          ? _filtersRow(context)
          : switch (rows[at - 1]) {
              final Quote q => _quoteTile(q),
              (
                text: final String text,
                n: final int n,
                dot: final Color? dot,
              ) =>
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                  child: Row(
                    children: [
                      if (dot != null) ...[
                        CircleAvatar(radius: 6, backgroundColor: dot),
                        const SizedBox(width: 8),
                      ],
                      Expanded(
                        child: Text(
                          text,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                      Text(countText(n)),
                    ],
                  ),
                ),
              _ => const SizedBox.shrink(),
            },
    );
  }

  Widget _list(BuildContext context) {
    if (!_loaded) return const Center(child: CircularProgressIndicator());
    final filtered = _favourites || _tag != null || _boardFilter != null;
    final words = _search.text.trim();
    final searching = words.isNotEmpty || filtered;
    final empty = _mode == _Mode.quotes ? _quotes.isEmpty : _works.isEmpty;
    if (empty) {
      return EmptyState(
        foot: PageFoot.of(context, withButton: !_selecting && !_addInTop),
        icon: searching
            ? Ti.searchOff
            : _mode == _Mode.quotes
            ? Ti.quote
            : widget.section == LibrarySection.catalogue
            ? Ti.movie
            : Ti.book2,
        title: words.isNotEmpty
            ? context.tr('app.library.nothing_matches_q', {'q': words})
            : filtered
            ? context.tr('app.search.nothing_matches')
            : _mode == _Mode.quotes
            ? context.tr('app.library.no_quotes_yet')
            : switch (widget.section) {
                LibrarySection.books => context.tr('app.library.no_books_yet'),
                LibrarySection.catalogue => context.tr(
                  'app.library.no_films_shows_or_games_yet',
                ),
                _ => context.tr('app.library.no_works_yet'),
              },
        // where the words were looked for; advice to use fewer only where there is more than one; a filter is offered
        // as a way out only when one is on
        hint: searching
            ? [
                if (words.isNotEmpty) _searched(context),
                if (words.contains(RegExp(r'\s')))
                  context.tr('app.library.try_fewer_words'),
                if (filtered) context.tr('app.library.clear_a_filter'),
              ].join(' ')
            : context.tr('app.library.add_one_with_the_button_below'),
        actions: words.isEmpty ? const [] : _waysOn(context),
      );
    }
    return _resultList(context);
  }

  /// Which shelf the box searches, in words.
  String _searched(BuildContext context) => _mode == _Mode.quotes
      ? widget.section == LibrarySection.quotes
            ? context.tr('app.library.searched_quotes')
            : context.tr('app.library.searched_all_quotes')
      : switch (widget.section) {
          LibrarySection.books => context.tr('app.library.searched_books'),
          LibrarySection.catalogue => context.tr(
            'app.library.searched_catalogue',
          ),
          _ => context.tr('app.library.searched_works'),
        };

  /// Where else the words are found: the quotes that match, the other shelves; where there is nothing, a way back to
  /// everything.
  List<Widget> _waysOn(BuildContext context) {
    final found = [
      if (_quotesElsewhere > 0)
        FilledButton.tonal(
          key: const ValueKey('search-see-quotes'),
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (context) => FilteredQuotesScreen(
                store: widget.store,
                picker: widget.picker,
                anthologies: widget.anthologies,
                title: '“$_asked”',
                query: _asked,
              ),
            ),
          ),
          child: Text(
            trn('app.library.see_quotes', _quotesElsewhere),
            textAlign: TextAlign.center,
          ),
        ),
      for (final MapEntry(key: at, value: n) in _worksElsewhere.entries)
        FilledButton.tonal(
          key: ValueKey('search-see-${at.name}'),
          onPressed: widget.elsewhere[at],
          child: Text(
            at == LibrarySection.catalogue
                ? trn('app.library.see_titles', n)
                : trn('app.library.see_books', n),
            textAlign: TextAlign.center,
          ),
        ),
    ];
    return [
      ...found,
      if (found.isEmpty)
        OutlinedButton(
          key: const ValueKey('search-clear'),
          onPressed: _search.clear,
          child: Text(context.tr('app.library.clear_the_search')),
        ),
    ];
  }

  Widget _resultList(BuildContext context) {
    if (_mode == _Mode.works) {
      return WorksView(
        works: _works,
        quoteCounts: _quoteCounts,
        selected: _picked,
        highlight: _highlight,
        onAddToSeries: widget.section == LibrarySection.books
            ? _addToSeries
            : null,
        onMergeSeries: widget.section == LibrarySection.books
            ? _mergeSeries
            : null,
        onLongPress: (w) => _toggle(w.id),
        onOpen: (w) => _selecting ? _toggle(w.id) : _openWork(w),
        sectionKey: widget.section == LibrarySection.catalogue
            ? 'catalogue'
            : 'books',
        noun: switch (widget.section) {
          LibrarySection.books => ShelfNoun.books,
          LibrarySection.catalogue => ShelfNoun.titles,
          _ => ShelfNoun.works,
        },
        underButton: !_selecting,
      );
    }
    if (_groupByBoard) return _groupedQuotes(context);
    // Built as it scrolls, and read a page at a time: nearing the end of what is read asks for the next page, and a
    // last row says more is coming while it is read.
    final more = _quotes.length < _total;
    return ListView.builder(
      padding: EdgeInsets.only(
        top: PageHead.of(context),
        bottom: PageFoot.of(context, withButton: !_selecting && !_addInTop),
      ),
      itemCount: 1 + _quotes.length + (more ? 1 : 0),
      itemBuilder: (context, at) {
        if (at == 0) return _filtersRow(context);
        final i = at - 1;
        if (more && i >= _quotes.length - _pageSize ~/ 3) _readMore();
        if (i >= _quotes.length) {
          return const Padding(
            padding: EdgeInsets.all(16),
            child: Center(child: CircularProgressIndicator()),
          );
        }
        return _quoteTile(_quotes[i]);
      },
    );
  }
}
