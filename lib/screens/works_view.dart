import 'match_text.dart';
import '../library/search_match.dart' show hiddenWorkMatch;

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../settings/preference_scope.dart';

import '../l10n/l10n.dart';
import '../text/language_names.dart';
import 'group_header.dart';
import '../library/cover_cache.dart';
import '../library/models.dart';
import '../library/work_order.dart'
    show naturalKey, compareNaturalKeys, naturalCompare, NaturalKey;
import '../library/era_bands.dart';
import '../library/work_filters.dart';
import '../library/work_stacks.dart';
import '../listen/listen_scope.dart';
import '../listen/mirror/edition_store.dart';
import 'library_widgets.dart';
import 'status_bar.dart';
import '../share/share_people.dart' show splitCredits;
import 'work_filter_ui.dart';
import 'work_stack_view.dart';
import 'shelf_card.dart';
import '../widgets/check_item.dart';
import '../theme/tabler.dart';
import '../theme/icon_sizes.dart';
import '../widgets/alphabet_rail.dart';
import '../widgets/page_foot.dart';
import '../widgets/floating_button.dart';
import '../theme/top_bar.dart';
import '../widgets/edge_fade_row.dart';
import '../widgets/large_text.dart';
import '../widgets/message_bar.dart';
import '../theme/elevation.dart';

/// How the works are ordered.
enum WorkSort {
  title('common.field.title.label'),
  creator('app.works_view.author_or_maker'),
  yearNewest('app.works_view.year_newest_first'),
  yearOldest('app.works_view.year_oldest_first'),
  added('app.works_view.recently_added'),
  series('app.works_view.series_order');

  const WorkSort(this.label);
  final String label;
}

/// What the works are gathered under.
enum WorkGroup {
  none('app.works_view.no_grouping'),
  creator('app.works_view.author_or_maker'),
  decade('library.group.decade.label'),
  era('app.filters.facet_era'),
  series('common.field.series.label'),
  status('app.works_view.where_i_am_with_it'),
  genre('library.group.genre.label'),
  language('common.field.language.label');

  const WorkGroup(this.label);
  final String label;
}

/// Which works to keep, by where the reader is with them.
enum WorkShelfFilter {
  all('search.scope.all.label'),
  inProgress('app.works_view.in_progress'),
  notStarted('app.shelf.not_started'),
  paused('common.shelf.paused.book.label'),
  finished('common.field.finished.label'),
  abandoned('common.shelf.abandoned.book.label');

  const WorkShelfFilter(this.label);
  final String label;

  /// What the reader chose here before the filters of ADR-0074, as a choice of states (kept so an old choice carries over).
  WorkFilters get asFilters => switch (this) {
    WorkShelfFilter.all => WorkFilters.none,
    WorkShelfFilter.inProgress => const WorkFilters(states: {WorkState.active}),
    WorkShelfFilter.notStarted => const WorkFilters(
      states: {WorkState.notStarted},
    ),
    WorkShelfFilter.paused => const WorkFilters(states: {WorkState.paused}),
    WorkShelfFilter.finished => const WorkFilters(states: {WorkState.finished}),
    WorkShelfFilter.abandoned => const WorkFilters(
      states: {WorkState.abandoned},
    ),
  };

  bool keeps(Work w) {
    final s = w.details.status;
    return switch (this) {
      WorkShelfFilter.all => true,
      WorkShelfFilter.inProgress => s == activeStatusOf(w.kind),
      WorkShelfFilter.notStarted => s.isEmpty,
      WorkShelfFilter.paused => s == 'paused',
      WorkShelfFilter.finished => s == 'completed',
      WorkShelfFilter.abandoned => s == 'abandoned',
    };
  }
}

/// One heading and the works under it.
class WorkGroupRows {
  const WorkGroupRows(this.title, this.works);
  final String title;
  final List<Work> works;
}

/// Headings and titles are in the order a reader counts: "Part 2" before "Part 10", case ignored.
int _compareText(String a, String b) => naturalCompare(a, b);

/// [works] in the order asked for. Never changes the list it is given.
///
/// Each work's title (and maker, where that is the order) is cut into its words and numbers once before the sort, not
/// twice in every comparison: ten thousand works are some 130,000 comparisons, and the cutting in each was most of the
/// cost. A number in a title counts as a number, so "Episode 9" comes before "Episode 10".
List<Work> sortWorks(List<Work> works, WorkSort sort) {
  final keyed = [
    for (final w in works)
      (
        work: w,
        title: naturalKey(shelfFiling(w.title)),
        creator: sort == WorkSort.creator
            ? naturalKey(shelfFiling(w.creator))
            : const <(String, int?)>[],
      ),
  ];
  int title(_Keyed a, _Keyed b) => compareNaturalKeys(a.title, b.title);
  switch (sort) {
    case WorkSort.title:
      keyed.sort(title);
    case WorkSort.creator:
      keyed.sort((a, b) {
        final c = compareNaturalKeys(a.creator, b.creator);
        return c != 0 ? c : title(a, b);
      });
    case WorkSort.yearNewest:
      keyed.sort((a, b) {
        final c = (b.work.year ?? -1 << 30).compareTo(a.work.year ?? -1 << 30);
        return c != 0 ? c : title(a, b);
      });
    case WorkSort.yearOldest:
      keyed.sort((a, b) {
        final c = (a.work.year ?? 1 << 30).compareTo(b.work.year ?? 1 << 30);
        return c != 0 ? c : title(a, b);
      });
    case WorkSort.added:
      keyed.sort((a, b) {
        final c = b.work.createdAt.compareTo(a.work.createdAt);
        return c != 0 ? c : title(a, b);
      });
    case WorkSort.series:
      // by series, then its number (a book with no number after the numbered ones), then title: a series reads in order
      keyed.sort((a, b) {
        final an = seriesNameOf(a.work).toLowerCase();
        final bn = seriesNameOf(b.work).toLowerCase();
        // books in no series come after every series
        if (an.isEmpty != bn.isEmpty) return an.isEmpty ? 1 : -1;
        var c = naturalCompare(an, bn);
        if (c != 0) return c;
        c = (seriesNumberOf(a.work) ?? double.infinity).compareTo(
          seriesNumberOf(b.work) ?? double.infinity,
        );
        return c != 0 ? c : title(a, b);
      });
  }
  return [for (final k in keyed) k.work];
}

/// The people a credit line names, one each, split with the separators the reader chose in Settings (the server's own
/// `creditSeparators`, ADR-0091): "Terry Pratchett & Neil Gaiman" is two. A blank line is one empty name (a work with no
/// maker).
List<String> authorsOf(String credit) {
  final n = splitCredits(credit);
  return n.isEmpty ? [''] : n;
}

typedef _Keyed = ({Work work, NaturalKey title, NaturalKey creator});

/// The decade of [year], counted by the figure as it is read, before the common era as after it: 375 BCE is in the 370s
/// BCE. Before the common era the key is -(decade) - 1, which keeps the headings in order and the first decade BCE apart
/// from the first CE. Empty for a year not known.
String _decadeKey(int? year) {
  if (year == null) return '';
  final decade = year.abs() - year.abs() % 10;
  return '${year < 0 ? -decade - 1 : decade}';
}

/// [works] gathered under headings, each group keeping the order [works] came in. Keys are tokens-free words the
/// screen translates: [labelOf] turns an internal key into the heading's words.
List<WorkGroupRows> groupWorks(
  List<Work> works,
  WorkGroup group, {
  required String Function(String key) labelOf,
}) {
  if (group == WorkGroup.none) return [WorkGroupRows('', works)];
  // a work with several authors is in a group for each of them, so each author is there on their own
  final bands = group == WorkGroup.era
      ? eraBands([for (final w in works) w.year])
      : const <EraBand>[];
  final keysOf = switch (group) {
    WorkGroup.creator => (Work w) => authorsOf(w.creator),
    WorkGroup.decade => (Work w) => [_decadeKey(w.year)],
    WorkGroup.era => (Work w) => [bandOf(bands, w.year)!.key],
    WorkGroup.series => (Work w) => [seriesNameOf(w)],
    WorkGroup.status => (Work w) => [w.details.status],
    WorkGroup.genre => (Work w) => [
      w.details.genres.isEmpty ? '' : w.details.genres.first,
    ],
    WorkGroup.language => (Work w) => [w.language.trim()],
    WorkGroup.none => (Work w) => [''],
  };
  final by = <String, List<Work>>{};
  for (final w in works) {
    for (final k in keysOf(w)) {
      by.putIfAbsent(k, () => []).add(w);
    }
  }
  final keys = by.keys.toList();
  int rank(String k) {
    // where a work is: in progress first, then paused, not started, finished, abandoned
    const order = [
      'reading',
      'watching',
      'playing',
      'paused',
      '',
      'completed',
      'abandoned',
    ];
    final i = order.indexOf(k);
    return i < 0 ? order.length : i;
  }

  switch (group) {
    case WorkGroup.status:
      keys.sort((a, b) => rank(a).compareTo(rank(b)));
    case WorkGroup.decade:
      keys.sort((a, b) {
        if (a.isEmpty) return 1;
        if (b.isEmpty) return -1;
        return int.parse(b).compareTo(int.parse(a));
      });
    case WorkGroup.era:
      keys.sort((a, b) => EraBand.fromKey(a)!.compareTo(EraBand.fromKey(b)!));
    default:
      keys.sort((a, b) {
        if (a.isEmpty) return 1; // "unknown" last
        if (b.isEmpty) return -1;
        return _compareText(a, b);
      });
  }
  // the in-progress words are one heading
  final merged = <String, List<Work>>{};
  for (final k in keys) {
    final heading =
        group == WorkGroup.status &&
            (k == 'reading' || k == 'watching' || k == 'playing')
        ? 'inprogress'
        : k;
    merged.putIfAbsent(heading, () => []).addAll(by[k]!);
  }
  return [
    for (final e in merged.entries) WorkGroupRows(labelOf(e.key), e.value),
  ];
}

/// The works of a section as the reader wants them: ordered, gathered under headings, filtered by where they are
/// with them, and shown as a list or as a wall of covers. The choices are kept per section.
class WorksView extends StatefulWidget {
  const WorksView({
    super.key,
    required this.works,
    required this.onOpen,
    required this.sectionKey,
    this.quoteCounts = const {},
    this.prefs,
    this.selected = const {},
    this.onLongPress,
    this.highlight = '',
    this.onAddToSeries,
    this.onMergeSeries,
    this.underButton = false,
    this.noun = ShelfNoun.works,
  });

  final List<Work> works;

  /// What the shelf calls its works where it counts them.
  final ShelfNoun noun;

  /// Whether the page shows a floating add button over the foot of the list: the last row and the letter rail then
  /// stop above it ([PageFoot]).
  final bool underButton;

  /// What the reader searched for: marked in each title and maker, with a line under a work whose match is
  /// somewhere the tile does not show. Works are not stacked while it is set, so every match is seen on its own.
  final String highlight;
  final ValueChanged<Work> onOpen;

  /// Asked when the reader presses + on a series' heading: the library finds books to put in it. Null shows no +.
  final ValueChanged<String>? onAddToSeries;

  /// Asked when the reader presses merge on a series' heading: the library merges that series into another.
  final ValueChanged<String>? onMergeSeries;

  /// How many quotes each work has, by id: shown on its row.
  final Map<int, int> quoteCounts;

  /// The ids picked while selecting many, shown marked; [onLongPress] starts or extends that.
  final Set<int> selected;
  final ValueChanged<Work>? onLongPress;

  /// Names this section's saved choices ('books', 'catalogue').
  final String sectionKey;

  /// Where the choices are kept; null opens the phone's own.
  final SharedPreferences? prefs;

  @override
  State<WorksView> createState() => _WorksViewState();
}

class _WorksViewState extends State<WorksView> {
  WorkSort _sort = WorkSort.title;
  WorkGroup _group = WorkGroup.none;
  WorkFilters _filters = WorkFilters.none;
  bool _grid = false;

  /// Whether books of one series are gathered into a pile. Episodes always are, a show's and a book's (ADR-0120).
  bool _stackSeries = false;

  /// The groups folded shut, by heading; cleared when the grouping changes.
  final _folded = <String>{};
  int _columns = 3;
  SharedPreferences? _p;

  /// The works that have an audiobook, a book file or a video on a source, read from the edition store.
  Set<int> _audio = const {};
  Set<int> _file = const {};
  Set<int> _video = const {};

  /// The same three sets as the filters read them; a new one each time they are read again.
  WorkFormSets _sets = WorkFormSets.none;
  bool get _catalogue => widget.sectionKey == 'catalogue';
  EditionStore? _editions;

  /// The shelf worked out from [WorksView.works]: filtered, sorted, grouped and piled. Worked out again only when
  /// something it is made of changes ([_arranged]), never on a press that only marks a row (a pick, a fold): at ten
  /// thousand works the sort alone is tens of milliseconds, and a pick is a frame.
  _Arrangement? _shelf;

  /// The list's scroll, which the alphabet rail drives, and the toolbar's box, whose height the jump has to clear.
  final _scroll = ScrollController();
  final _toolbarBox = GlobalKey();

  /// The rail's stops that have works, and where each starts among the rows; made with the rows.
  Map<String, int> _stops = const {};
  bool _railed = false;

  /// The rail starts under the toolbar, so it never sits over the toolbar's buttons and filters, and follows it up as
  /// it scrolls away, so that a short phone has the height for its letters. [_railHeld] keeps the rail still while a
  /// finger is on it: the letters must not move under the finger that is choosing one.
  double _railTop = 8;
  double? _railHeld;
  static const double _railWidth = 24;

  /// The least room between the page's top and its foot in which the controls keep their own rows: under it they would
  /// take the whole of it and no book would show, so they stand in one row (ADR-0143).
  static const double _roomForRows = 280;

  /// Whether the controls stand in one row. Kept while a message or the keyboard takes room for a while, so the rows
  /// do not move under a reader for either.
  bool? _short;

  /// Between the rail and the screen's edge, so its letters are not jammed against it.
  static const double _railMargin = 4;

  // the last of the list's positions: while the boards' pages move, the list can be drawn twice for a frame
  double get _railDown => math.max(
    8,
    _railTop - (_scroll.hasClients ? _scroll.positions.last.pixels : 0),
  );

  void _measureToolbar() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final box = _toolbarBox.currentContext?.findRenderObject() as RenderBox?;
      if (!mounted || box == null || !box.hasSize) return;
      final top = box.size.height + 8;
      if ((top - _railTop).abs() > 0.5) setState(() => _railTop = top);
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Scrolls to the first row of [stop]. The rows are of unequal height (a heading, a line of covers), so the place is
  /// worked out from the row's share of the list, which is exact for a list of equal rows and a few rows off for the
  /// rest; [animate] eases it for a tap, and a drag jumps so the list keeps up with the thumb.
  void _jumpTo(String stop, {required bool animate}) {
    final at = _stops[stop];
    final rows = _rows;
    if (at == null || rows == null || !_scroll.hasClients) return;
    final pos = _scroll.position;
    final head =
        (_toolbarBox.currentContext?.findRenderObject() as RenderBox?)
            ?.size
            .height ??
        0;
    const tail = 88.0;
    final list =
        (pos.maxScrollExtent +
                pos.viewportDimension -
                PageHead.of(context) -
                head -
                tail)
            .clamp(0.0, double.infinity);
    final to = (head + at / rows.length * list).clamp(0.0, pos.maxScrollExtent);
    if (animate) {
      _scroll.animateTo(
        to,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
      );
    } else {
      _scroll.jumpTo(to);
    }
  }

  /// The rows the list draws, headings and works (or lines of covers) in one run, so the list builds only the ones
  /// on screen. Made from [_shelf] with the folds and the view; null when one of those changed.
  List<_Row>? _rows;
  Map<Key, int> _rowOf = const {};

  _Arrangement _arranged() {
    final loose =
        widget.selected.isNotEmpty || widget.highlight.trim().isNotEmpty;
    final was = _shelf;
    if (was != null &&
        identical(was.works, widget.works) &&
        was.sort == _sort &&
        was.group == _group &&
        was.filters == _filters &&
        identical(was.sets, _sets) &&
        was.stack == _stackSeries &&
        was.loose == loose) {
      return was;
    }
    if (was == null || !identical(was.works, widget.works)) _tiles.clear();
    final kept = _filters.apply(widget.works, _sets);
    final groups = groupWorks(
      sortWorks(kept, _sort),
      _group,
      labelOf: (k) => k,
    );
    _rows = null;
    return _shelf = _Arrangement(
      works: widget.works,
      sort: _sort,
      group: _group,
      filters: _filters,
      sets: _sets,
      stack: _stackSeries,
      loose: loose,
      kept: kept.length,
      groups: [
        for (final g in groups)
          (
            key: g.title,
            count: g.works.length,
            // While works are being picked for a bulk change, or a search is marking them, every work stands on
            // its own, so the choice is exact and every match is seen.
            items: loose
                ? [for (final w in g.works) SingleWork(w)]
                : _sort == WorkSort.title
                // a pile prints its show's name, so in title order it stands under that name (ADR-0120)
                ? byShelfTitle(stackWorks(g.works, series: _stackSeries))
                : stackWorks(g.works, series: _stackSeries),
          ),
      ],
    );
  }

  /// Marks the rows to be made again: a fold, the view or the column count changed, and nothing else.
  void _reflow(VoidCallback change) => setState(() {
    change();
    _rows = null;
  });

  /// What a row is filed under on the rail: the name its card prints (a pile's show, not its first episode), or the
  /// maker where that is the order.
  String _railKey(ShelfItem item) {
    final w = switch (item) {
      SingleWork(:final work) => work,
      final WorkStack stack => stack.first,
    };
    if (_sort == WorkSort.creator && w.creator.trim().isNotEmpty) {
      return w.creator;
    }
    return shelfTitleOf(item);
  }

  /// How many covers a line of the wall holds: the reader's choice, or [_mostColumns] where that is fewer.
  int _wall = 3;

  /// The narrowest cover a line of the wall is cut into at normal text; it grows with the text, so a title under a
  /// cover keeps room for a word.
  static const double _narrowestCover = 70;

  /// The most covers a line holds at the reader's text: four at normal text, fewer where large text would break the
  /// titles under them inside their words. Never fewer than two.
  int _mostColumns(BuildContext context) {
    if (!isLargeText(context)) return 4;
    final cover = MediaQuery.textScalerOf(context).scale(_narrowestCover);
    // the line's margins and the rail's strip; 12 is the room between covers
    final room = MediaQuery.sizeOf(context).width - 32 - _railWidth;
    return ((room + 12) ~/ (cover + 12)).clamp(2, 4);
  }

  List<_Row> _rowsOf(_Arrangement shelf) {
    final have = _rows;
    if (have != null) return have;
    final rows = <_Row>[];
    final at = <Key, int>{};
    for (final g in shelf.groups) {
      if (_group != WorkGroup.none) {
        rows.add(_HeadingRow(g.key, g.count));
        if (_folded.contains(g.key)) continue;
      }
      if (_grid) {
        for (var i = 0; i < g.items.length; i += _wall) {
          rows.add(
            _CoverRow(
              g.items.sublist(i, math.min(i + _wall, g.items.length)),
              first: i == 0,
              last: i + _wall >= g.items.length,
            ),
          );
        }
      } else {
        for (final item in g.items) {
          final row = _ItemRow(item);
          at[row.key] = rows.length;
          rows.add(row);
        }
      }
    }
    _rowOf = at;
    _railed = false;
    _stops = const {};
    // The rail is for a list the sort puts in alphabetical order, and long enough to need one. A name with a mark
    // (Éclair) sorts after Z by code point; it files under its base letter, and a stop leads to the first row of it.
    if (_group == WorkGroup.none &&
        (_sort == WorkSort.title || _sort == WorkSort.creator) &&
        rows.length >= 24) {
      final keys = [
        for (final r in rows)
          switch (r) {
            _ItemRow(:final item) => _railKey(item),
            _CoverRow(:final items) => _railKey(items.first),
            _ => '',
          },
      ];
      _railed = true;
      _stops = firstOfEach(keys);
    }
    return _rows = rows;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final store = ListenScope.of(context)?.editions;
    if (store != _editions) {
      _editions = store;
      _readEditions();
    }
  }

  @override
  void didUpdateWidget(WorksView old) {
    super.didUpdateWidget(old);
    // a run of the mirror changes the library, which brings new works to this widget
    if (old.works.length != widget.works.length) _readEditions();
  }

  Future<void> _readEditions() async {
    final store = _editions;
    if (store == null) return;
    final audio = await store.workIdsWith(EditionType.audio);
    final file = await store.workIdsWith(EditionType.file);
    final video = await store.workIdsWith(EditionType.video);
    if (!mounted) return;
    setState(() {
      _audio = audio;
      _file = file;
      _video = video;
      _sets = WorkFormSets(audio: audio, file: file, video: video);
    });
  }

  String _k(String name) =>
      PreferenceScope.instance.key(PrefKeys.library(widget.sectionKey, name));

  @override
  void initState() {
    super.initState();
    _restore();
  }

  Future<void> _restore() async {
    try {
      final p = widget.prefs ?? await SharedPreferences.getInstance();
      _p = p;
      T pick<T extends Enum>(List<T> all, String name, T fallback) {
        final v = p.getString(_k(name));
        return all.where((e) => e.name == v).firstOrNull ?? fallback;
      }

      if (!mounted) return;
      setState(() {
        _sort = pick(WorkSort.values, 'sort', WorkSort.title);
        _group = pick(WorkGroup.values, 'group', WorkGroup.none);
        // the filters of ADR-0074; a choice made on the old row of chips carries over as a choice of state
        final kept = p.getString(_k('filters'));
        _filters = kept != null
            ? WorkFilters.decode(kept)
            : pick(
                WorkShelfFilter.values,
                'filter',
                WorkShelfFilter.all,
              ).asFilters;
        _grid = p.getBool(_k('grid')) ?? false;
        _stackSeries = p.getBool(_k('stack')) ?? false;
        _columns = (p.getInt(_k('columns')) ?? 3).clamp(2, 4);
        _rows = null;
      });
    } on Object {
      // the choices just are not kept
    }
  }

  void _keep(String name, Object value) {
    final p = _p;
    if (p == null) return;
    if (value is String) {
      p.setString(_k(name), value);
    } else if (value is Enum) {
      p.setString(_k(name), value.name);
    } else if (value is bool) {
      p.setBool(_k(name), value);
    } else if (value is int) {
      p.setInt(_k(name), value);
    }
  }

  void _setFilters(WorkFilters f) {
    setState(() => _filters = f);
    _keep('filters', f.encode());
  }

  void _openSheet(BuildContext anchor, WorkFacet? facet) => facet == null
      ? showWorkFilterSheet(
          context,
          works: widget.works,
          sets: _sets,
          filters: _filters,
          catalogue: _catalogue,
          onChanged: _setFilters,
          noun: widget.noun,
        )
      : showWorkFilterDropdown(
          anchor,
          works: widget.works,
          sets: _sets,
          filters: _filters,
          catalogue: _catalogue,
          onChanged: _setFilters,
          facet: facet,
          noun: widget.noun,
        );

  String _heading(String key) {
    switch (_group) {
      case WorkGroup.status:
        return key == 'inprogress'
            ? context.tr('app.works_view.in_progress')
            : key.isEmpty
            ? context.tr('app.shelf.not_started')
            : shelfStatusLabel(context, key);
      case WorkGroup.decade:
        if (key.isEmpty) return context.tr('app.works_view.year_unknown');
        final k = int.parse(key);
        final decade = k < 0 ? -k - 1 : k;
        // there is no "0s": the first decade is said by its years
        if (decade == 0) {
          return k < 0 ? context.tr('app.year.bce', {'n': '1–9'}) : '1–9';
        }
        return context.tr(
          k < 0 ? 'common.year.decade.bce.label' : 'common.group.decade.label',
          {'year': decade},
        );
      case WorkGroup.creator:
        return key.isEmpty ? context.tr('app.works_view.creator_unknown') : key;
      case WorkGroup.era:
        return eraLabel(context, EraBand.fromKey(key)!);
      case WorkGroup.series:
        return key.isEmpty ? context.tr('app.works_view.no_series') : key;
      case WorkGroup.genre:
        return key.isEmpty ? context.tr('common.group.no-genre.label') : key;
      case WorkGroup.language:
        return key.isEmpty
            ? context.tr('app.works_view.language_unknown')
            : languageName(key);
      case WorkGroup.none:
        return '';
    }
  }

  Widget _menu<T extends Enum>({
    required String title,
    required IconData icon,
    required List<T> values,
    required T value,
    required String Function(T) label,
    required ValueChanged<T> onPicked,
    required ButtonStyle style,
    Key? key,
  }) {
    return PopupMenuButton<T>(
      key: key,
      // the choice made is said in full here: the button is an icon
      tooltip: context.tr('app.works_view.title_x', {
        'title': title,
        'x': label(value),
      }),
      style: style,
      icon: Icon(icon),
      onSelected: onPicked,
      itemBuilder: (_) => [
        for (final v in values)
          CheckItem<T>(value: v, checked: v == value, child: Text(label(v))),
      ],
    );
  }

  /// Each work's row as last built, with what it was built from. A row whose work and facts are unchanged is the
  /// same widget again, so a pick rebuilds the one row picked and not every row on the screen.
  final _tiles = <int, ({Work work, Object facts, Widget tile})>{};

  Widget _tile(Work w) {
    final quotes = widget.quoteCounts[w.id] ?? 0;
    final audio = _audio.contains(w.id);
    final file = _file.contains(w.id);
    final video = _video.contains(w.id);
    final selected = widget.selected.contains(w.id);
    final picks = widget.onLongPress != null;
    final facts = (
      quotes,
      audio,
      file,
      video,
      selected,
      picks,
      widget.highlight,
    );
    final have = _tiles[w.id];
    if (have != null && identical(have.work, w) && have.facts == facts) {
      return have.tile;
    }
    final tile = WorkTile(
      work: w,
      forms: WorkForms(quotes: quotes, audio: audio, file: file, video: video),
      highlight: widget.highlight,
      selected: selected,
      // read at the press, so a row kept from an earlier build still does what the screen says now
      onLongPress: picks ? () => widget.onLongPress?.call(w) : null,
      onTap: () => widget.onOpen(w),
    );
    _tiles[w.id] = (work: w, facts: facts, tile: tile);
    return tile;
  }

  /// How many quotes the works of [stack] hold between them: the count on the pile's chip.
  int _quotesIn(WorkStack stack) =>
      stack.works.fold(0, (n, w) => n + (widget.quoteCounts[w.id] ?? 0));

  void _openStack(WorkStack stack) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => WorkStackScreen(stack: stack, tile: _tile),
    ),
  );

  /// Every control over the books in one row that slides sideways, for a page too short for three (ADR-0143): the
  /// button that opens every filter, the arranging buttons, how many works there are, the lenses and each filter's own
  /// button. With a filter on, the count and what is chosen lead, so a short list never looks like a missing library.
  Widget _oneRow(BuildContext context, _Arrangement shelf, Widget arrange) {
    final count = WorkCount(
      filters: _filters,
      shown: shelf.kept,
      total: widget.works.length,
      noun: widget.noun,
    );
    final dock = workDockButtons(
      context,
      catalogue: _catalogue,
      filters: _filters,
      onOpen: _openSheet,
    );
    return EdgeFadeRow(
      // back at its start when filtering begins or ends, or what is now said first would be slid out of sight
      key: ValueKey(_filters.isEmpty),
      padding: Elevation.room,
      children: [
        if (!_filters.isEmpty) ...[
          count,
          ...workFilterChips(context, _catalogue, _filters, _setFilters),
          WorkClearButton(onChanged: _setFilters),
        ],
        dock.first,
        arrange,
        if (_filters.isEmpty) count,
        ...workLensPills(
          context,
          catalogue: _catalogue,
          filters: _filters,
          onChanged: _setFilters,
        ),
        ...dock.skip(1),
      ],
    );
  }

  @override
  Widget build(BuildContext context) =>
      LayoutBuilder(builder: (context, box) => _page(context, box.maxHeight));

  Widget _page(BuildContext context, double height) {
    final theme = Theme.of(context);
    // what is left of the page between the top that floats over it and what floats over its foot
    final room =
        height - PageHead.bar(context) - MediaQuery.paddingOf(context).bottom;
    final passing =
        MessageRoom.standing(context) || View.of(context).viewInsets.bottom > 0;
    final short = _short = passing && _short != null
        ? _short!
        : room < _roomForRows;
    final shelf = _arranged();
    // only the wall reads the text size, so a list's cards are not built again when the phone's setting changes
    final most = _grid ? _mostColumns(context) : 4;
    if (_wall != math.min(_columns, most)) {
      _wall = math.min(_columns, most);
      _rows = null;
    }
    final rows = _rowsOf(shelf);

    // how the shelf is arranged, at the end of the count's line: sorting, grouping, piling and the wall of covers are
    // set now and then, and a row of their own was a row of books
    final outlined = IconButton.styleFrom(
      foregroundColor: theme.colorScheme.onSurface,
      backgroundColor: Colors.transparent,
      side: BorderSide(color: theme.colorScheme.outlineVariant),
    );
    final filled = IconButton.styleFrom(
      foregroundColor: theme.colorScheme.onSurface,
    );
    final arrange = Row(
      mainAxisSize: MainAxisSize.min,
      // large text grows a button to its whole box, and two would touch
      spacing: 4,
      children: [
        _menu<WorkSort>(
          key: const ValueKey('works-sort'),
          title: context.tr('common.filters.sort.aria'),
          icon: Ti.arrowsSort,
          values: WorkSort.values,
          value: _sort,
          label: (v) => context.tr(v.label),
          style: outlined,
          onPicked: (v) {
            setState(() => _sort = v);
            _keep('sort', v);
          },
        ),
        _menu<WorkGroup>(
          key: const ValueKey('works-group'),
          title: context.tr('app.board.group'),
          icon: Ti.layoutRows,
          values: WorkGroup.values,
          value: _group,
          label: (v) => context.tr(v.label),
          // filled while the shelf is grouped, as the stacking button is while it piles
          style: _group == WorkGroup.none
              ? outlined
              : IconButton.styleFrom(
                  foregroundColor: theme.colorScheme.onSurface,
                  backgroundColor: theme.colorScheme.secondaryContainer,
                ),
          onPicked: (v) {
            _reflow(() {
              _group = v;
              _folded.clear();
            });
            _keep('group', v);
          },
        ),
        IconButton.filledTonal(
          key: const ValueKey('works-stack'),
          tooltip: context.tr('app.works_view.stack_series'),
          isSelected: _stackSeries,
          icon: const Icon(Ti.stack2),
          selectedIcon: const Icon(Ti.stack2),
          // the icon wears the same colour as every other glyph on the line, on or off
          style: _stackSeries ? filled : outlined,
          onPressed: () {
            setState(() => _stackSeries = !_stackSeries);
            _keep('stack', _stackSeries);
          },
        ),
        IconButton.filledTonal(
          key: const ValueKey('works-view'),
          tooltip: _grid
              ? context.tr('app.works_view.show_as_a_list')
              : context.tr('app.works_view.show_as_covers'),
          icon: Icon(_grid ? Ti.list : Ti.layoutGrid),
          style: filled,
          onPressed: () {
            _reflow(() => _grid = !_grid);
            _keep('grid', _grid);
          },
        ),
      ],
    );

    // with two the most a line holds, there is no size to choose
    final size = !_grid || most <= 2
        ? null
        : Row(
            children: [
              Icon(
                Ti.photoScan,
                size: IconSizes.inline,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              Expanded(
                child: Slider(
                  key: const ValueKey('works-size'),
                  // fewer columns, bigger covers
                  value: (6 - _wall).toDouble(),
                  min: (6 - most).toDouble(),
                  max: 4,
                  divisions: most - 2,
                  onChanged: (v) => _reflow(() => _columns = 6 - v.round()),
                  onChangeEnd: (v) => _keep('columns', 6 - v.round()),
                ),
              ),
            ],
          );

    // where the floating button would stand on the one row of controls (large text, a mini player, a short phone),
    // the row ends before it
    final side = FloatingButton.sideOf(context);
    final buttonBox = math.max(48.0, side);
    final besideButton =
        short && widget.underButton && room < 16 + buttonBox + side + 8;

    final toolbar = Padding(
      key: _toolbarBox,
      // the same edge as the cards under it and the search box over it
      padding: EdgeInsetsDirectional.fromSTEB(
        16,
        0,
        besideButton ? buttonBox + 4 : 16,
        4,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (short)
            _oneRow(context, shelf, arrange)
          else ...[
            WorkLensRow(
              catalogue: _catalogue,
              filters: _filters,
              onChanged: _setFilters,
            ),
            const SizedBox(height: 2),
            WorkFilterDock(
              catalogue: _catalogue,
              filters: _filters,
              onOpen: _openSheet,
            ),
            WorkFilterStrip(
              catalogue: _catalogue,
              filters: _filters,
              shown: shelf.kept,
              total: widget.works.length,
              onChanged: _setFilters,
              noun: widget.noun,
              trailing: arrange,
            ),
          ],
          ?size,
        ],
      ),
    );

    final empty = shelf.kept == 0;
    final foot = PageFoot.of(context, withButton: widget.underButton);
    // the page runs under the bar and whatever floats with it (ADR-0119): the toolbar starts under them
    final head = PageHead.of(context);
    // the toolbar, then the "nothing matches" line or the rows
    final lead = empty ? 2 : 1;
    final list = ListView.builder(
      controller: _scroll,
      padding: EdgeInsets.only(top: head, bottom: foot),
      itemCount: lead + (empty ? 0 : rows.length),
      // a row keeps its state (a cover already drawn) when rows above it come and go
      findChildIndexCallback: (key) {
        final i = _rowOf[key];
        return i == null ? null : i + lead;
      },
      itemBuilder: (context, i) {
        if (i == 0) return toolbar;
        if (empty) {
          return Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              spacing: 8,
              children: [
                Text(
                  widget.noun.nothingMatches,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium,
                ),
                if (!_filters.isEmpty)
                  FilledButton.tonal(
                    key: const ValueKey('works-empty-clear'),
                    onPressed: () => _setFilters(WorkFilters.none),
                    child: Text(context.tr('app.filters.clear_all')),
                  ),
              ],
            ),
          );
        }
        // the rows keep clear of the rail; the toolbar above them has the whole width, so its buttons are not cut
        final row = switch (rows[i - lead]) {
          _HeadingRow(:final key, :final count) => () {
            final title = _heading(key);
            return GroupHeader(
              key: ValueKey('works-group-$title'),
              title: title,
              count: count,
              collapsed: _folded.contains(key),
              trailing: _group == WorkGroup.series && key.isNotEmpty
                  ? Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (widget.onMergeSeries != null)
                          IconButton(
                            key: ValueKey('series-merge-$key'),
                            tooltip: context.tr('app.series.merge'),
                            icon: const Icon(Ti.arrowsJoin),
                            visualDensity: VisualDensity.compact,
                            onPressed: () => widget.onMergeSeries!(key),
                          ),
                        if (widget.onAddToSeries != null)
                          IconButton(
                            key: ValueKey('series-add-$key'),
                            tooltip: context.tr('app.series.add_books'),
                            icon: const Icon(Ti.plus),
                            visualDensity: VisualDensity.compact,
                            onPressed: () => widget.onAddToSeries!(key),
                          ),
                      ],
                    )
                  : null,
              onToggle: () => _reflow(() {
                if (!_folded.remove(key)) _folded.add(key);
              }),
            );
          }(),
          _CoverRow(:final items, :final first, :final last) => _CoverLine(
            items: items,
            columns: _wall,
            first: first,
            last: last,
            onOpen: widget.onOpen,
            onOpenStack: _openStack,
            selected: widget.selected,
            onLongPress: widget.onLongPress,
            highlight: widget.highlight,
          ),
          final _ItemRow row => KeyedSubtree(
            key: row.key,
            child: switch (row.item) {
              SingleWork(:final work) => _tile(work),
              final WorkStack stack => StackListTile(
                stack: stack,
                quotes: _quotesIn(stack),
                video: stack.works.any((w) => _video.contains(w.id)),
                onOpen: () => _openStack(stack),
              ),
            },
          ),
        };
        return _railed
            ? Padding(
                padding: const EdgeInsets.only(right: _railWidth),
                child: row,
              )
            : row;
      },
    );
    if (!_railed || empty) return list;
    _measureToolbar();
    // the round button is its box (48, more where large text has grown it) at 16 from the foot: the rail stops above
    // it, not where a wide button would have started
    final railFoot = widget.underButton
        ? MediaQuery.paddingOf(context).bottom +
              16 +
              math.max(48, FloatingButton.sideOf(context))
        : foot;
    return Stack(
      children: [
        list,
        Positioned(
          right: _railMargin,
          top: head,
          bottom: railFoot,
          child: AnimatedBuilder(
            animation: _scroll,
            builder: (context, rail) => Padding(
              padding: EdgeInsets.only(top: _railHeld ?? _railDown),
              child: rail,
            ),
            child: AlphabetRail(
              present: _stops.keys.toSet(),
              onJump: _jumpTo,
              onHold: (held) =>
                  setState(() => _railHeld = held ? _railDown : null),
            ),
          ),
        ),
      ],
    );
  }
}

/// The shelf as worked out for one set of choices: what it was made from, and its groups with their works piled.
class _Arrangement {
  const _Arrangement({
    required this.works,
    required this.sort,
    required this.group,
    required this.filters,
    required this.sets,
    required this.stack,
    required this.loose,
    required this.kept,
    required this.groups,
  });

  final List<Work> works;
  final WorkSort sort;
  final WorkGroup group;
  final WorkFilters filters;
  final WorkFormSets sets;
  final bool stack, loose;
  final int kept;
  final List<({String key, int count, List<ShelfItem> items})> groups;
}

/// One row of the list.
sealed class _Row {}

/// A group's heading, by its untranslated key.
class _HeadingRow extends _Row {
  _HeadingRow(this.key, this.count);
  final String key;
  final int count;
}

/// A work or a pile, as a row of the list.
class _ItemRow extends _Row {
  _ItemRow(this.item);
  final ShelfItem item;

  ValueKey<Object> get key => switch (item) {
    SingleWork(:final work) => ValueKey(('work', work.id)),
    final WorkStack s => ValueKey(('stack', s.name)),
  };
}

/// One line of a wall of covers; [first] and [last] say where its group starts and ends.
class _CoverRow extends _Row {
  _CoverRow(this.items, {required this.first, required this.last});
  final List<ShelfItem> items;
  final bool first, last;
}

/// One line of a wall of covers, [columns] across, each with its title and maker under it and its shelf status on it.
/// A wall is drawn a line at a time so that only the lines on screen are built: ten thousand covers in one block were
/// ten thousand pictures asked for at once. The spacing is the old wall's: 12 between covers, 14 between lines, 4
/// above a group's first line and below its last.
class _CoverLine extends StatelessWidget {
  const _CoverLine({
    required this.items,
    required this.columns,
    required this.first,
    required this.last,
    required this.onOpen,
    required this.onOpenStack,
    required this.selected,
    required this.onLongPress,
    this.highlight = '',
  });

  final String highlight;
  final List<ShelfItem> items;
  final int columns;
  final bool first, last;
  final ValueChanged<Work> onOpen;
  final ValueChanged<WorkStack> onOpenStack;
  final Set<int> selected;
  final ValueChanged<Work>? onLongPress;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(16, first ? 4 : 14, 16, last ? 4 : 0),
      child: LayoutBuilder(
        builder: (context, box) {
          const gap = 12.0;
          final w = (box.maxWidth - gap * (columns - 1)) / columns;
          final h = w * 1.5;
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < items.length; i++) ...[
                if (i > 0) const SizedBox(width: gap),
                switch (items[i]) {
                  final WorkStack stack => StackGridCell(
                    stack: stack,
                    width: w,
                    height: h,
                    onOpen: () => onOpenStack(stack),
                  ),
                  SingleWork(:final work) => _cell(context, work, w, h),
                },
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _cell(BuildContext context, Work work, double w, double h) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return SizedBox(
      width: w,
      child: InkWell(
        key: ValueKey('cover-${work.id}'),
        borderRadius: BorderRadius.circular(12),
        onTap: () => onOpen(work),
        onLongPress: onLongPress == null ? null : () => onLongPress!(work),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              children: [
                ClipRRect(
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(10),
                  ),
                  child: WorkCover(
                    work: work,
                    width: w,
                    height: h,
                    fallback: MonogramCover(work: work, width: w, height: h),
                  ),
                ),
                if (selected.contains(work.id))
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        color: scheme.primary.withValues(alpha: 0.28),
                        border: Border.all(color: scheme.primary, width: 3),
                      ),
                      child: Align(
                        alignment: Alignment.topRight,
                        child: Padding(
                          padding: const EdgeInsets.all(6),
                          child: Icon(
                            Ti.circleCheckFilled,
                            color: scheme.primary,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            WorkStatusBar(work: work, width: w),
            const SizedBox(height: 6),
            matchText(
              context,
              work.title,
              highlight,
              maxLines: nameLines(context, 2),
              overflow: nameOverflow(context),
              style: theme.textTheme.labelLarge,
            ),
            if (work.creator.isNotEmpty)
              matchText(
                context,
                work.creator,
                highlight,
                maxLines: nameLines(context, 1),
                overflow: nameOverflow(context),
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            if (hiddenWorkMatch(work, highlight) case final line?)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: MatchLineText(line: line, query: highlight),
              ),
          ],
        ),
      ),
    );
  }
}
