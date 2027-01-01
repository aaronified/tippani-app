import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../widgets/message_bar.dart';
import '../api/api_client.dart';
import '../app_controller.dart';
import 'log_screen.dart' show ShareText, shareThroughSheet;
import 'server_log.dart';
import '../l10n/l10n.dart';
import '../text/human_date.dart';
import '../theme/tabler.dart';
import '../theme/material_surface.dart';
import '../widgets/bar_search.dart';
import '../widgets/edge_fade_row.dart';
import '../widgets/app_chip.dart';
import '../widgets/problem_note.dart';
import '../screens/library_widgets.dart';

// a getter, so the words follow a change of language
List<(String, Duration)> get _windows => [
  (tx('settings.logs.range.hour.label'), Duration(hours: 1)),
  (tx('settings.logs.range.day.label'), Duration(days: 1)),
  (tx('settings.logs.range.week.label'), Duration(days: 7)),
  (tx('settings.logs.range.month.label'), Duration(days: 30)),
];

/// A level's name as the server's own web page writes it.
String _levelName(String level) => switch (level) {
  'error' => tx('settings.logs.level.error.label'),
  'warn' => tx('settings.logs.level.warn.label'),
  'info' => tx('settings.logs.level.info.label'),
  'request' => tx('settings.logs.level.request.label'),
  'asset' => tx('settings.logs.level.asset.label'),
  'trace' => tx('settings.logs.level.trace.label'),
  _ => level,
};

/// A line's clock time, on this phone's clock. The day is written once, above its lines.
String _clock(DateTime t) =>
    [t.hour, t.minute, t.second].map((n) => '$n'.padLeft(2, '0')).join(':');

/// The Tippani SERVER's log, for an admin. It is not the app's log (that is this phone's own record, and
/// sits under App log): these are lines the server printed, one per request and one per event, kept there
/// for thirty days. It never goes into the app's log, and the app's lines never appear here.
class ServerLogScreen extends StatefulWidget {
  const ServerLogScreen({
    super.key,
    required this.controller,
    this.share = shareThroughSheet,
  });

  final AppController controller;
  final ShareText share;

  @override
  State<ServerLogScreen> createState() => _ServerLogScreenState();
}

class _ServerLogScreenState extends State<ServerLogScreen> {
  ServerLogFilter _filter = const ServerLogFilter();
  final _query = TextEditingController();
  final _lines = <ServerLogLine>[];
  bool _more = false;
  bool _loading = false;
  int? _from;
  int? _upto;
  String? _problem;

  @override
  void initState() {
    super.initState();
    _load(reset: true);
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  Future<void> _load({required bool reset}) async {
    setState(() {
      _loading = true;
      _problem = null;
      if (reset) {
        _lines.clear();
        _from = null;
        _upto = null;
      }
    });
    try {
      final page = await widget.controller.withClient(
        (c) => fetchServerLog(
          c,
          _filter,
          before: reset || _lines.isEmpty ? null : _lines.last.id,
          from: reset ? null : _from,
          upto: reset ? null : _upto,
        ),
      );
      if (!mounted) return;
      setState(() {
        _loading = false;
        if (page == null) {
          _problem = context.tr('app.server_log.this_phone_is_not_paired_with');
          return;
        }
        _lines.addAll(page.lines);
        _more = page.more;
        _from = page.from;
        _upto = page.upto;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _problem = switch (e.failure) {
          ApiFailure.forbidden => context.tr('app.server_log.admins_only'),
          ApiFailure.unauthorised => context.tr(
            'app.board_service.the_server_no_longer_accepts_this',
          ),
          ApiFailure.network || ApiFailure.timeout => context.tr(
            'app.server_log.could_not_reach_the_server',
          ),
          _ => context.tr('app.server_log.could_not_give', {
            // with nothing said by the server, its status number: the app's own name for the failure means
            // nothing to a reader
            'why': e.detail.isEmpty ? 'HTTP ${e.status}' : e.detail,
          }),
        };
      });
    }
  }

  void _apply(ServerLogFilter next) {
    _filter = next;
    _load(reset: true);
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: serverLogText(_lines)));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(context.tr('app.server_log.server_log_copied'))),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: ShellAppBar(
        title: Text(context.tr('app.server_log.server_log')),
        actions: [
          IconButton(
            tooltip: context.tr('app.server_log.refresh'),
            icon: const Icon(Ti.refresh),
            onPressed: _loading ? null : () => _load(reset: true),
          ),
          IconButton(
            tooltip: context.tr('common.action.copy.label'),
            icon: const Icon(Ti.copy),
            onPressed: _lines.isEmpty ? null : _copy,
          ),
          IconButton(
            tooltip: context.tr('common.action.share.label'),
            icon: const Icon(Ti.share2),
            onPressed: _lines.isEmpty
                ? null
                : () =>
                      widget.share(serverLogText(_lines), 'Tippani server log'),
          ),
        ],
      ),
      body: AboveTheMessage(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Text(
                context.tr('app.server_log.the_server_s_own_log_not'),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
            // the app's search pill, 16 in as everything above and below it is
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
              child: BarSearch(
                controller: _query,
                hintText: context.tr('app.server_log.search_the_log'),
                onSubmitted: (v) => _apply(_filter.copyWith(query: v)),
                leading: IconButton(
                  tooltip: context.tr('common.help.topbar.search.term'),
                  icon: const Icon(Ti.search),
                  onPressed: () => _apply(_filter.copyWith(query: _query.text)),
                ),
              ),
            ),
            EdgeFade(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 4,
                ),
                child: Row(
                  children: [
                    for (final (label, span) in _windows)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: AppChip.choice(
                          label: Text(label),
                          selected: _filter.since == span,
                          onSelected: (_) =>
                              _apply(_filter.copyWith(since: span)),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            EdgeFade(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    for (final level in serverLogLevels)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: AppChip.filter(
                          label: Text(_levelName(level)),
                          selected: _filter.levels.contains(level),
                          onSelected: (on) {
                            final next = {..._filter.levels};
                            on ? next.add(level) : next.remove(level);
                            // an empty set would ask for "every level" on the server, which is not what an
                            // all-clear row of chips says, so the last one stays on
                            if (next.isNotEmpty) {
                              _apply(_filter.copyWith(levels: next));
                            }
                          },
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const Divider(height: 8),
            if (_problem != null && _lines.isNotEmpty)
              Padding(
                padding: const EdgeInsets.all(16),
                child: ErrorLine(_problem!),
              ),
            Expanded(
              child: _lines.isEmpty && !_loading && _problem != null
                  // no lines and the read failed: the app's problem state, with the way to read again
                  ? SingleChildScrollView(
                      child: ProblemState(
                        cause: _problem!,
                        onRetry: () => _load(reset: true),
                      ),
                    )
                  : _lines.isEmpty && !_loading
                  ? EmptyState(
                      icon: Ti.listSearch,
                      title: context.tr('settings.logs.empty'),
                    )
                  // one selection over the list, so several lines can be picked out together
                  : SelectionArea(
                      child: ListView.builder(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        itemCount: _lines.length + 1,
                        itemBuilder: (context, i) {
                          if (i == _lines.length) {
                            if (_loading) {
                              return const Padding(
                                padding: EdgeInsets.all(12),
                                child: LinearProgressIndicator(),
                              );
                            }
                            if (!_more) return const SizedBox.shrink();
                            return TextButton(
                              onPressed: () => _load(reset: false),
                              child: Text(
                                context.tr('app.server_log.load_older_lines'),
                              ),
                            );
                          }
                          final l = _lines[i];
                          final at = l.time.toLocal();
                          final newDay =
                              i == 0 ||
                              !DateUtils.isSameDay(
                                at,
                                _lines[i - 1].time.toLocal(),
                              );
                          // a warning in a band of its own: the theme's warning colour as words alone is faint
                          final warning = l.level == 'warn';
                          final Widget line = Text(
                            '${_clock(at)} ${l.level}${l.code.isEmpty ? '' : ' ${l.code}'}  ${l.line}',
                            style: TextStyle(
                              fontFamily: 'IBMPlexMono',
                              fontSize: 12,
                              color: warning
                                  ? scheme.onTertiaryContainer
                                  : l.level == 'error'
                                  ? scheme.error
                                  : null,
                            ),
                          );
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (newDay)
                                Padding(
                                  // over the lines' own words, which stand 4 in
                                  padding: const EdgeInsets.fromLTRB(
                                    4,
                                    8,
                                    4,
                                    4,
                                  ),
                                  child: Text(
                                    humanDay(at),
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelLarge,
                                  ),
                                ),
                              Container(
                                margin: const EdgeInsets.symmetric(vertical: 2),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                ),
                                decoration: warning
                                    ? BoxDecoration(
                                        color: scheme.tertiaryContainer,
                                        borderRadius: BorderRadius.circular(4),
                                      )
                                    : null,
                                child: line,
                              ),
                            ],
                          );
                        },
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
