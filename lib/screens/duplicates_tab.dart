import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../library/bulk_ops.dart';
import '../library/dismissed_duplicates.dart';
import '../library/duplicates.dart';
import '../library/library_store.dart';
import '../library/models.dart';
import '../listen/listen_scope.dart';
import '../listen/mirror/edition_store.dart';
import '../theme/danger.dart';
import '../theme/material_surface.dart';
import '../theme/tabler.dart';
import 'admin_widgets.dart' show confirmDialog;
import 'library_widgets.dart';
import '../widgets/toggles.dart';

/// How many groups of duplicate works the phone holds, for the tab's badge.
Future<int> countDuplicates(LibraryStore store, EditionStore? editions) async =>
    (await _groups(store, editions)).length;

Future<List<DuplicateGroup>> _groups(
  LibraryStore store,
  EditionStore? editions,
) async {
  final works = await store.works();
  final eds = <int, List<Edition>>{};
  if (editions != null) {
    for (final w in works) {
      final list = await editions.editionsOf(w.id);
      if (list.isNotEmpty) eds[w.id] = list;
    }
  }
  return findDuplicates(
    works,
    quoteCounts: await store.quoteCounts(),
    editions: eds,
    dismissed: await DismissedDuplicates.load(),
  );
}

/// Works the phone holds twice, whichever way they got here: typed in, from an import, or mirrored from a source.
/// Each group names its works and what each holds; one press merges them into the one chosen.
class DuplicatesTab extends StatefulWidget {
  const DuplicatesTab({super.key, required this.library, this.onChanged});

  final LibraryStore library;
  final VoidCallback? onChanged;

  @override
  State<DuplicatesTab> createState() => _DuplicatesTabState();
}

class _DuplicatesTabState extends State<DuplicatesTab> {
  List<DuplicateGroup>? _list;
  Map<int, int> _quotes = const {};
  Map<int, List<Edition>> _editions = const {};

  /// The survivor the reader chose in a group, by the suggested one's id.
  final _chosen = <int, int>{};

  EditionStore? get _store => ListenScope.of(context)?.editions;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_list == null) _load();
  }

  Future<void> _load() async {
    final groups = await _groups(widget.library, _store);
    final q = await widget.library.quoteCounts();
    final eds = <int, List<Edition>>{};
    for (final g in groups) {
      for (final w in g.works) {
        final list = await _store?.editionsOf(w.id) ?? const <Edition>[];
        if (list.isNotEmpty) eds[w.id] = list;
      }
    }
    if (!mounted) return;
    setState(() {
      _list = groups;
      _quotes = q;
      _editions = eds;
    });
  }

  Future<void> _merge(DuplicateGroup g) async {
    final keepId = _chosen[g.suggested.id] ?? g.suggested.id;
    final keep = g.works.firstWhere((w) => w.id == keepId);
    final others = [
      for (final w in g.works)
        if (w.id != keep.id) w,
    ];
    final sure = await confirmDialog(
      context,
      title: context.tr('app.bulk_bar.merge_into_title', {'title': keep.title}),
      body: context.tr('app.bulk_bar.the_quotes_of_the_others_move'),
      yes: context.tr('staging.move.merge.button.label'),
      danger: true,
    );
    if (!sure || !mounted) return;
    await BulkOps(widget.library, editions: _store).mergeWorks(keep, others);
    widget.onChanged?.call();
    await _load();
  }

  Future<void> _notDuplicates(DuplicateGroup g) async {
    await DismissedDuplicates.add(g.key);
    widget.onChanged?.call();
    await _load();
  }

  String _holds(Work w) {
    final n = _quotes[w.id] ?? 0;
    final kinds = {
      for (final e in _editions[w.id] ?? const <Edition>[])
        switch (e.type) {
          EditionType.audio => context.tr('app.duplicates.audiobook'),
          EditionType.file => context.tr('app.duplicates.file'),
          EditionType.video => context.tr('app.duplicates.video'),
        },
    };
    return [
      workYearKind(context, w),
      countWords('quote', n),
      ...kinds,
    ].join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final list = _list;
    if (list == null) return const Center(child: CircularProgressIndicator());
    if (list.isEmpty) {
      return EmptyState(
        icon: Ti.arrowsJoin,
        title: context.tr('app.duplicates.none'),
        hint: context.tr('app.duplicates.none_hint'),
      );
    }
    return ListView(
      padding: EdgeInsets.only(
        bottom: 32 + MediaQuery.paddingOf(context).bottom,
      ),
      children: [
        for (final g in list)
          SurfaceCard(
            margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.tr('app.duplicates.keep_hint'),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  RadioGroup<int>(
                    groupValue: _chosen[g.suggested.id] ?? g.suggested.id,
                    onChanged: (v) =>
                        setState(() => _chosen[g.suggested.id] = v!),
                    child: Column(
                      children: [
                        for (final w in g.works)
                          AppRadioRow<int>(
                            value: w.id,
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            title: Row(
                              children: [
                                WorkRowCover(work: w),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        w.creator.isEmpty
                                            ? w.title
                                            : '${w.title} · ${w.creator}',
                                      ),
                                      Text(
                                        _holds(w),
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                  CheckCardActions(
                    gap: 4,
                    children: [
                      TextButton(
                        onPressed: () => _notDuplicates(g),
                        child: Text(
                          context.tr('app.duplicates.not_duplicates'),
                        ),
                      ),
                      OutlinedButton(
                        style: dangerOutlinedStyle(context),
                        onPressed: () => _merge(g),
                        child: Text(
                          context.tr('staging.move.merge.button.label'),
                        ),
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
}
