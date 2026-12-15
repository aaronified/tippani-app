import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../library/library_store.dart';
import '../library/models.dart';
import '../library/series_put.dart';
import '../library/work_stacks.dart' show seriesNameOf;
import '../theme/tabler.dart';
import '../tools/work_edit_service.dart';
import '../tools/work_lookup.dart';
import 'work_form_screen.dart';

/// "+" on a series (ADR-0107): one box that searches the library first. A book found there is put in the series by
/// pressing it. When the library has nothing that matches, the same box offers to search online, which opens the add-a-book
/// form on that title with the series already set, so the book is added to the library and the series in one go.
Future<void> offerSeriesAdd(
  BuildContext context, {
  required LibraryStore store,
  required String series,
  WorkLookup? lookup,
}) async {
  final service = WorkEditScope.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final online = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheet) => _SeriesAdd(
      store: store,
      service: service,
      series: series,
      messenger: messenger,
    ),
  );
  if (online == null || !context.mounted) return;
  final next = nextInSeries(await store.works(), series);
  if (!context.mounted) return;
  await Navigator.of(context).push<Work>(
    MaterialPageRoute(
      builder: (_) => WorkFormScreen(
        store: store,
        lookup: lookup,
        initialTitle: online,
        seriesName: series,
        seriesNumber: next,
      ),
    ),
  );
}

class _SeriesAdd extends StatefulWidget {
  const _SeriesAdd({
    required this.store,
    required this.service,
    required this.series,
    required this.messenger,
  });

  final LibraryStore store;
  final WorkEditService? service;
  final String series;
  final ScaffoldMessengerState messenger;

  @override
  State<_SeriesAdd> createState() => _SeriesAddState();
}

class _SeriesAddState extends State<_SeriesAdd> {
  final _box = TextEditingController();
  List<Work> _all = const [];

  @override
  void initState() {
    super.initState();
    _read();
  }

  Future<void> _read() async {
    final all = await widget.store.works();
    if (mounted) setState(() => _all = all);
  }

  @override
  void dispose() {
    _box.dispose();
    super.dispose();
  }

  /// The books the series does not hold that the words match: the title or the maker, in any letter case.
  List<Work> get _hits {
    final q = _box.text.trim().toLowerCase();
    final key = widget.series.toLowerCase();
    return [
      for (final w in _all)
        if (w.kind == WorkKind.book &&
            seriesNameOf(w).toLowerCase() != key &&
            (q.isEmpty ||
                w.title.toLowerCase().contains(q) ||
                w.creator.toLowerCase().contains(q)))
          w,
    ].take(30).toList();
  }

  Future<void> _put(Work w) async {
    final said = context.tr('app.series.added', {
      'title': w.title,
      'series': widget.series,
    });
    try {
      await putInSeries(
        widget.store,
        widget.service,
        w,
        widget.series,
        nextInSeries(_all, widget.series),
      );
      widget.messenger
        ..clearSnackBars()
        ..showSnackBar(SnackBar(content: Text(said)));
    } on Object catch (e) {
      widget.messenger
        ..clearSnackBars()
        ..showSnackBar(SnackBar(content: Text('$e')));
    }
    await _read();
  }

  @override
  Widget build(BuildContext context) {
    final hits = _hits;
    final q = _box.text.trim();
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.75,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(
                context.tr('app.series.add_to', {'series': widget.series}),
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: TextField(
                controller: _box,
                autofocus: true,
                textCapitalization: TextCapitalization.none,
                textInputAction: TextInputAction.search,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: context.tr('app.series.search_hint'),
                  prefixIcon: const Icon(Ti.search),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(28),
                  ),
                ),
              ),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final w in hits)
                    ListTile(
                      key: ValueKey('series-hit-${w.id}'),
                      title: Text(w.title),
                      subtitle: w.creator.isEmpty ? null : Text(w.creator),
                      trailing: const Icon(Ti.plus),
                      onTap: () => _put(w),
                    ),
                  if (q.isNotEmpty && hits.isEmpty)
                    ListTile(
                      key: const ValueKey('series-online'),
                      leading: const Icon(Ti.search),
                      title: Text(
                        context.tr('app.series.search_online', {'q': q}),
                      ),
                      onTap: () => Navigator.of(context).pop(q),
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
