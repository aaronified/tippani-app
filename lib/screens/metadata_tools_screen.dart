import 'package:flutter/material.dart';

import '../people/choices.dart';
import '../text/human_date.dart';
import '../widgets/floating_button.dart';

import '../api/cached_read.dart';
import '../api/server_call.dart';
import '../library/models.dart' show Work;
import '../metadata/date_sweep.dart';
import '../metadata/metadata_service.dart';
import 'date_sweep_card.dart';
import '../people/picture.dart';
import '../l10n/l10n.dart';
import '../widgets/outcome.dart';
import '../l10n/server_words.dart';
import '../lookup/doors.dart' show FallbackMetadataService;
import '../lookup/notes.dart';
import '../theme/tabler.dart';
import '../theme/material_surface.dart';
import '../theme/icon_sizes.dart';
import '../widgets/edge_fade_row.dart';
import '../widgets/page_foot.dart';
import '../widgets/chip_wrap.dart';
import '../widgets/bar_search.dart';
import '../widgets/row_card.dart';
import '../widgets/sharing_tabs.dart';
import 'admin_sources_screen.dart' show sourceName;
import '../widgets/toggles.dart';
import '../widgets/app_chip.dart';
import '../widgets/problem_note.dart';
import 'library_widgets.dart';

void _say(BuildContext context, String text, [SnackBarAction? action]) =>
    sayOutcome(ScaffoldMessenger.of(context), text, action: action);

/// What a field of a work is called in words.
String fieldName(String f) =>
    {
      'title': tx('common.field.title.label'),
      'author': tx('common.field.author.label'),
      'director': tx('common.field.director.label'),
      'translator': tx('common.field.translator.label'),
      'editor': tx('common.field.editor.label'),
      'isbn': 'ISBN',
      'description': tx('common.field.description.label'),
      'year': tx('common.field.year.label'),
      'published_year': tx('common.field.year.label'),
      'release_year': tx('common.field.year.label'),
      'published_md': tx('app.date.month_day'),
      'release_md': tx('app.date.month_day'),
      'genres': tx('common.field.genres.label'),
      'series': tx('common.field.series.label'),
      'series_index': tx('app.metadata_tools.place_in_the_series'),
      'cover': tx('common.field.cover.label'),
      'poster': tx('common.field.poster.label'),
      'cast': tx('app.metadata_tools.field_cast'),
      'links': tx('common.field.links.label'),
      'portrait': tx('app.metadata_tools.field_portrait'),
      'bio': tx('app.metadata_tools.field_about'),
      'born': tx('app.metadata_tools.field_born'),
      'died': tx('app.metadata_tools.field_died'),
      'identity': tx('app.metadata_tools.source_link'),
      'language': tx('common.field.language.label'),
      'publisher': tx('common.field.publisher.label'),
      'pages': tx('common.field.pages.label'),
      'tmdb_id': tx('common.field.tmdb-id.label'),
      'tvdb_id': tx('common.field.tvdb-id.label'),
      'igdb_id': tx('common.field.igdb-id.label'),
    }[f] ??
    f.replaceAll('_', ' ');

/// A field's value in words: a list joined, nothing as "(empty)", a list of records as a count.
String valueText(Object? v, {String field = ''}) {
  final empty = tx('app.metadata_tools.empty');
  if (v == null) return empty;
  // dates and years read as they do everywhere else
  if (const {'born', 'died'}.contains(field) && v is String && v.isNotEmpty) {
    return humanPartialDate(v);
  }
  if (const {'year', 'published_year', 'release_year'}.contains(field) &&
      v is num &&
      v != 0) {
    return yearText(v.toInt());
  }
  if (const {'published_md', 'release_md'}.contains(field) &&
      v is String &&
      v.isNotEmpty) {
    return humanPartialDate(v);
  }
  if (v is String) return v.trim().isEmpty ? empty : v.trim();
  if (v is num) return v == 0 ? empty : '$v';
  if (v is List) {
    if (v.isEmpty) return empty;
    if (v.every((x) => x is String || x is num)) return v.join(', ');
    return trn('app.metadata_tools.entries', v.length);
  }
  return '$v';
}

// against the words for nothing in the app's language, not the English ones
bool _isEmpty(Object? v) => valueText(v) == valueText(null);

/// Looking after the library's details: the works that still lack something (a cover, an author, a year, a
/// synopsis) with the server's checks against the web for their changes to approve, and the works saved twice, to
/// merge. The server can also fill every work's gaps by itself, and an admin can ask it to fetch covers.
class MetadataToolsScreen extends StatefulWidget {
  const MetadataToolsScreen({
    super.key,
    required this.service,
    this.admin = false,
    this.onChanged,
    this.sweep,
    this.onSwept,
    this.onOpenWork,
  });

  final MetadataService service;

  /// An admin account may ask for covers to be fetched.
  final bool admin;

  /// Called after the server's copy of a work changed, so the phone can pull it.
  final VoidCallback? onChanged;

  /// The server's date sweep; its card is drawn only where [DateSweepService.available].
  final DateSweepService? sweep;

  /// Brings the phone's copy up to date at once after a sweep, rather than at the next change.
  final Future<void> Function()? onSwept;

  /// Opens the phone's copy of a work a sweep's line names.
  final void Function(BuildContext context, Work work)? onOpenWork;

  @override
  State<MetadataToolsScreen> createState() => _MetadataToolsScreenState();
}

class _MetadataToolsScreenState extends State<MetadataToolsScreen>
    with SingleTickerProviderStateMixin {
  late final _tabs = TabController(length: 2, vsync: this);
  List<GapWork>? _works;
  List<List<DuplicateWork>>? _dups;
  String? _problem;
  String _gap = '';
  String _query = '';
  final _picked = <String>{};
  bool _checking = false;
  DateSweepRun? _sweep;

  @override
  void initState() {
    super.initState();
    _read();
    final sweep = widget.sweep;
    if (sweep != null && sweep.available) {
      _sweep = DateSweepRun(
        sweep,
        onDone: widget.onSwept ?? () async => widget.onChanged?.call(),
      )..load();
    }
  }

  @override
  void dispose() {
    _sweep?.dispose();
    _tabs.dispose();
    super.dispose();
  }

  String _key(GapWork w) => '${w.kind}:${w.id}';

  /// Whether the works listed are this phone's own, with no server to ask about them (ADR-0156).
  bool get _phoneListed {
    final s = widget.service;
    return s is FallbackMetadataService && s.listedByPhone;
  }

  final _reads = CachedRead();

  /// The phone's copy at once, the server's answer in place of it when it lands (ADR-0032). [live] is the read
  /// after a check was applied or two works were merged, which never answers from the phone.
  Future<void> _read({bool live = false}) =>
      _reads.run<({List<GapWork> works, List<List<DuplicateWork>> dups})>(
        load: () async => (
          works: await widget.service.works(),
          dups: await widget.service.duplicates(),
        ),
        alive: () => mounted,
        haveCopy: _works != null,
        live: live,
        draw: (v) => setState(() {
          _works = v.works;
          _dups = v.dups;
          _problem = null;
          _picked.removeWhere((k) => !v.works.any((x) => _key(x) == k));
        }),
        fail: (e) => setState(() => _problem = problemText(e)),
      );

  /// Starts a job over the whole library: [said] where the server takes it, [mine] while this phone does it itself,
  /// and then what it fetched, counted with the words [got].
  Future<void> _job(
    Future<void> Function() start,
    String said,
    String mine,
    String got,
  ) async {
    final service = widget.service;
    try {
      if (_phoneListed) {
        setState(() => _checking = true);
        _say(context, mine);
      }
      await start();
      if (!mounted) return;
      if (service is FallbackMetadataService && service.foundByPhone) {
        widget.onChanged?.call();
        await _read(live: true);
        final n = service.changed;
        if (mounted) {
          _say(context, fetchedWords([if (n > 0) trn(got, n)]));
        }
      } else {
        _say(context, said);
      }
    } on ServerException catch (e) {
      if (mounted) _say(context, notFetchedWords(e));
    } finally {
      if (mounted && _checking) setState(() => _checking = false);
    }
  }

  Future<void> _check(List<GapWork> works) async {
    if (works.isEmpty) return;
    setState(() => _checking = true);
    List<ReverifyItem> items;
    try {
      items = await widget.service.check(works);
    } on ServerException catch (e) {
      if (mounted) {
        setState(() => _checking = false);
        _say(context, notFetchedWords(e));
      }
      return;
    }
    if (!mounted) return;
    setState(() => _checking = false);
    final withChanges = [
      for (final i in items)
        if (i.checked && i.diffs.isNotEmpty) i,
    ];
    final upToDate = items.where((i) => i.checked && i.diffs.isEmpty).length;
    final unpinned = items.where((i) => i.status == 'unpinned').length;
    // a name several people share is a question for the reader, not a source that failed (ADR-0164)
    final choose = items.where((i) => i.status == 'choose').length;
    final failed = items
        .where((i) => !const {'ok', 'unpinned', 'choose'}.contains(i.status))
        .length;
    final summary = [
      if (upToDate > 0)
        context.tr('app.metadata_tools.n_up_to_date', {'n': upToDate}),
      if (unpinned > 0) trn('app.metadata_tools.no_id', unpinned),
      if (choose > 0) trn('app.choices.need', choose),
      if (failed > 0)
        context.tr('app.metadata_tools.n_unreachable', {'n': failed}),
    ].join(', ');
    // listed under the changes with why, so the count of what could not be reached names its works
    final unchecked = [
      for (final i in items)
        if (!i.checked && i.status != 'unpinned') i,
    ];
    if (withChanges.isEmpty) {
      // nothing was fetched where not one of them could be asked about
      final asked = items.isEmpty || choose > 0 || items.any((i) => i.checked);
      // what this phone could not ask for want of a key is said, with the way to type one
      final keyless = items.where((i) => i.needsKey).firstOrNull;
      final open = choose > 0 ? PeopleChoicesScope.listOf(context) : null;
      final navigator = Navigator.of(context, rootNavigator: true);
      sayOutcome(
        ScaffoldMessenger.of(context),
        asked ? fetchedWords(const []) : notFetchedWords(summary),
        notes: [
          if (asked && unpinned + failed + choose > 0) summary,
          if (keyless != null) serverWords(keyless.error),
          if (byPhone(widget.service)) context.tr('app.lookup.by_phone'),
        ],
        action: open != null
            ? SnackBarAction(
                label: context.tr('people.choice.go'),
                onPressed: () {
                  if (navigator.mounted) open(navigator.context);
                },
              )
            : keyless == null
            ? null
            : keysAction(context),
      );
      return;
    }
    final applied = await Navigator.of(context).push<int>(
      MaterialPageRoute(
        builder: (_) => ReverifyReviewScreen(
          service: widget.service,
          items: [...withChanges, ...unchecked],
          note: summary,
        ),
      ),
    );
    if (applied != null && applied > 0) {
      widget.onChanged?.call();
      await _read(live: true);
    }
  }

  Future<void> _merge(List<DuplicateWork> group) async {
    var keep = group.reduce((a, b) => b.quotes > a.quotes ? b : a).id;
    final go = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, set) => AlertDialog(
          title: Text(context.tr('app.bulk_bar.merge_into_one')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                context.tr(
                  'app.metadata_tools.quotes_tags_and_credits_move_to',
                ),
              ),
              RadioGroup<int>(
                groupValue: keep,
                onChanged: (v) => set(() => keep = v ?? keep),
                child: Column(
                  children: [
                    for (final w in group)
                      AppRadioRow<int>(
                        value: w.id,
                        title: Text(w.title),
                        subtitle: Text(
                          [
                            if (w.creator.isNotEmpty) w.creator,
                            if (w.year != 0) yearText(w.year),
                            countWords('quote', w.quotes),
                            if (w.hasCover)
                              tx('app.metadata_tools.has_a_cover'),
                          ].join(' · '),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(context.tr('common.action.cancel.label')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(context.tr('staging.move.merge.button.label')),
            ),
          ],
        ),
      ),
    );
    if (go != true || !mounted) return;
    final book = group.first.kind != 'movie';
    try {
      await widget.service.merge(
        book: book,
        into: keep,
        from: [
          for (final w in group)
            if (w.id != keep) w.id,
        ],
      );
      widget.onChanged?.call();
      await _read(live: true);
    } on ServerException catch (e) {
      if (mounted) _say(context, e.message);
    }
  }

  List<GapWork> _shown() {
    final all = _works ?? const [];
    final q = _query.toLowerCase();
    return [
      for (final w in all)
        if (w.gaps.isNotEmpty &&
            (_gap.isEmpty || w.gaps.contains(_gap)) &&
            (q.isEmpty ||
                w.title.toLowerCase().contains(q) ||
                w.creator.toLowerCase().contains(q)))
          w,
    ];
  }

  Widget _worksTab() {
    final all = _works!;
    final shown = _shown();
    final gaps = {for (final w in all) ...w.gaps}.toList()..sort();
    final scheme = Theme.of(context).colorScheme;
    final sweep = _sweep;
    // at the head of the list and scrolling with it: a work can lack its day and nothing this list counts
    final dates = sweep == null
        ? null
        : DateSweepCard(run: sweep, onOpenWork: widget.onOpenWork);
    return Column(
      children: [
        if (gaps.isNotEmpty)
          EdgeFade(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: Row(
                children: [
                  for (final g in gaps)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: AppChip.filter(
                        label: Text(
                          context.tr('app.metadata_tools.no_g_n', {
                            // "No author", not "No Author": the gap's name is inside a sentence here
                            'g': g.toLowerCase(),
                            'n': all.where((w) => w.gaps.contains(g)).length,
                          }),
                        ),
                        selected: _gap == g,
                        onSelected: (v) => setState(() => _gap = v ? g : ''),
                      ),
                    ),
                ],
              ),
            ),
          ),
        if (_checking) const LinearProgressIndicator(),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _read,
            child: shown.isEmpty
                ? ListView(
                    children: [
                      ?dates,
                      EmptyState(
                        icon: all.every((w) => w.gaps.isEmpty)
                            ? Ti.circleCheck
                            : Ti.search,
                        title: all.every((w) => w.gaps.isEmpty)
                            ? context.tr(
                                'app.metadata_tools.every_work_has_all_its_details',
                              )
                            : context.tr('app.metadata_tools.no_work_matches'),
                      ),
                    ],
                  )
                : ListView(
                    padding: const EdgeInsets.only(bottom: 24),
                    children: [
                      ?dates,
                      for (final w in shown)
                        RowCard(
                          color: _picked.contains(_key(w))
                              ? scheme.secondaryContainer
                              : null,
                          child: NamedTile(
                            name: w.title,
                            pictureWidth: 40,
                            picture: ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: StoredPicture(
                                name: w.cover,
                                width: 40,
                                height: 56,
                                fallback: Container(
                                  width: 40,
                                  height: 56,
                                  color: scheme.surfaceContainerHighest,
                                  alignment: Alignment.center,
                                  child: Icon(
                                    w.isBook ? Ti.book2 : Ti.movie,
                                    size: IconSizes.dense,
                                  ),
                                ),
                              ),
                            ),
                            subtitle: Text(
                              [
                                if (w.creator.isNotEmpty) w.creator,
                                context.tr('app.metadata_tools.missing_x_x2', {
                                  'x': w.gaps.join(', '),
                                  'x2': w.lowRes
                                      ? ' · ${context.tr('app.metadata_tools.small_cover')}'
                                      : '',
                                }),
                              ].join('\n'),
                            ),
                            selected: _picked.contains(_key(w)),
                            onTap: () {
                              if (_picked.isNotEmpty) {
                                setState(
                                  () => _picked.contains(_key(w))
                                      ? _picked.remove(_key(w))
                                      : _picked.add(_key(w)),
                                );
                              } else {
                                _check([w]);
                              }
                            },
                            onLongPress: () =>
                                setState(() => _picked.add(_key(w))),
                            end: _picked.isNotEmpty
                                ? null
                                : const Icon(Ti.worldSearch),
                          ),
                        ),
                    ],
                  ),
          ),
        ),
      ],
    );
  }

  Widget _dupsTab() {
    final groups = _dups!;
    final service = widget.service;
    // nothing was compared: only the server looks for works saved twice
    if (_phoneListed) {
      return ListView(
        children: [
          EmptyState(
            icon: Ti.cloudOff,
            hint: context.tr(
              service is FallbackMetadataService && service.phoneOnly
                  ? 'app.settings.needs_pairing'
                  : 'app.admin_service.the_server_could_not_be_reached',
            ),
          ),
        ],
      );
    }
    if (groups.isEmpty) {
      return ListView(
        children: [
          EmptyState(
            icon: Ti.copy,
            title: context.tr('app.metadata_tools.no_work_looks_saved_twice'),
          ),
        ],
      );
    }
    return RefreshIndicator(
      onRefresh: _read,
      child: ListView(
        padding: const EdgeInsets.only(bottom: 24, top: 8),
        children: [
          for (final g in groups)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: SurfaceCard(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final w in g)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Text(
                            [
                              w.title,
                              if (w.creator.isNotEmpty) w.creator,
                              if (w.year != 0) yearText(w.year),
                              countWords('quote', w.quotes),
                            ].join(' · '),
                          ),
                        ),
                      Align(
                        alignment: Alignment.centerRight,
                        child: FilledButton.tonal(
                          onPressed: () => _merge(g),
                          child: Text(
                            context.tr('app.metadata_tools.merge_n', {
                              'n': g.length,
                            }),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final works = _works;
    final selecting = _picked.isNotEmpty;
    return Scaffold(
      appBar: ShellAppBar(
        leading: selecting
            ? IconButton(
                tooltip: context.tr('app.metadata_tools.clear_the_choice'),
                icon: const Icon(Ti.x),
                onPressed: () => setState(_picked.clear),
              )
            : null,
        title: Text(
          selecting
              ? '${_picked.length} chosen'
              : context.tr('app.settings.details_and_duplicates'),
        ),
        actions: [
          if (selecting)
            TextButton.icon(
              onPressed: _checking
                  ? null
                  : () {
                      final chosen = [
                        for (final w in works ?? const <GapWork>[])
                          if (_picked.contains(_key(w))) w,
                      ];
                      setState(_picked.clear);
                      _check(chosen);
                    },
              icon: const Icon(Ti.worldSearch),
              label: Text(context.tr('app.metadata_tools.re_check')),
            )
          else
            PopupMenuButton<String>(
              icon: const Icon(Ti.dotsVertical),
              tooltip: context.tr('settings.appearance.contrast.more.label'),
              enabled: !_checking,
              onSelected: (v) {
                if (v == 'fill') {
                  _job(
                    widget.service.fillAll,
                    tx('app.metadata_tools.filling_in'),
                    tx('app.lookup.filling'),
                    'app.outcome.details',
                  );
                } else if (v == 'covers') {
                  _job(
                    widget.service.fetchCovers,
                    context.tr(
                      'app.metadata_tools.the_server_is_fetching_the_missing',
                    ),
                    tx('app.lookup.fetching_covers'),
                    'app.outcome.covers',
                  );
                }
              },
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: 'fill',
                  child: Text(
                    context.tr('app.metadata_tools.fill_every_work_s_gaps'),
                  ),
                ),
                // on a server this is an admin's job; a phone's own library is its reader's
                if (widget.admin || _phoneListed)
                  PopupMenuItem(
                    value: 'covers',
                    child: Text(
                      context.tr('app.metadata_tools.fetch_missing_covers'),
                    ),
                  ),
              ],
            ),
        ],
        bottom: PreferredSize(
          // the search and the tabs: what the bar's surface holds under the title
          preferredSize: Size.fromHeight(
            BarSearch.heightFor(
                  context,
                  context.tr('app.metadata_tools.search_titles_and_creators'),
                ) +
                kTextTabBarHeight,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              BarSearch(
                hintText: context.tr(
                  'app.metadata_tools.search_titles_and_creators',
                ),
                onChanged: (v) => setState(() => _query = v.trim()),
              ),
              // the tabs under the search, on the bar's one surface (ADR-0121)
              SharingTabs(
                controller: _tabs,
                labels: [
                  works == null
                      ? context.tr('app.metadata_tools.gaps')
                      : context.tr('app.metadata_tools.gaps_n', {
                          'n': works.where((w) => w.gaps.isNotEmpty).length,
                        }),
                  _dups == null || _phoneListed
                      ? context.tr('app.metadata_tools.saved_twice')
                      : context.tr('app.metadata_tools.saved_twice_n', {
                          'n': _dups!.length,
                        }),
                ],
              ),
            ],
          ),
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: _problem != null && works == null
                ? ProblemState(
                    cause: _problem!,
                    onRetry: _read,
                    retryLabel: context.tr('common.source.retry'),
                  )
                : works == null || _dups == null
                ? const Center(child: CircularProgressIndicator())
                : TabBarView(
                    controller: _tabs,
                    children: [_worksTab(), _dupsTab()],
                  ),
          ),
        ],
      ),
    );
  }
}

/// The changes a check found, for the reader to accept or leave: each field with what is stored and what the web
/// says, a choice of which supplier where several answered, and what is left alone if it changed meanwhile.
/// Pops with how many works were written.
class ReverifyReviewScreen extends StatefulWidget {
  const ReverifyReviewScreen({
    super.key,
    required this.service,
    required this.items,
    this.note = '',
  });

  final MetadataService service;
  final List<ReverifyItem> items;
  final String note;

  @override
  State<ReverifyReviewScreen> createState() => _ReverifyReviewScreenState();
}

class _ReverifyReviewScreenState extends State<ReverifyReviewScreen> {
  /// 'type:id:field' -> ticked
  final _on = <String, bool>{};

  /// 'type:id:field' -> the index of the supplier chosen (0 is the preferred)
  final _alt = <String, int>{};
  bool _saving = false;

  String _k(ReverifyItem i, FieldDiff d) => '${i.type}:${i.id}:${d.field}';

  @override
  void initState() {
    super.initState();
    for (final i in widget.items) {
      for (final d in i.diffs) {
        // fill what is empty by default; replacing something the reader has is theirs to tick
        // nor a month and day the reader set or cleared, nor one whose year would replace theirs
        final yearTaken =
            d.field.endsWith('_md') &&
            i.diffs.any(
              (y) =>
                  y.field == d.field.replaceFirst('_md', '_year') &&
                  !_isEmpty(y.stored),
            );
        _on[_k(i, d)] =
            _isEmpty(d.stored) &&
            d.field != 'identity' &&
            !d.yours &&
            !yearTaken;
      }
    }
  }

  ({Object? value, String source}) _pick(ReverifyItem i, FieldDiff d) {
    final n = _alt[_k(i, d)] ?? 0;
    if (d.alts.isNotEmpty && n < d.alts.length) {
      return (value: d.alts[n].value, source: d.alts[n].source);
    }
    return (value: d.fresh, source: d.source.isEmpty ? i.source : d.source);
  }

  int get _count => _on.values.where((v) => v).length;

  Future<void> _apply() async {
    final out = <ApplyItem>[];
    for (final i in widget.items) {
      final set = <String, Object?>{};
      final sources = <String, String>{};
      final expect = <String, Object?>{};
      for (final d in i.diffs) {
        if (_on[_k(i, d)] != true) continue;
        final p = _pick(i, d);
        set[d.field] = p.value;
        if (p.source.isNotEmpty) sources[d.field] = p.source;
        expect[d.field] = d.stored;
      }
      if (set.isNotEmpty) {
        out.add(
          ApplyItem(
            type: i.type,
            id: i.id,
            set: set,
            sources: sources,
            expect: expect,
          ),
        );
      }
    }
    if (out.isEmpty) return;
    setState(() => _saving = true);
    try {
      final results = await widget.service.apply(out);
      if (!mounted) return;
      final ok = results.where((r) => r.ok).length;
      final bad = results.where((r) => !r.ok).toList();
      final notes = results.where((r) => r.note.isNotEmpty).toList();
      final written = {
        for (final r in results)
          if (r.ok) '${r.type}:${r.id}',
      };
      final filled = <String>{
        for (final a in out)
          if (written.contains('${a.type}:${a.id}'))
            for (final f in a.set.keys) fieldName(f),
      };
      sayOutcome(
        ScaffoldMessenger.of(context),
        ok > 0
            ? fetchedWords(filled)
            : trn('app.metadata_tools.works_updated', ok),
        notes: [
          // one work's fields say enough; for more, how many works too
          if (ok > 1) trn('app.metadata_tools.works_updated', ok),
          if (bad.isNotEmpty)
            context.tr('app.metadata_tools.n_could_not_be', {
              'n': bad.length,
              'why': serverWords(bad.first.error),
            }),
          if (notes.isNotEmpty) serverNote(notes.first.note, fieldName),
        ],
      );
      Navigator.of(context).pop(ok);
    } on ServerException catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        _say(context, e.message);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: ShellAppBar(
        title: Text(context.tr('app.metadata_tools.what_the_web_says')),
      ),
      body: UnderTheBar(
        builder: (context) => ListView(
          padding: PageHead.under(
            context,
            EdgeInsets.only(bottom: PageFoot.of(context)),
          ),
          children: [
            PhoneNote(
              widget.service,
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
            ),
            if (widget.note.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                child: Text(widget.note, style: theme.textTheme.bodySmall),
              ),
            for (final i in widget.items) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
                child: Text(
                  i.title.isEmpty ? context.tr('add.mode.work.label') : i.title,
                  style: theme.textTheme.titleMedium,
                ),
              ),
              if (!i.checked)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
                  child: ErrorLine(
                    context.tr('app.metadata_tools.not_checked_x', {
                      'x': i.error.isEmpty
                          ? context.tr('app.work.sources_unreachable')
                          : serverWords(i.error),
                    }),
                  ),
                ),
              for (final d in i.diffs)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 4,
                  ),
                  child: SurfaceCard(
                    child: AppCheckRow(
                      value: _on[_k(i, d)] ?? false,
                      onChanged: (v) =>
                          setState(() => _on[_k(i, d)] = v ?? false),
                      title: Text(fieldName(d.field)),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            context.tr('app.checks_tabs.now_x', {
                              'x': valueText(d.stored, field: d.field),
                            }),
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: scheme.onSurfaceVariant),
                          ),
                          Text(
                            context.tr('app.metadata_tools.web_x', {
                              'x': valueText(_pick(i, d).value, field: d.field),
                            }),
                            maxLines: 6,
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (d.alts.length > 1)
                            ChipWrap(
                              compact: true,
                              children: [
                                for (var n = 0; n < d.alts.length; n++)
                                  AppChip.choice(
                                    label: Text(sourceName(d.alts[n].source)),
                                    selected: (_alt[_k(i, d)] ?? 0) == n,
                                    compact: true,
                                    onSelected: (_) =>
                                        setState(() => _alt[_k(i, d)] = n),
                                  ),
                              ],
                            )
                          else if (_pick(i, d).source.isNotEmpty)
                            Text(
                              context.tr('app.metadata_tools.from_source', {
                                'source': sourceName(_pick(i, d).source),
                              }),
                              style: theme.textTheme.labelSmall,
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ],
        ),
      ),
      // Apply has a bar of its own at the foot, so it never lies over a value the web offers
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              FloatingButton.worded(
                heroTag: 'apply-checks',
                onPressed: _count == 0 || _saving ? null : _apply,
                icon: _saving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2.5),
                      )
                    : const Icon(Ti.check),
                words: Text(
                  _count == 0
                      ? context.tr('app.metadata_tools.nothing_ticked')
                      : context.tr('app.metadata_tools.apply_n', {'n': _count}),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
