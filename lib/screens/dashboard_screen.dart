import 'imports_waiting_card.dart';
import '../listen/listen_kit.dart';
import 'listen/continue_row.dart';

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../detail/detail_frame.dart' show showDetailSheet;

import '../anthologies/anthologies.dart';
import '../api/offline_writes.dart';
import '../app_controller.dart';
import '../harness/harness.dart' show BackupPicker;
import '../imports/import_service.dart';
import '../library/follow_library.dart';
import '../library/library_store.dart';
import '../library/models.dart';
import '../quiz/quiz.dart';
import '../sync/auto_sync.dart';
import '../widgets/token_search.dart';
import 'quote_menu.dart';
import 'library_widgets.dart' show QuoteTile;
import 'quiz_screen.dart';
import 'quote_screen.dart';
import 'refused_changes.dart';
import '../l10n/l10n.dart';
import '../theme/tabler.dart';
import '../theme/material_surface.dart';
import '../theme/icon_sizes.dart';
import '../widgets/floating_button.dart';
import '../widgets/large_text.dart';
import '../widgets/page_foot.dart';
import '../widgets/section_heading.dart';
import 'pair_screen.dart';
import '../widgets/app_chip.dart';

/// The words at the top of Home for [now]: a greeting for the time of day (with [name] when the phone knows who it is
/// paired as), and one line about keeping quotes for the day.
String greetingFor(DateTime now, String? name) {
  final h = now.hour;
  final String hello;
  if (h < 5) {
    hello = tx('app.dashboard.up_late');
  } else if (h < 8) {
    hello = tx('app.dashboard.early_start');
  } else if (h < 12) {
    hello = tx('app.dashboard.good_morning');
  } else if (h < 17) {
    hello = tx('app.dashboard.good_afternoon');
  } else if (h < 21) {
    hello = tx('app.dashboard.good_evening');
  } else {
    hello = tx('app.dashboard.winding_down');
  }
  return name == null || name.isEmpty ? hello : '$hello, $name';
}

/// The line for the day: the same all day, a different one tomorrow, in the language the app is in when it is shown.
String epigraphFor(DateTime now) {
  const lines = 10; // greeting.epigraph.1 to .10
  final day = now.difference(DateTime(now.year)).inDays;
  return tx('greeting.epigraph.${day % lines + 1}');
}

/// The date above the greeting, in the app's language: "Friday 18 December", "শুক্রবার, 18 ডিসেম্বর".
String dateLine(DateTime now) => tx('app.dashboard.date_line', {
  'weekday': tx('app.date.weekday.${now.weekday}'),
  'day': now.day,
  'month': tx('vocab.month.${now.month}.label'),
});

/// The quotes saved on this day of the year in an earlier year (by the date the reader noted them).
List<Quote> onThisDay(List<Quote> all, DateTime now) => [
  for (final q in all)
    if (q.notedAt.toLocal().month == now.month &&
        q.notedAt.toLocal().day == now.day &&
        q.notedAt.toLocal().year != now.year)
      q,
];

/// Home: the day's greeting, what the library holds, the Daily Quiz and Practice, where the reader stands, a line at
/// random, the quotes saved on this day in earlier years, and the favourites.
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({
    super.key,
    required this.store,
    required this.quiz,
    required this.controller,
    required this.picker,
    this.anthologies,
    this.auto,
    this.onOpenLibrary,
    this.onSearch,
    this.onOpenCatalogue,
    this.imports,
    this.onOpenImports,
    this.onAdd,
    this.listen,
    this.writes,
    this.clock,
    this.random,
  });

  final LibraryStore store;
  final QuizService quiz;
  final AppController controller;
  final BackupPicker picker;
  final AnthologyService? anthologies;
  final AutoSync? auto;

  /// Taken when a tile is pressed; null leaves the tile as plain information.
  final VoidCallback? onOpenLibrary;

  /// What pressing search on the box does: the Library searches for the words.
  final ValueChanged<String>? onSearch;
  final VoidCallback? onOpenCatalogue;

  /// Where imported quotes wait for approval, and the way to look at them; null leaves the card out.
  final ImportService? imports;
  final VoidCallback? onOpenImports;

  /// What the Add button does, for the first steps an empty library is offered; null leaves that button out.
  final VoidCallback? onAdd;

  /// The listening player and Audiobookshelf sign-in, for the Continue listening row; null leaves the row out.
  final ListenKit? listen;

  /// The changes made offline, for the note of any the server would not take; null leaves the note out.
  final OfflineWrites? writes;

  /// The time and the dice, so a test can fix them.
  final DateTime Function()? clock;
  final math.Random? random;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen>
    with FollowsLibrary<DashboardScreen> {
  static const _favouritesShown = 4;

  /// How many of the day's quotes are shown under On this day.
  static const _todayShown = 5;

  // What Home shows, each read from the store as it is shown: counts, a few quotes, one at random. The whole
  // library is never loaded: at fifty thousand quotes that was tens of megabytes held for six numbers.
  Map<WorkKind, ({int works, int quotes})> _kinds = const {};
  int _total = 0;
  List<Quote> _today = const [];
  int _todayCount = 0;
  List<Quote> _favourites = const [];
  int _favouriteCount = 0;
  Map<int, Work> _byId = const {};
  bool _loaded = false;
  QuizScores? _scores;
  String? _scoresError;
  bool _scoresLoading = false;
  Quote? _shuffled;
  bool _allFavourites = false;
  int _pendingImports = 0;
  DateTime get _now => (widget.clock ?? DateTime.now)();
  math.Random get _random => widget.random ?? math.Random();

  @override
  void initState() {
    super.initState();
    widget.quiz.addListener(_rebuild);
    widget.controller.addListener(_pairingChanged);
    // a sync brings the server's library in: while it runs, the phone's is not yet known to be empty
    widget.auto?.addListener(_rebuild);
    _loadLibrary();
    _loadScores();
    _loadImports();
    widget.quiz.drain();
  }

  final _searchBox = TextEditingController();
  SearchSources _sources = const SearchSources();

  /// What the search box can suggest after `tag:`, `by:` and `in:`.
  Future<void> _loadSearchSources() async {
    try {
      final tags = await widget.store.tags();
      // the shared index has the credited names split out already
      final shelf = await widget.store.worksIndex();
      if (mounted) {
        setState(() {
          _sources = SearchSources(
            tags: tags,
            people: shelf.people,
            works: shelf.titles,
          );
        });
      }
    } on Object {
      // the box still searches, it just suggests less
    }
  }

  /// How many imported quotes wait for approval (the same count the Settings row is badged with).
  Future<void> _loadImports() async {
    final s = widget.imports;
    if (s == null || !s.available) {
      if (_pendingImports != 0 && mounted) setState(() => _pendingImports = 0);
      return;
    }
    try {
      final n = await s.pending();
      if (mounted) setState(() => _pendingImports = n);
    } on Object {
      // the card is a nicety; the Import screen says what is wrong
    }
  }

  @override
  void dispose() {
    widget.quiz.removeListener(_rebuild);
    widget.controller.removeListener(_pairingChanged);
    widget.auto?.removeListener(_rebuild);
    _searchBox.dispose();
    super.dispose();
  }

  void _rebuild() {
    if (mounted) setState(() {});
  }

  void _pairingChanged() {
    if (mounted) {
      _loadScores();
      _loadImports();
    }
  }

  @override
  LibraryStore get library => widget.store;

  /// Reads Home's library parts again: one read at a time, however many changes arrive (FollowsLibrary).
  Future<void> _loadLibrary() => reload();

  @override
  Future<void> loadLibrary() async {
    final store = widget.store;
    final now = _now;
    final shelf = await store.worksIndex();
    final kinds = await store.kindCounts();
    final total = await store.countQuotes();
    final todayCount = await store.countQuotes(onThisDay: now);
    final today = todayCount == 0
        ? const <Quote>[]
        : await store.quotes(onThisDay: now, limit: _todayShown);
    final favouriteCount = await store.countQuotes(favouritesOnly: true);
    // the first few, or every one once the reader has asked to see them all
    final favourites = favouriteCount == 0
        ? const <Quote>[]
        : await store.quotes(
            favouritesOnly: true,
            limit: _allFavourites ? null : _favouritesShown,
          );
    // a shuffled quote that has been deleted or changed is let go, or shown as it is now
    final s = _shuffled;
    final shuffled = s == null ? null : await store.quote(s.id);
    if (!mounted || reloadPending) return;
    setState(() {
      _byId = shelf.byId;
      _kinds = kinds;
      _total = total;
      _today = today;
      _todayCount = todayCount;
      _favourites = favourites;
      _favouriteCount = favouriteCount;
      _shuffled = shuffled;
      _loaded = true;
    });
    // the box's suggestions follow the shelf (cheap: the shared index is already read)
    unawaited(_loadSearchSources());
  }

  Future<void> _loadScores() async {
    if (!widget.quiz.available) {
      if (mounted) setState(() => _scores = null);
      return;
    }
    setState(() {
      _scoresLoading = true;
      _scoresError = null;
    });
    try {
      final s = await widget.quiz.scores();
      if (mounted) {
        setState(() {
          _scores = s;
          _scoresLoading = false;
        });
      }
    } on QuizException catch (e) {
      if (mounted) {
        setState(() {
          _scoresError = e.message;
          _scoresLoading = false;
        });
      }
    }
  }

  Future<void> _refresh() async {
    await Future.wait([_loadLibrary(), _loadScores(), widget.quiz.drain()]);
  }

  Future<void> _play(QuizMode mode) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => QuizScreen(service: widget.quiz, mode: mode),
      ),
    );
    if (mounted) await _loadScores();
  }

  Future<void> _openQuote(Quote q) async {
    await showDetailSheet<Object?>(
      context,
      (_) => QuoteScreen(
        store: widget.store,
        quoteId: q.id,
        picker: widget.picker,
        anthologies: widget.anthologies,
      ),
    );
    await _loadLibrary();
  }

  /// A quote at random: a number is drawn, and only that one quote is read (newest first, the order the library
  /// lists them in), a different one from the quote on show when there is more than one.
  Future<void> _shuffle() async {
    final n = _total;
    if (n == 0) return;
    Quote? pick;
    for (var tries = 0; tries < 8; tries++) {
      final at = await widget.store.quotes(
        limit: 1,
        offset: _random.nextInt(n),
      );
      if (at.isEmpty) continue;
      pick = at.single;
      if (n == 1 || pick.id != _shuffled?.id) break;
    }
    if (pick == null || !mounted) return;
    final shown = pick;
    setState(() => _shuffled = shown);
  }

  Widget _quoteTile(Quote q) => QuoteTile(
    key: ValueKey('home-quote-${q.id}'),
    quote: q,
    work: _byId[q.workId],
    onTap: () => _openQuote(q),
    onChip: (_) => _openQuote(q),
    onFavourite: () async {
      await widget.store.setFavorite(q.id, !q.favorite);
      await _loadLibrary();
    },
    menu: QuoteMenu(
      store: widget.store,
      quote: q,
      work: _byId[q.workId],
      picker: widget.picker,
      anthologies: widget.anthologies,
      onChanged: _loadLibrary,
    ),
  );

  /// A library with nothing in it: no work and no quote on the phone, none the server has a quiz for, and no sync
  /// still bringing one in.
  bool get _empty =>
      _loaded &&
      _total == 0 &&
      _kinds.values.every((n) => n.works == 0) &&
      (_scores?.states.total ?? 0) == 0 &&
      (_scores?.remaining ?? 0) == 0 &&
      !(widget.auto?.syncing ?? false);

  @override
  Widget build(BuildContext context) {
    final short = isShortAtLargeText(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final now = _now;
    final empty = _empty;
    final today = _today;
    final shownFavourites = _allFavourites
        ? _favourites
        : _favourites.take(_favouritesShown).toList();
    return RefreshIndicator(
      onRefresh: _refresh,
      edgeOffset: PageHead.bar(context),
      child: ListView(
        // Home wears the add button (app.dart), so its last card scrolls clear of it; its first line starts under the
        // status bar it scrolls under (ADR-0119)
        padding: EdgeInsets.only(
          top: PageHead.of(context),
          bottom: PageFoot.of(context, withButton: true),
        ),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
            child: Text(
              inCapitals(dateLine(now)),
              style: headingStyle(context, dateLine(now)),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Text(
              greetingFor(now, widget.controller.username),
              style: theme.textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.w700,
                letterSpacing: -0.5,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 6, 20, 16),
            child: Text(
              epigraphFor(now),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
                fontStyle: FontStyle.italic,
              ),
            ),
          ),
          Padding(
            // On a short phone at large text, and on one held sideways, the add button can stand at the box's height,
            // so the box ends before it. At large text it asks in one word, as the boards' does there (ADR-0149).
            padding: EdgeInsetsDirectional.fromSTEB(
              16,
              0,
              short || isSideways(context)
                  ? math.max(48, FloatingButton.sideOf(context)) + 8
                  : 16,
              8,
            ),
            child: TokenSearchField(
              controller: _searchBox,
              hintText: context.tr(
                short
                    ? 'search.box.aria'
                    : 'app.search.search_words_names_tags_and_titles',
              ),
              sources: () => _sources,
              onSubmitted: (text) => widget.onSearch?.call(text),
            ),
          ),
          if (widget.writes != null)
            RefusedChangesCard(writes: widget.writes!, works: _byId.values),
          if (widget.controller.serverUrl != null && !widget.controller.paired)
            _notPaired(context),
          // nothing to count, quiz or shuffle yet: how to start stands where they would
          if (empty) _firstSteps(context) else _tiles(context),
          if (widget.listen != null) ContinueListeningRow(kit: widget.listen!),
          if (_pendingImports > 0 && widget.onOpenImports != null)
            ImportsWaitingCard(
              count: _pendingImports,
              onReview: () => widget.onOpenImports?.call(),
            ),
          if (widget.quiz.waiting > 0) _waitingBanner(context),
          if (!empty) _quizCard(context),
          if (_scores != null && _scores!.states.total > 0)
            _states(context, _scores!),
          if (!empty) _shuffleSection(context),
          if (today.isNotEmpty) ...[
            SectionHeading(
              context.tr('app.dashboard.on_this_day'),
              count: countText(_todayCount),
            ),
            for (final q in today.take(_todayShown)) _quoteTile(q),
          ],
          if (_favourites.isNotEmpty) ...[
            SectionHeading(
              context.tr('stats.overview.favourites.label'),
              count: countText(_favouriteCount),
              countIcon: Ti.heartFilled,
            ),
            for (final q in shownFavourites) _quoteTile(q),
            if (_favouriteCount > _favouritesShown)
              Center(
                child: TextButton(
                  onPressed: () {
                    setState(() => _allFavourites = !_allFavourites);
                    // the rest of the favourites are read when asked for
                    _loadLibrary();
                  },
                  child: Text(
                    _allFavourites
                        ? context.tr('app.dashboard.show_fewer')
                        : context.tr(
                            'app.dashboard.view_more_favourites_shown',
                            {
                              'favourites_shown':
                                  _favouriteCount - _favouritesShown,
                            },
                          ),
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }

  /// A phone that has a server and is not paired with it: everything here is the phone's own, and nothing syncs.
  Widget _notPaired(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
    child: SurfaceCard(
      child: ListTile(
        leading: Icon(Ti.unlink, color: Theme.of(context).colorScheme.error),
        title: Text(
          context.tr(
            widget.controller.revoked
                ? 'app.settings.this_phone_was_unpaired_from_the'
                : 'app.dashboard.not_paired',
          ),
        ),
        subtitle: Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton(
            style: TextButton.styleFrom(
              padding: EdgeInsets.zero,
              alignment: AlignmentDirectional.centerStart,
            ),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => PairScreen(controller: widget.controller),
              ),
            ),
            child: Text(context.tr('app.home.pair_this_phone')),
          ),
        ),
      ),
    ),
  );

  /// What an empty library is offered: how to put the first words in it.
  Widget _firstSteps(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: SurfaceCard(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                context.tr('app.dashboard.start_your_library'),
                style: theme.textTheme.titleLarge,
              ),
              const SizedBox(height: 4),
              Text(
                context.tr('app.dashboard.add_a_quote_or_import_a_file'),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 14),
              // side by side, or one under the other where the two do not fit (large text, a narrow phone)
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (widget.onAdd != null)
                    FilledButton.icon(
                      onPressed: widget.onAdd,
                      icon: const Icon(Ti.plus),
                      label: Text(context.tr('app.add.title')),
                    ),
                  if (widget.onOpenImports != null)
                    OutlinedButton.icon(
                      onPressed: widget.onOpenImports,
                      icon: const Icon(Ti.fileImport),
                      label: Text(context.tr('app.add.file')),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tiles(BuildContext context) {
    var books = 0, titles = 0, bookQuotes = 0, screenQuotes = 0;
    // counted by the store, by kind: nothing is loaded to count it
    for (final MapEntry(key: kind, value: n) in _kinds.entries) {
      if (_isScreenKind(kind)) {
        titles += n.works;
        screenQuotes += n.quotes;
      } else {
        books += n.works;
        bookQuotes += n.quotes;
      }
    }
    // the two tiles are one height, so a label that wraps in one (large text, a narrow phone) does not leave the
    // other shorter and lower
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: _tile(
                context,
                icon: Ti.notebook,
                big: countText(books),
                label: context.tr(
                  books == 1
                      ? 'app.count.book_word.one'
                      : 'app.count.book_word.other',
                ),
                small: countWords('quote', bookQuotes),
                onTap: widget.onOpenLibrary,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _tile(
                context,
                icon: Ti.movie,
                big: countText(titles),
                label: context.tr(
                  titles == 1
                      ? 'app.count.title_word.one'
                      : 'app.count.title_word.other',
                ),
                small: countWords('line', screenQuotes),
                onTap: widget.onOpenCatalogue,
              ),
            ),
          ],
        ),
      ),
    );
  }

  bool _isScreenKind(WorkKind k) =>
      k == WorkKind.film || k == WorkKind.show || k == WorkKind.game;

  Widget _tile(
    BuildContext context, {
    required IconData icon,
    required String big,
    required String label,
    required String small,
    VoidCallback? onTap,
  }) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return SurfaceCard(
      color: scheme.secondaryContainer,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: scheme.onSecondaryContainer),
              const SizedBox(height: 10),
              Text(
                big,
                style: theme.textTheme.headlineMedium?.copyWith(
                  color: scheme.onSecondaryContainer,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                context.tr('app.dashboard.label_small', {
                  'label': label,
                  'small': small,
                }),
                style: theme.textTheme.labelLarge?.copyWith(
                  color: scheme.onSecondaryContainer,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _waitingBanner(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final n = widget.quiz.waiting;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: SurfaceCard(
        color: scheme.tertiaryContainer,
        child: ListTile(
          leading: Icon(Ti.cloudUpload, color: scheme.onTertiaryContainer),
          title: Text(
            trn('app.dashboard.answers_waiting', n),
            style: TextStyle(color: scheme.onTertiaryContainer),
          ),
          trailing: TextButton(
            onPressed: widget.quiz.drain,
            child: Text(context.tr('app.dashboard.send_now')),
          ),
        ),
      ),
    );
  }

  /// One card for both ways of being quizzed: today's quiz on top, then Practice under a rule.
  Widget _quizCard(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: SurfaceCard(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _dailyPart(context),
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 14),
                child: Divider(height: 1),
              ),
              _practicePart(context),
            ],
          ),
        ),
      ),
    );
  }

  /// The inside of the daily part of the quiz card.
  Widget _dailyPart(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final s = _scores;
    Widget body;
    if (!widget.quiz.available) {
      body = Text(
        context.tr('app.dashboard.connect_to_your_server_in_settings'),
        style: theme.textTheme.bodyMedium?.copyWith(
          color: scheme.onSurfaceVariant,
        ),
      );
    } else if (s == null && _scoresLoading) {
      body = const Padding(
        padding: EdgeInsets.symmetric(vertical: 8),
        child: LinearProgressIndicator(),
      );
    } else if (s == null) {
      body = Row(
        children: [
          Expanded(
            child: Text(
              _scoresError ??
                  context.tr('app.dashboard.could_not_load_today_s_quiz'),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
          TextButton(
            onPressed: _loadScores,
            child: Text(context.tr('common.source.retry')),
          ),
        ],
      );
    } else {
      final due = s.remaining;
      final done = s.dailyAnswered;
      final String headline;
      final String sub;
      if (due == 0 && done > 0) {
        headline = context.tr('app.dashboard.all_caught_up');
        sub = context.tr('app.dashboard.recalled_resurface', {
          'got': s.dailyGot,
          'again': s.dailyAnswered - s.dailyGot,
        });
      } else if (due == 0) {
        headline = context.tr('app.dashboard.nothing_due_today');
        sub = context.tr('app.dashboard.add_or_review_more_quotes_to');
      } else {
        headline = trn('app.dashboard.cards_due', due);
        sub = done > 0
            ? context.tr('app.dashboard.answered_so_far', {'n': done})
            : context.tr('app.dashboard.a_few_minutes');
      }
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // done for the day is said with the app's own tick, not a character typed after the words
          if (due == 0 && done > 0)
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: '$headline '),
                  WidgetSpan(
                    alignment: PlaceholderAlignment.middle,
                    child: Icon(
                      Ti.circleCheck,
                      size: 22,
                      color: scheme.primary,
                    ),
                  ),
                ],
              ),
              style: theme.textTheme.titleLarge,
            )
          else
            Text(headline, style: theme.textTheme.titleLarge),
          const SizedBox(height: 2),
          Text(
            sub,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          if (s.quota > 0) ...[
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                minHeight: 6,
                value: math.min(1, done / s.quota),
              ),
            ),
          ],
          if (due > 0) ...[
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: () => _play(QuizMode.daily),
              icon: const Icon(Ti.playerPlayFilled),
              label: Text(
                done > 0
                    ? context.tr('home.daily.resume.label')
                    : context.tr('home.daily.start.label'),
              ),
            ),
          ],
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _partHeading(
          context,
          icon: Ti.bolt,
          title: context.tr('app.dashboard.daily_quiz'),
          trailing: s != null && s.streak > 0
              ? AppChip(
                  compact: true,
                  avatar: const Icon(Ti.flame, size: IconSizes.inline),
                  label: Text(
                    context.tr('app.dashboard.streak_day_streak', {
                      'streak': s.streak,
                    }),
                  ),
                )
              : null,
        ),
        const SizedBox(height: 10),
        body,
      ],
    );
  }

  /// The heading of one part of the quiz card: its glyph and name, and [trailing] at the far end. When the two do not
  /// fit on one line (large text, a narrow phone) [trailing] goes to the next line rather than over the card's edge.
  Widget _partHeading(
    BuildContext context, {
    required IconData icon,
    required String title,
    Widget? trailing,
  }) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      runSpacing: 4,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: scheme.primary, size: IconSizes.dense),
            const SizedBox(width: 6),
            Flexible(child: Text(title, style: headingStyle(context, title))),
          ],
        ),
        ?trailing,
      ],
    );
  }

  /// The inside of the practice part of the quiz card.
  Widget _practicePart(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final s = _scores;
    final available = widget.quiz.available;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _partHeading(
          context,
          icon: Ti.barbell,
          title: context.tr('app.dashboard.practice'),
          trailing: Text(
            context.tr('home.practice.unlimited.label'),
            style: theme.textTheme.labelMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          s != null && s.practiceAnswered > 0
              ? context.tr('app.dashboard.practice_recalled', {
                  'got': s.practiceGot,
                  'answered': s.practiceAnswered,
                })
              : context.tr('app.dashboard.go_through_your_library_as_long'),
          style: theme.textTheme.bodyMedium?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 12),
        // the reset goes under the start when the two do not fit side by side (large text, a narrow phone)
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.tonalIcon(
              onPressed: available ? () => _play(QuizMode.practice) : null,
              icon: const Icon(Ti.playerPlayFilled),
              label: Text(context.tr('home.practice.start.label')),
            ),
            if (s != null && s.practiceAnswered > 0) ...[
              TextButton(
                onPressed: _resetPractice,
                child: Text(context.tr('app.dashboard.reset_score')),
              ),
            ],
          ],
        ),
      ],
    );
  }

  Future<void> _resetPractice() async {
    try {
      await widget.quiz.resetPractice();
      await _loadScores();
    } on QuizException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Widget _states(BuildContext context, QuizScores s) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final st = s.states;
    final parts = <(String, int, Color)>[
      (
        context.tr('home.states.help.remembered.label'),
        st.remembered,
        scheme.primary,
      ),
      (
        context.tr('home.states.help.forgetting.label'),
        st.forgetting,
        scheme.tertiary,
      ),
      (
        context.tr('home.states.help.forgotten.label'),
        st.probablyForgotten,
        scheme.error,
      ),
      (
        context.tr('app.dashboard.state_unseen'),
        st.unseen,
        scheme.outlineVariant,
      ),
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: SurfaceCard(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                context.tr('app.dashboard.where_you_stand'),
                style: headingStyle(
                  context,
                  context.tr('app.dashboard.where_you_stand'),
                ),
              ),
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: SizedBox(
                  height: 12,
                  child: Row(
                    children: [
                      for (final p in parts)
                        if (p.$2 > 0)
                          Expanded(
                            flex: p.$2,
                            child: ColoredBox(color: p.$3),
                          ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 16,
                runSpacing: 6,
                children: [
                  for (final p in parts)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircleAvatar(radius: 5, backgroundColor: p.$3),
                        const SizedBox(width: 6),
                        Text(
                          '${countText(p.$2)} ${p.$1}',
                          style: theme.textTheme.labelMedium,
                        ),
                      ],
                    ),
                ],
              ),
              if (s.capacity > 0 && st.total > s.capacity) ...[
                const SizedBox(height: 10),
                Text(
                  context.tr('app.dashboard.your_library_is_bigger_than_the', {
                    'capacity': s.capacity,
                    'total': st.total,
                  }),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _shuffleSection(BuildContext context) {
    final shuffled = _shuffled;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              onPressed: _total == 0 ? null : _shuffle,
              icon: const Icon(Ti.arrowsShuffle),
              label: Text(
                context.tr(
                  shuffled == null
                      ? 'home.shuffle.label'
                      : 'app.dashboard.another_one',
                ),
              ),
            ),
          ),
        ),
        if (shuffled != null) _quoteTile(shuffled),
      ],
    );
  }
}
