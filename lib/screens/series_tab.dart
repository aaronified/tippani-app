import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../library/library_store.dart';
import '../library/models.dart';
import '../library/series_suggestions.dart';
import '../theme/material_surface.dart';
import '../theme/tabler.dart';
import '../tools/work_edit_service.dart';
import '../widgets/text_prompt.dart';
import 'library_widgets.dart' show CheckCardActions, WorkRowCover, workYearKind;

/// How many series the phone can suggest, for the tab's badge.
Future<int> countSeriesSuggestions(LibraryStore store) async =>
    (await _find(store)).length;

Future<List<SeriesSuggestion>> _find(LibraryStore store) async =>
    findSeriesSuggestions(
      await store.works(),
      dismissed: await DismissedSeries.load(),
    );

/// Books by one author whose titles open with one name, offered as a series (ADR-0091). Nothing changes until Accept:
/// it puts each book that is not already in the series into it, numbered in order, on the server and on the phone.
class SeriesTab extends StatefulWidget {
  const SeriesTab({super.key, required this.library, this.onChanged});

  final LibraryStore library;
  final VoidCallback? onChanged;

  @override
  State<SeriesTab> createState() => _SeriesTabState();
}

class _SeriesTabState extends State<SeriesTab> {
  List<SeriesSuggestion>? _list;

  /// Books the reader took out of a suggestion, by the suggestion's key.
  final _out = <String, Set<int>>{};
  final _names = <String, String>{};
  String? _error;
  String? _busy;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    List<SeriesSuggestion> l;
    try {
      l = await _find(widget.library);
    } on Object {
      // a library that cannot be read has no suggestions; a spinner that never ends tells the reader nothing
      l = const [];
    }
    if (mounted) setState(() => _list = l);
  }

  Set<int> _removed(SeriesSuggestion s) => _out[s.key] ?? const {};

  Future<void> _accept(SeriesSuggestion s) async {
    final service = WorkEditScope.of(context);
    if (service == null || !service.available) {
      setState(() => _error = context.tr('app.series.needs_server'));
      return;
    }
    final name = _names[s.key] ?? s.name;
    final numbers = s.numbers;
    setState(() {
      _busy = s.key;
      _error = null;
    });
    try {
      for (final w in s.toChange) {
        if (_removed(s).contains(w.id)) continue;
        final n = numbers[w.id] ?? 0;
        await service.setSeries(w, name, n);
        await widget.library.setWorkDetails(
          w.id,
          w.details.copyWith(series: joinSeries(name, n)),
        );
      }
    } on Object catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
    if (!mounted) return;
    setState(() => _busy = null);
    widget.onChanged?.call();
    await _load();
  }

  Future<void> _notSeries(SeriesSuggestion s) async {
    await DismissedSeries.add(s.key);
    widget.onChanged?.call();
    await _load();
  }

  Future<void> _rename(SeriesSuggestion s) async {
    final v = await askText(
      context,
      title: context.tr('app.series.name'),
      action: context.tr('common.action.save.label'),
      initial: _names[s.key] ?? s.name,
      caps: TextCapitalization.words,
    );
    if (v != null && mounted) setState(() => _names[s.key] = v);
  }

  @override
  Widget build(BuildContext context) {
    final list = _list;
    if (list == null) return const Center(child: CircularProgressIndicator());
    if (list.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            context.tr('app.series.none'),
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    final theme = Theme.of(context);
    return ListView(
      padding: EdgeInsets.only(
        bottom: 32 + MediaQuery.paddingOf(context).bottom,
      ),
      children: [
        if (_error != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Text(
              _error!,
              style: TextStyle(color: theme.colorScheme.error),
            ),
          ),
        for (final s in list)
          SurfaceCard(
            key: ValueKey('series-${s.key}'),
            margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 6,
                children: [
                  Text(
                    _names[s.key] ?? s.name,
                    style: theme.textTheme.titleMedium,
                  ),
                  Text(
                    context.tr('app.series.looks_like', {
                      'author': s.author,
                      'n': s.works.length,
                    }),
                    style: theme.textTheme.bodySmall,
                  ),
                  for (final w in s.works)
                    Opacity(
                      opacity: _removed(s).contains(w.id) ? 0.4 : 1,
                      child: Row(
                        children: [
                          SizedBox(
                            width: 28,
                            child: Text(
                              _fmt(s.numbers[w.id]),
                              style: theme.textTheme.labelSmall,
                            ),
                          ),
                          WorkRowCover(work: w),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(w.title),
                                Text(
                                  workYearKind(context, w),
                                  style: theme.textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                          if (!s.already.contains(w.id))
                            IconButton(
                              key: ValueKey('series-drop-${w.id}'),
                              tooltip: context.tr('app.series.leave_out'),
                              icon: Icon(
                                _removed(s).contains(w.id) ? Ti.plus : Ti.x,
                                size: 18,
                              ),
                              onPressed: () => setState(() {
                                final o = _out.putIfAbsent(s.key, () => {});
                                if (!o.add(w.id)) o.remove(w.id);
                              }),
                            ),
                        ],
                      ),
                    ),
                  if (s.already.isNotEmpty)
                    Text(
                      context.tr('app.series.already', {
                        'a': s.already.length,
                        'n': s.works.length,
                      }),
                      style: theme.textTheme.bodySmall,
                    ),
                  // the three answers wrap to a second line rather than run past the card at large text
                  CheckCardActions(
                    gap: 6,
                    children: [
                      TextButton(
                        key: ValueKey('series-no-${s.key}'),
                        onPressed: () => _notSeries(s),
                        child: Text(context.tr('app.series.not_a_series')),
                      ),
                      OutlinedButton(
                        onPressed: () => _rename(s),
                        child: Text(context.tr('app.series.edit')),
                      ),
                      FilledButton(
                        key: ValueKey('series-accept-${s.key}'),
                        onPressed: _busy == null ? () => _accept(s) : null,
                        child: Text(context.tr('app.series.accept')),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  static String _fmt(double? n) => n == null
      ? ''
      : n == n.truncateToDouble()
      ? '${n.toInt()}'
      : '$n';
}
