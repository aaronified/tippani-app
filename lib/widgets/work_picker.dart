/// Choosing one work from the library: a search box and each work with its cover, title, maker and year.
library;

import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../library/models.dart';
import '../library/search_match.dart';
import '../search/search_terms.dart';
import '../screens/library_widgets.dart' show WorkRowCover, workYearKind;
import '../text/text_direction.dart';
import 'app_field.dart';
import 'choosable.dart';
import 'page_foot.dart';

class WorkPicker extends StatefulWidget {
  const WorkPicker({
    super.key,
    required this.works,
    required this.chosen,
    required this.onChosen,
    this.header = const [],
  });

  /// The works on offer, in the order they stand while nothing is typed.
  final List<Work> works;

  /// The chosen work's id, or null.
  final int? chosen;
  final ValueChanged<int> onChosen;

  /// What stands above the search box and scrolls with the list.
  final List<Widget> header;

  @override
  State<WorkPicker> createState() => _WorkPickerState();
}

class _WorkPickerState extends State<WorkPicker> {
  String _query = '';

  /// The works the words match, the closest first, as the library's own search ranks them.
  List<Work> get _shown {
    final terms = searchTerms(_query);
    if (terms.isEmpty) return widget.works;
    final hits = [
      for (final (i, w) in widget.works.indexed)
        if (workScore(w, terms) case final score?) (score, i, w),
    ]..sort((a, b) => a.$1 != b.$1 ? a.$1 - b.$1 : a.$2 - b.$2);
    return [for (final h in hits) h.$3];
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final soft = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final shown = _shown;
    final top = [
      ...widget.header,
      Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: AppSearchField(
          hint: context.tr('common.help.topbar.search.term'),
          onChanged: (v) => setState(() => _query = v),
        ),
      ),
      if (shown.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Text(
            context.tr(
              widget.works.isEmpty
                  ? 'app.attach.no_works'
                  : 'app.attach.no_work',
            ),
            textAlign: TextAlign.center,
            style: soft,
          ),
        ),
    ];
    return RadioGroup<Object>(
      groupValue: widget.chosen,
      onChanged: (v) {
        if (v is int) widget.onChosen(v);
      },
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, PageFoot.air),
        itemCount: top.length + shown.length,
        itemBuilder: (context, i) {
          if (i < top.length) return top[i];
          final w = shown[i - top.length];
          return ChoosableCard(
            key: ValueKey('work-choice-${w.id}'),
            value: w.id,
            chosen: widget.chosen == w.id,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                WorkRowCover(work: w),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      LibraryText(w.title, style: theme.textTheme.titleSmall),
                      if (w.creator.isNotEmpty)
                        LibraryText(
                          w.creator,
                          style: theme.textTheme.bodyMedium,
                        ),
                      Text(workYearKind(context, w), style: soft),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
