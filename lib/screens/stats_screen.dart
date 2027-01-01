import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../anthologies/anthologies.dart';
import '../api/cached_read.dart';
import '../harness/harness.dart' show BackupPicker;
import '../library/cover_cache.dart';
import '../library/library_store.dart';
import '../library/models.dart';
import '../people/people_directory.dart';
import '../text/soft_breaks.dart';
import '../tools/server_tools.dart';
import 'filtered_quotes_screen.dart';
import 'quote_form_screen.dart' show quoteColour, quoteColourName;
import '../text/human_date.dart';
import '../l10n/l10n.dart';
import '../theme/material_surface.dart';
import '../widgets/edge_fade_row.dart';
import '../widgets/fitting_segments.dart';
import '../theme/elevation.dart';
import '../widgets/message_bar.dart';
import '../widgets/app_chip.dart';
import '../widgets/problem_note.dart';

const _green = Color(0xFF6BAA75);
const _amber = Color(0xFFE59A4A);
const _red = Color(0xFFD2685B);

/// The shortest a bar that is compared with others may be.
const double _minBar = 80;

/// The numbers the server keeps about the library, as the web's Statistics page shows them and a little more
/// at home on a phone: the totals, an activity calendar, where the library stands on the forgetting curve, the
/// most-this and most-that tiles with their covers and faces, a timeline, a breakdown by author, actor, character,
/// language and more with portraits, the colours and the top tags. Names and tags open the quotes behind them.
class StatsScreen extends StatefulWidget {
  const StatsScreen({
    super.key,
    required this.tools,
    this.store,
    this.picker,
    this.anthologies,
  });

  final ServerTools tools;

  /// The phone's library, so a name or a tag can open the quotes behind it; null leaves them as plain text.
  final LibraryStore? store;
  final BackupPicker? picker;
  final AnthologyService? anthologies;

  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends State<StatsScreen> {
  LibraryStats? _stats;
  String? _problem;

  @override
  void initState() {
    super.initState();
    _load();
  }

  final _read = CachedRead();

  /// The phone's copy at once, the server's answer in place of it when it lands (ADR-0032).
  Future<void> _load() => _read.run<LibraryStats>(
    load: widget.tools.stats,
    alive: () => mounted,
    haveCopy: _stats != null,
    draw: (s) => setState(() {
      _stats = s;
      _problem = null;
    }),
    fail: (e) => setState(() => _problem = problemText(e)),
  );

  bool get _canOpen => widget.store != null && widget.picker != null;

  void _openQuery(String title, {String? tag, String? query}) {
    if (!_canOpen) return;
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => FilteredQuotesScreen(
          store: widget.store!,
          picker: widget.picker!,
          title: title,
          tag: tag,
          query: query ?? '',
          anthologies: widget.anthologies,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = _stats;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    // The value stands beside its label while it is one line in its share of the row, and under it, across the whole
    // row, where it is not: a work's whole title can be the value (F-063), and at large text the label alone can want
    // most of the row. It wraps rather than clips; the title is what the row is there to show.
    Widget row(String label, Object value) {
      final said = context.tr('app.prefs.value', {'value': value});
      return ListTile(
        dense: true,
        title: LayoutBuilder(
          builder: (context, box) {
            // the label is drawn in the tile's own style, which the context under the tile carries
            final labelWord = _measured(context, softBreaks(label), null).word;
            final wide = _measured(
              context,
              said,
              theme.textTheme.titleMedium,
            ).line;
            final beside =
                wide <= box.maxWidth * 0.55 &&
                labelWord + 16 + wide <= box.maxWidth;
            final shown = Text(
              said,
              textAlign: beside ? TextAlign.end : TextAlign.start,
              style: theme.textTheme.titleMedium,
            );
            if (!beside) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [BreakableText(label), shown],
              );
            }
            return Row(
              children: [
                Expanded(child: BreakableText(label)),
                const SizedBox(width: 16),
                shown,
              ],
            );
          },
        ),
      );
    }

    Widget big(String label, Object value) => SurfaceCard(
      color: scheme.secondaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              value is int ? countText(value) : '$value',
              style: theme.textTheme.headlineMedium?.copyWith(
                color: scheme.onSecondaryContainer,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: theme.textTheme.labelLarge?.copyWith(
                color: scheme.onSecondaryContainer,
              ),
            ),
          ],
        ),
      ),
    );
    return Scaffold(
      appBar: ShellAppBar(title: Text(context.tr('app.settings.statistics'))),
      body: AboveTheMessage(
        child: Column(
          children: [
            Expanded(
              child: _problem != null
                  ? ProblemState(
                      cause: _problem!,
                      onRetry: _load,
                      retryLabel: context.tr('common.source.retry'),
                    )
                  : s == null
                  ? const Center(child: CircularProgressIndicator())
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                        children: [
                          // Two to a row, each row as tall as its text needs: a ratio of the width made a 147 dp wide
                          // card 70 tall, 4.8 dp too short for its number and label.
                          _Tiles(
                            children: [
                              // every quote of every kind, not only the ones on the Quotes tab
                              big(
                                context.tr('account.widget.field.quotes'),
                                s.quotes,
                              ),
                              big(
                                context.tr('stats.overview.favourites.label'),
                                s.favourites,
                              ),
                              big(
                                context.tr('stats.overview.books.label'),
                                s.books,
                              ),
                              big(
                                context.tr('stats.breakdown.films.label'),
                                s.films,
                              ),
                              big(
                                context.tr('stats.breakdown.shows.label'),
                                s.shows,
                              ),
                              if (s.games > 0)
                                big(
                                  context.tr('movies.filters.media.game.label'),
                                  s.games,
                                ),
                              big(
                                context.tr('common.field.tags.label'),
                                s.tags,
                              ),
                              big(
                                context.tr('nav.tab.anthologies.label'),
                                s.anthologies,
                              ),
                            ],
                          ),
                          if (s.saves.any((d) => d.count > 0) ||
                              s.quiz.any((d) => d.count > 0) ||
                              s.practice.any((d) => d.count > 0)) ...[
                            const SizedBox(height: 16),
                            _Activity(stats: s),
                          ],
                          if (s.recall.total > 0) ...[
                            const SizedBox(height: 16),
                            _Memory(recall: s.recall),
                          ],
                          const SizedBox(height: 16),
                          _Superlatives(
                            stats: s,
                            onOpen: _canOpen
                                ? (n) => _openQuery(n, query: n)
                                : null,
                          ),
                          if (s.timeline.isNotEmpty) ...[
                            const SizedBox(height: 16),
                            _Timeline(years: s.timeline),
                          ],
                          if (s.breakdown.values.any(
                            (b) => b.top.isNotEmpty,
                          )) ...[
                            const SizedBox(height: 16),
                            _BreakdownCard(
                              breakdown: s.breakdown,
                              onOpen: _canOpen
                                  ? (n) => _openQuery(n, query: n)
                                  : null,
                            ),
                          ],
                          if (s.colours.values.any((n) => n > 0)) ...[
                            const SizedBox(height: 16),
                            _Colours(colours: s.colours),
                          ],
                          if (s.firstSaved.isNotEmpty ||
                              s.busiestMonth.isNotEmpty ||
                              s.mostQuoted.isNotEmpty) ...[
                            const SizedBox(height: 16),
                            SurfaceCard(
                              child: Column(
                                children: [
                                  if (s.firstSaved.isNotEmpty)
                                    row(
                                      context.tr('app.stats.first_saved'),
                                      humanPartialDate(s.firstSaved),
                                    ),
                                  if (s.busiestMonth.isNotEmpty)
                                    row(
                                      context.tr(
                                        'stats.super.busiest-month.label',
                                      ),
                                      '${humanPartialDate(s.busiestMonth)} (${countText(s.busiestMonthCount)})',
                                    ),
                                  if (s.mostQuoted.isNotEmpty)
                                    row(
                                      context.tr('app.stats.most_quoted_work'),
                                      '${s.mostQuoted} (${countText(s.mostQuotedCount)})',
                                    ),
                                ],
                              ),
                            ),
                          ],
                          if (s.topTags.isNotEmpty) ...[
                            _Head(context.tr('stats.top-tags.title')),
                            SurfaceCard(
                              child: Column(
                                children: [
                                  for (final t in s.topTags)
                                    InkWell(
                                      onTap: _canOpen
                                          ? () => _openQuery(
                                              '#${t.name}',
                                              tag: t.name,
                                            )
                                          : null,
                                      child: row(
                                        '#${t.name}',
                                        countText(t.count),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Head extends StatelessWidget {
  const _Head(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 20, 12, 8),
      child: Text(
        label,
        style: theme.textTheme.labelMedium?.copyWith(
          color: theme.colorScheme.primary,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _Titled extends StatelessWidget {
  const _Titled({required this.title, required this.child, this.trailing});

  final String title;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SurfaceCard(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // the title at one end and what goes with it at the other, on a line of its own where they do not both fit:
            // beside each other, a long one left the title a column one letter wide
            SizedBox(
              width: double.infinity,
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 8,
                children: [
                  Text(
                    title,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  ?trailing,
                ],
              ),
            ),
            const SizedBox(height: 12),
            child,
          ],
        ),
      ),
    );
  }
}

// ---- activity calendar ------------------------------------------------------------------------------------

/// [children] two to a row with 10 dp between, the two of a row the same height, each row as tall as the taller needs.
/// With [minTile], a wider screen takes as many to a row as are that wide. A tile whose longest word does not fit its
/// share of the row takes a wider one, up to the whole row. An odd one out takes the whole last row: half a row left
/// empty beside it read as a tile that had failed to load (F-063).
/// With [level], the rows that hold two or more tiles are all as tall as the tallest of them. A tile alone on its row,
/// the whole card wide, keeps the height its words need: stretching it would only draw an empty block.
class _Tiles extends MultiChildRenderObjectWidget {
  const _Tiles({this.minTile, this.level = false, required super.children});

  final double? minTile;
  final bool level;

  @override
  _RenderTiles createRenderObject(BuildContext context) =>
      _RenderTiles(minTile, level);

  @override
  void updateRenderObject(BuildContext context, _RenderTiles renderObject) =>
      renderObject
        ..minTile = minTile
        ..level = level;
}

class _TileData extends ContainerBoxParentData<RenderBox> {}

class _RenderTiles extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _TileData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _TileData> {
  _RenderTiles(this._minTile, this._level);

  static const gap = 10.0;

  double? _minTile;
  set minTile(double? v) {
    if (v == _minTile) return;
    _minTile = v;
    markNeedsLayout();
  }

  bool _level;
  set level(bool v) {
    if (v == _level) return;
    _level = v;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _TileData) child.parentData = _TileData();
  }

  @override
  void performLayout() {
    final width = constraints.maxWidth;
    final most = _minTile == null
        ? 2
        : math.max(2, (width + gap) ~/ (_minTile! + gap));
    double share(int n) => (width - gap * (n - 1)) / n;
    final tiles = getChildrenAsList();
    // every tile is asked, even one that has the row to itself: a render object that has been asked its narrowest tells
    // its parent when that may have changed, so figures that arrive later are measured again
    final narrowest = [
      for (final c in tiles) c.getMinIntrinsicWidth(double.infinity),
    ];
    // first which tiles share a row and how tall each row's words are, then the rows are drawn
    final rows = <({List<RenderBox> tiles, double width, double tallest})>[];
    var i = 0;
    while (i < tiles.length) {
      var n = math.min(most, tiles.length - i);
      while (n > 1 && narrowest.sublist(i, i + n).any((w) => w > share(n))) {
        n--;
      }
      final row = tiles.sublist(i, i + n);
      final w = share(n);
      var tallest = 0.0;
      for (final c in row) {
        c.layout(BoxConstraints.tightFor(width: w), parentUsesSize: true);
        tallest = math.max(tallest, c.size.height);
      }
      rows.add((tiles: row, width: w, tallest: tallest));
      i += n;
    }
    final common = !_level
        ? 0.0
        : rows
              .where((r) => r.tiles.length > 1)
              .fold(0.0, (double a, r) => math.max(a, r.tallest));
    var y = 0.0;
    for (var at = 0; at < rows.length; at++) {
      final r = rows[at];
      final height = r.tiles.length > 1
          ? math.max(r.tallest, common)
          : r.tallest;
      if (at > 0) y += gap;
      for (var k = 0; k < r.tiles.length; k++) {
        r.tiles[k].layout(
          BoxConstraints.tightFor(width: r.width, height: height),
        );
        (r.tiles[k].parentData! as _TileData).offset = Offset(
          k * (r.width + gap),
          y,
        );
      }
      y += height;
    }
    size = constraints.constrain(Size(width, y));
  }

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}

/// How wide [text] is drawn here in [style]: on one [line], and its longest [word], which is as narrow as it can be
/// set without breaking one. A word here ends at a space, or at a break [softBreaks] offers.
({double line, double word}) _measured(
  BuildContext context,
  String text,
  TextStyle? style,
) {
  final painter = TextPainter(
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
  );
  final drawn = DefaultTextStyle.of(context).style.merge(style);
  double width(String s) {
    painter.text = TextSpan(text: s, style: drawn);
    painter.layout();
    return painter.width;
  }

  final wide = (
    line: width(text),
    word: text.split(RegExp(r'[\s\u200B]+')).map(width).fold(0.0, math.max),
  );
  painter.dispose();
  return wide;
}

/// How many lines [text] takes in [style] when set [width] wide.
int _lines(BuildContext context, String text, TextStyle? style, double width) {
  final painter = TextPainter(
    text: TextSpan(
      text: text,
      style: DefaultTextStyle.of(context).style.merge(style),
    ),
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
  )..layout(maxWidth: math.max(width, 1));
  final lines = painter.computeLineMetrics().length;
  painter.dispose();
  return lines;
}

enum _Stream { saves, quiz, practice }

class _Activity extends StatefulWidget {
  const _Activity({required this.stats});
  final LibraryStats stats;

  @override
  State<_Activity> createState() => _ActivityState();
}

class _ActivityState extends State<_Activity> {
  _Stream _stream = _Stream.saves;
  DayCount? _day;

  List<DayCount> get _series => switch (_stream) {
    _Stream.saves => widget.stats.saves,
    _Stream.quiz => widget.stats.quiz,
    _Stream.practice => widget.stats.practice,
  };

  /// The token for the line over the chart: `<base>.all` for the whole run, `<base>.day` for one day.
  String get _line => switch (_stream) {
    _Stream.saves => 'app.stats.saved',
    _Stream.quiz => 'app.stats.answered',
    _Stream.practice => 'app.stats.practised',
  };

  @override
  Widget build(BuildContext context) {
    final s = widget.stats;
    final streams = [
      _Stream.saves,
      if (s.quiz.any((d) => d.count > 0)) _Stream.quiz,
      if (s.practice.any((d) => d.count > 0)) _Stream.practice,
    ];
    final total = _series.fold<int>(0, (a, d) => a + d.count);
    final day = _day;
    return _Titled(
      title: context.tr('app.stats.activity'),
      trailing: streams.length < 2
          ? null
          : FittingSegments<_Stream>(
              buttonStyle: const ButtonStyle(
                visualDensity: VisualDensity.compact,
              ),
              values: streams,
              label: (k) => switch (k) {
                _Stream.saves => context.tr('settings.keys.saved.tip'),
                _Stream.quiz => context.tr('stats.activity.quiz.label'),
                _Stream.practice => context.tr('quiz.practice.label'),
              },
              selected: _stream,
              onChanged: (v) => setState(() {
                _stream = v;
                _day = null;
              }),
            ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            day == null
                ? context.tr('$_line.all', {'n': total})
                : context.tr('$_line.day', {
                    'n': day.count,
                    'day': humanDay(DateTime.parse(day.date)),
                  }),
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 12),
          _Calendar(
            data: _series,
            selected: day?.date,
            onDay: (d) => setState(() => _day = d),
          ),
          const SizedBox(height: 8),
          const _CalendarKey(),
        ],
      ),
    );
  }
}

class _Calendar extends StatelessWidget {
  const _Calendar({required this.data, required this.onDay, this.selected});

  final List<DayCount> data;
  final String? selected;
  final ValueChanged<DayCount> onDay;

  static const weeks = 26;
  static const cell = 14.0;
  static const gap = 3.0;

  /// The square's colour at [level], 0 for a day with nothing and 1 to 4 for a quarter of the busiest day each.
  static Color shade(ColorScheme scheme, int level) => level == 0
      ? scheme.surfaceContainerHighest
      : scheme.primary.withValues(alpha: 0.2 + level * 0.2);

  static String _key(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final counts = {for (final d in data) d.date: d.count};
    final peak = counts.values.fold<int>(1, (a, b) => b > a ? b : a);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    // columns are weeks starting on Monday; the last column holds today
    final thisMonday = today.subtract(Duration(days: today.weekday - 1));
    final first = thisMonday.subtract(const Duration(days: 7 * (weeks - 1)));
    Color fill(int n) =>
        shade(scheme, n <= 0 ? 0 : (4 * n / peak).ceil().clamp(1, 4));

    return EdgeFade(
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        reverse: true,
        child: Row(
          children: [
            for (var w = 0; w < weeks; w++)
              Padding(
                padding: const EdgeInsets.only(right: gap),
                child: Column(
                  children: [
                    for (var d = 0; d < 7; d++)
                      Builder(
                        builder: (context) {
                          final day = DateTime(
                            first.year,
                            first.month,
                            first.day + w * 7 + d,
                          );
                          if (day.isAfter(today)) {
                            return const SizedBox(
                              width: cell,
                              height: cell + gap,
                            );
                          }
                          final k = _key(day);
                          final n = counts[k] ?? 0;
                          return Padding(
                            padding: const EdgeInsets.only(bottom: gap),
                            child: Semantics(
                              label: context.tr('app.stats.n_on_k', {
                                'n': n,
                                'k': humanDay(day),
                              }),
                              child: GestureDetector(
                                onTap: () => onDay(DayCount(k, n)),
                                child: Container(
                                  width: cell,
                                  height: cell,
                                  decoration: BoxDecoration(
                                    color: fill(n),
                                    borderRadius: BorderRadius.circular(3),
                                    border: k == selected
                                        ? Border.all(
                                            color: scheme.onSurface,
                                            width: 1.5,
                                          )
                                        : null,
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// What the squares' shades mean, under them: "Less", the five shades, "More". The shades are relative to the
/// busiest day in view, so the key names no numbers (F-063: a heatmap with no legend).
class _CalendarKey extends StatelessWidget {
  const _CalendarKey();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.labelSmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final square = MediaQuery.textScalerOf(context).scale(10);
    return Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        Text(context.tr('app.stats.key_less'), style: style),
        const SizedBox(width: 6),
        for (var level = 0; level <= 4; level++)
          Padding(
            padding: const EdgeInsets.only(right: _Calendar.gap),
            child: Container(
              width: square,
              height: square,
              decoration: BoxDecoration(
                color: _Calendar.shade(theme.colorScheme, level),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
        const SizedBox(width: 3),
        Text(context.tr('app.stats.key_more'), style: style),
      ],
    );
  }
}

// ---- memory ----------------------------------------------------------------------------------------------

String _halfLife(double days) => days < 1
    ? tx('app.stats.half_life_hours', {'x': (days * 24).round()})
    : tx('app.stats.half_life_days', {
        'x': days.toStringAsFixed(days < 10 ? 1 : 0),
      });

class _Memory extends StatelessWidget {
  const _Memory({required this.recall});
  final Recall recall;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    Widget tile(
      String label,
      Object value,
      Color dot, [
      String? sub,
    ]) => Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(14),
        boxShadow: Elevation.boxShadowsOf(context),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value is int ? countText(value) : '$value',
            style: theme.textTheme.headlineSmall,
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Container(
                width: 9,
                height: 9,
                decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
              ),
              const SizedBox(width: 6),
              Expanded(child: Text(label, style: theme.textTheme.labelMedium)),
            ],
          ),
          if (sub != null)
            Text(
              sub,
              style: theme.textTheme.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
        ],
      ),
    );
    return _Titled(
      title: context.tr('stats.memory.title'),
      trailing: Text(
        context.tr('app.stats.reviewed_of_total_in_rotation', {
          'reviewed': recall.reviewed,
          'total': recall.total,
        }),
        style: theme.textTheme.labelMedium?.copyWith(
          color: scheme.onSurfaceVariant,
        ),
      ),
      child: _Tiles(
        minTile: 150,
        children: [
          tile(
            context.tr('common.status.remembered.label'),
            recall.remembered,
            _green,
          ),
          tile(
            context.tr('common.status.forgetting.label'),
            recall.forgetting,
            _amber,
          ),
          tile(
            context.tr('common.status.probably-forgotten.label'),
            recall.probablyForgotten,
            _red,
          ),
          tile(
            context.tr('common.status.unseen.label'),
            recall.unseen,
            scheme.outline,
          ),
          if (recall.reviewed > 0)
            tile(
              context.tr('app.stats.average_half_life'),
              _halfLife(recall.avgHalfLife),
              scheme.primary,
            ),
          if (recall.longestStreak > 0)
            tile(
              context.tr('app.stats.longest_streak'),
              trn('app.stats.n_days', recall.longestStreak),
              scheme.primary,
              trn('app.stats.n_days_now', recall.streak),
            ),
        ],
      ),
    );
  }
}

// ---- superlatives ----------------------------------------------------------------------------------------

class _Superlatives extends StatelessWidget {
  const _Superlatives({required this.stats, this.onOpen});
  final LibraryStats stats;
  final ValueChanged<String>? onOpen;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => _card(context, box.maxWidth - 32),
  );

  Widget _card(BuildContext context, double room) {
    final s = stats;
    final people = s.breakdown['people'];
    final top = people == null || people.top.isEmpty ? null : people.top.first;
    final tiles = <Widget>[
      if (s.mostAnnotated != null)
        _SuperTile(
          room: room,
          label: context.tr('app.stats.most_annotated'),
          title: s.mostAnnotated!.title,
          detail: countWords('quote', s.mostAnnotated!.count),
          cover: s.mostAnnotated!.cover,
          onOpen: onOpen,
        ),
      if (s.mostQuotedWork != null)
        _SuperTile(
          room: room,
          label: context.tr('app.stats.most_quoted_work'),
          title: s.mostQuotedWork!.title,
          detail: countWords('quote', s.mostQuotedWork!.count),
          cover: s.mostQuotedWork!.cover,
          onOpen: onOpen,
        ),
      if (top != null)
        _SuperTile(
          room: room,
          label: context.tr('stats.super.most-quoted-person.label'),
          title: top.name,
          detail: countWords('quote', top.quotes),
          face: true,
          onOpen: onOpen,
        ),
      if (s.favouritePerson != null)
        _SuperTile(
          room: room,
          label: context.tr('stats.super.most-favourited-person.label'),
          title: s.favouritePerson!.title,
          detail: countWords('favourite', s.favouritePerson!.count),
          face: true,
          onOpen: onOpen,
        ),
      if (people?.mostRemembered != null)
        _SuperTile(
          room: room,
          label: context.tr('stats.super.best-remembered.label'),
          title: people!.mostRemembered!.name,
          detail: context.tr('app.stats.n_of_total', {
            'n': people.mostRemembered!.remembered,
            'total': people.mostRemembered!.quotes,
          }),
          face: true,
          onOpen: onOpen,
        ),
      if (people?.mostForgotten != null)
        _SuperTile(
          room: room,
          label: context.tr('stats.super.most-forgotten.label'),
          title: people!.mostForgotten!.name,
          detail: context.tr('app.stats.n_of_total', {
            'n': people.mostForgotten!.probablyForgotten,
            'total': people.mostForgotten!.quotes,
          }),
          face: true,
          onOpen: onOpen,
        ),
      if (s.busiestMonth.isNotEmpty)
        _SuperTile(
          room: room,
          label: context.tr('stats.super.busiest-month.label'),
          title: humanPartialDate(s.busiestMonth),
          detail: context.tr('app.stats.n_saved', {'n': s.busiestMonthCount}),
        ),
    ];
    if (tiles.isEmpty) return const SizedBox.shrink();
    return _Titled(
      title: context.tr('bin.kind.annotation.plural'),
      // the cards that stand in pairs are one height (A-099)
      child: _Tiles(level: true, children: tiles),
    );
  }
}

Work _coverOnly(String cover) => Work(
  id: 0,
  kind: WorkKind.book,
  title: '',
  creator: '',
  year: null,
  language: '',
  createdAt: DateTime.utc(2000),
  updatedAt: DateTime.utc(2000),
  cover: cover,
);

class _SuperTile extends StatelessWidget {
  const _SuperTile({
    required this.label,
    required this.title,
    required this.detail,
    required this.room,
    this.cover = '',
    this.face = false,
    this.onOpen,
  });

  /// How wide a whole row of tiles is.
  final double room;

  final String label, title, detail, cover;
  final bool face;
  final ValueChanged<String>? onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final art = face
        ? PersonFace.any(
            anyName: title,
            radius: 20,
            fallback: _Initial(title, 20),
          )
        : cover.isNotEmpty
        ? WorkCover(
            work: _coverOnly(cover),
            width: 40,
            height: 56,
            fallback: const SizedBox(width: 40, height: 56),
          )
        : null;
    final words = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: scheme.primary,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 2),
        Text(title, style: theme.textTheme.titleSmall),
        Text(
          detail,
          style: theme.textTheme.labelSmall?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
      ],
    );
    // beside the picture a name has the row less the picture, its gap and the tile's padding. The picture goes above
    // where a word of the name would not fit there, and where the name would run past three lines in a tile that
    // shares its row, which is the tile it gets whenever its longest word fits in half: a long name was set a word
    // to a line there, nine lines tall, and stretched the row
    const beside = 24 + 40 + 10;
    final half = (room - _RenderTiles.gap) / 2;
    final artAbove =
        art != null &&
        (_measured(context, title, theme.textTheme.titleSmall).word >
                room - beside ||
            _lines(context, title, theme.textTheme.titleSmall, half - beside) >
                3);
    return Material(
      elevation: Elevation.of(context),
      shadowColor: Elevation.shadowOf(context),
      color: scheme.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onOpen == null ? null : () => onOpen!(title),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Flex(
            direction: artAbove ? Axis.vertical : Axis.horizontal,
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: artAbove
                ? CrossAxisAlignment.start
                : CrossAxisAlignment.center,
            children: [
              if (art != null) ...[art, const SizedBox(width: 10, height: 8)],
              if (artAbove) words else Expanded(child: words),
            ],
          ),
        ),
      ),
    );
  }
}

class _Initial extends StatelessWidget {
  const _Initial(this.name, this.radius);
  final String name;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final t = name.trim();
    return CircleAvatar(
      radius: radius,
      backgroundColor: scheme.primaryContainer,
      child: Text(
        t.isEmpty ? '?' : t.characters.first.toUpperCase(),
        style: TextStyle(color: scheme.onPrimaryContainer),
      ),
    );
  }
}

// ---- timeline --------------------------------------------------------------------------------------------

class _Timeline extends StatelessWidget {
  const _Timeline({required this.years});
  final List<YearCount> years;

  static const _column = 38.0, _gap = 6.0, _widest = 56.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final sorted = [...years]..sort((a, b) => a.year.compareTo(b.year));
    final span = sorted.last.year - sorted.first.year;
    // a long timeline is read by the decade, a short one by the year
    final size = span > 40 ? 10 : 1;
    // A decade is counted by the figure as it is read, before the common era as after it: 375 BCE is in the 370s BCE.
    // The key keeps them in order and keeps the first decade BCE apart from the first CE: -(decade) - 1 before it.
    int keyOf(int y) {
      if (size == 1) return y;
      final decade = y.abs() - y.abs() % size;
      return y < 0 ? -decade - 1 : decade;
    }

    final buckets = <int, (int, int)>{};
    for (final y in sorted) {
      final k = keyOf(y.year);
      final b = buckets[k] ?? (0, 0);
      buckets[k] = (b.$1 + y.works, b.$2 + y.quotes);
    }
    final keys = buckets.keys.toList()..sort();
    final peak = buckets.values.fold<int>(1, (a, b) => b.$2 > a ? b.$2 : a);
    String name(int k) {
      if (size == 1) return yearText(k);
      final bce = k < 0;
      final decade = bce ? -k - 1 : k;
      // there is no "0s": the first decade is said by its years
      if (decade == 0) {
        return bce ? context.tr('app.year.bce', {'year': '1–9'}) : '1–9';
      }
      return context.tr(
        bce ? 'common.year.decade.bce.label' : 'common.year.decade.label',
        {'year': decade},
      );
    }

    Widget column(int k, double width) => Tooltip(
      message: context.tr('app.stats.x_x2_quotes_from_x3_works', {
        'x': name(k),
        'x2': countText(buckets[k]!.$2),
        'x3': countText(buckets[k]!.$1),
      }),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(countText(buckets[k]!.$2), style: theme.textTheme.labelSmall),
          const SizedBox(height: 2),
          // nothing quoted draws no bar, so a none is not read as a few
          if (buckets[k]!.$2 > 0)
            Container(
              width: width,
              height: 8 + 80 * buckets[k]!.$2 / peak,
              decoration: BoxDecoration(
                color: scheme.primary,
                borderRadius: BorderRadius.circular(5),
              ),
            ),
          const SizedBox(height: 4),
          Text(
            name(k),
            textAlign: TextAlign.center,
            style: theme.textTheme.labelSmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
    return _Titled(
      title: context.tr('stats.timeline.title'),
      trailing: Text(
        context.tr('app.stats.year_the_works_came_out'),
        style: theme.textTheme.labelSmall?.copyWith(
          color: scheme.onSurfaceVariant,
        ),
      ),
      // as tall as its figures and years need at this text size. Columns that fit share the card's width; more than
      // fit are each as wide as their own words and scroll
      child: LayoutBuilder(
        builder: (context, box) {
          final style = theme.textTheme.labelSmall;
          var widest = _column;
          for (final k in keys) {
            widest = math.max(
              widest,
              math.max(
                _measured(context, name(k), style).line,
                _measured(context, countText(buckets[k]!.$2), style).line,
              ),
            );
          }
          if (keys.length * widest + (keys.length - 1) * _gap <= box.maxWidth) {
            final each =
                (box.maxWidth - (keys.length - 1) * _gap) / keys.length;
            return Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              spacing: _gap,
              children: [
                for (final k in keys)
                  Expanded(child: column(k, math.min(each, _widest))),
              ],
            );
          }
          return EdgeFade(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (final k in keys)
                    Padding(
                      padding: const EdgeInsets.only(right: _gap),
                      child: column(k, _column),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

// ---- breakdown -------------------------------------------------------------------------------------------

final _kinds = <(String, bool, bool)>[
  // key (its label is _kindLabel(key)), spans several works, a work (cover) rather than a person
  ('authors', true, false),
  ('books', false, true),
  ('series', true, false),
  ('films', false, true),
  ('shows', false, true),
  // games and their studios, which newer servers (after 3.23.3) no longer count among films and directors
  ('games', false, true),
  ('directors', true, false),
  ('studios', true, false),
  ('actors', true, false),
  ('characters', true, false),
  ('speakers', true, false),
  ('people', true, false),
];

/// The words for a kind. The server's files have none under `stats.breakdown` for games and studios, so theirs are
/// the ones the rest of the app says.
String _kindLabel(String kind) => switch (kind) {
  'games' => 'movies.filters.media.game.label',
  'studios' => 'metadata.people.kind.studio.label',
  _ => 'stats.breakdown.$kind.label',
};

/// The word a count of one [kind] reads with; "series" is the same word for one.
String _oneOf(String kind) => switch (kind) {
  'series' => _kindLabel(kind),
  'people' => 'unit.person.one',
  _ => 'unit.${kind.substring(0, kind.length - 1)}.one',
};

class _BreakdownCard extends StatefulWidget {
  const _BreakdownCard({required this.breakdown, this.onOpen});
  final Map<String, Breakdown> breakdown;
  final ValueChanged<String>? onOpen;

  @override
  State<_BreakdownCard> createState() => _BreakdownCardState();
}

class _BreakdownCardState extends State<_BreakdownCard> {
  String? _kind;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final have = [
      for (final k in _kinds)
        if ((widget.breakdown[k.$1]?.top ?? const []).isNotEmpty) k,
    ];
    if (have.isEmpty) return const SizedBox.shrink();
    final current = have.firstWhere(
      (k) => k.$1 == _kind,
      orElse: () => have.first,
    );
    final b = widget.breakdown[current.$1]!;
    final peak = b.top.fold<int>(1, (a, t) => t.quotes > a ? t.quotes : a);
    return _Titled(
      title: context.tr('app.stats.breakdown'),
      trailing: Text(
        context.tr('app.stats.count_to_lower_case', {
          'count': b.count,
          'to_lower_case': context
              .tr(b.count == 1 ? _oneOf(current.$1) : _kindLabel(current.$1))
              .toLowerCase(),
        }),
        style: theme.textTheme.labelMedium?.copyWith(
          color: scheme.onSurfaceVariant,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          EdgeFade(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final k in have)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: AppChip.choice(
                        label: Text(context.tr(_kindLabel(k.$1))),
                        selected: k == current,
                        onSelected: (_) => setState(() => _kind = k.$1),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          for (var i = 0; i < b.top.length; i++)
            _BreakdownRow(
              rank: i + 1,
              tally: b.top[i],
              peak: peak,
              spansWorks: current.$2,
              isWork: current.$3,
              onOpen: widget.onOpen,
            ),
        ],
      ),
    );
  }
}

class _BreakdownRow extends StatelessWidget {
  const _BreakdownRow({
    required this.rank,
    required this.tally,
    required this.peak,
    required this.spansWorks,
    required this.isWork,
    this.onOpen,
  });

  final int rank, peak;
  final Tally tally;
  final bool spansWorks, isWork;
  final ValueChanged<String>? onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final t = tally;
    final art = isWork
        ? WorkCover(
            work: _coverOnly(t.cover),
            width: 28,
            height: 40,
            fallback: const SizedBox(width: 28, height: 40),
          )
        : PersonFace.any(
            anyName: t.name,
            radius: 18,
            fallback: _Initial(t.name, 18),
          );
    final recalled =
        t.remembered + t.forgetting + t.probablyForgotten + t.unseen;
    Widget seg(int n, Color c) => n <= 0
        ? const SizedBox.shrink()
        : Expanded(
            flex: n,
            child: Container(color: c),
          );
    final rankStyle = theme.textTheme.labelMedium?.copyWith(
      color: scheme.onSurfaceVariant,
    );
    final quotes = countWords('quote', t.quotes);
    final works = spansWorks && t.works > 0
        ? countWords('work', t.works)
        : null;
    final worksStyle = theme.textTheme.labelSmall?.copyWith(
      color: scheme.onSurfaceVariant,
    );
    final counts = [
      Text(quotes, style: theme.textTheme.labelMedium),
      if (works != null) Text(works, style: worksStyle),
    ];
    final scaler = MediaQuery.textScalerOf(context);
    final rankWidth = scaler.scale(22);
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onOpen == null ? null : () => onOpen!(t.name),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: LayoutBuilder(
          builder: (context, box) {
            // The counts stand at the end of the row while the name beside them keeps room to be read; at large text
            // or with large counts they go under the bar instead.
            final countsWidth = math.max(
              _measured(context, quotes, theme.textTheme.labelMedium).line,
              works == null ? 0.0 : _measured(context, works, worksStyle).line,
            );
            final name = _measured(context, t.name, theme.textTheme.titleSmall);
            final beside =
                box.maxWidth -
                    rankWidth -
                    (isWork ? 28 : 36) -
                    20 -
                    countsWidth >=
                math.max(
                  math.max(name.word, _minBar),
                  math.min(name.line, scaler.scale(120)),
                );
            return Row(
              children: [
                SizedBox(
                  width: rankWidth,
                  child: Text(
                    context.tr('app.stats.rank', {'rank': rank}),
                    style: rankStyle,
                  ),
                ),
                art,
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(t.name, style: theme.textTheme.titleSmall),
                      const SizedBox(height: 4),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(3),
                        child: SizedBox(
                          height: 6,
                          child: Row(
                            children: [
                              Expanded(
                                flex: t.quotes,
                                child: recalled == 0
                                    ? Container(color: scheme.primary)
                                    : Row(
                                        children: [
                                          seg(t.remembered, _green),
                                          seg(t.forgetting, _amber),
                                          seg(t.probablyForgotten, _red),
                                          seg(t.unseen, scheme.outlineVariant),
                                        ],
                                      ),
                              ),
                              Expanded(
                                flex: (peak - t.quotes).clamp(0, peak),
                                child: Container(
                                  color: scheme.surfaceContainerHighest,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (!beside) Wrap(spacing: 8, children: counts),
                    ],
                  ),
                ),
                if (beside) ...[
                  const SizedBox(width: 10),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: counts,
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

// ---- colours ---------------------------------------------------------------------------------------------

class _Colours extends StatelessWidget {
  const _Colours({required this.colours});
  final Map<String, int> colours;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final peak = colours.values.fold<int>(1, (a, b) => b > a ? b : a);
    final total = colours.values.fold<int>(0, (a, b) => a + b);
    return _Titled(
      title: context.tr('metadata.categories.colours.title'),
      trailing: Text(
        context.tr('app.stats.total_marked', {'total': total}),
        style: theme.textTheme.labelMedium?.copyWith(
          color: scheme.onSurfaceVariant,
        ),
      ),
      child: LayoutBuilder(
        builder: (context, box) {
          final style = theme.textTheme.labelLarge;
          // what the reader calls the colour, as everywhere else
          String name(String c) => quoteColourName(c);
          String figure(String c) => countText(colours[c] ?? 0);
          double widest(Iterable<String> words) => words
              .map((w) => _measured(context, w, style).line)
              .fold(0.0, math.max);
          // One line each while that leaves the bars room to be compared; at large text or with large counts the
          // bar goes under its name and count.
          final inLine =
              box.maxWidth -
                  22 -
                  widest(quoteColors.map(name)) -
                  24 -
                  widest(quoteColors.map(figure)) >=
              _minBar;
          Widget dot(String c) => Container(
            width: 12,
            height: 12,
            margin: const EdgeInsets.only(right: 10),
            decoration: BoxDecoration(
              color: quoteColour(c),
              shape: BoxShape.circle,
            ),
          );
          Widget bar(String c) => ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: (colours[c] ?? 0) / peak,
              minHeight: 8,
              color: quoteColour(c),
              backgroundColor: scheme.surfaceContainerHighest,
            ),
          );
          Widget count(String c) =>
              Text(figure(c), textAlign: TextAlign.end, style: style);
          if (!inLine) {
            return Column(
              children: [
                for (final c in quoteColors)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            dot(c),
                            Expanded(child: Text(name(c), style: style)),
                            count(c),
                          ],
                        ),
                        const SizedBox(height: 4),
                        bar(c),
                      ],
                    ),
                  ),
              ],
            );
          }
          // the names and counts are as wide as the widest of each; the bars take what is left
          return Table(
            columnWidths: const {2: FlexColumnWidth()},
            defaultColumnWidth: const IntrinsicColumnWidth(),
            defaultVerticalAlignment: TableCellVerticalAlignment.middle,
            children: [
              for (final c in quoteColors)
                TableRow(
                  children: [
                    dot(c),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(0, 4, 12, 4),
                      child: Text(name(c), style: style),
                    ),
                    bar(c),
                    Padding(
                      padding: const EdgeInsets.only(left: 12),
                      child: count(c),
                    ),
                  ],
                ),
            ],
          );
        },
      ),
    );
  }
}
