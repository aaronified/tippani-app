import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../text/text_direction.dart' show listComma;
import '../theme/icon_sizes.dart';
import '../theme/tabler.dart';
import '../widgets/date_field.dart';
import 'inline_edit.dart';

/// A typed field with nothing in it. One with a reason on it (Grimmory's dot) has something to say, empty or not.
bool emptyText(Widget row) => switch (row) {
  InlineText(:final value, :final limitedWhy) ||
  InlineDate(
    :final value,
    :final limitedWhy,
  ) => value.trim().isEmpty && limitedWhy == null,
  _ => false,
};

/// Holds the empty rows of a details card behind one "Show empty fields" row, where there are more than two of them
/// (ADR-0131): one or two are not worth a press; more are a column of "not said" with nothing in it. A work's page, a
/// person's and a character's fold alike. One per page, kept in its state.
class EmptyFold {
  bool _show = false;

  /// The rows that have had a value while the page was open: clearing a field does not make it vanish.
  final _kept = <Key>{};

  /// [rows] as the card draws them, each an [InlineText], an [InlineDate] or an [InlineDraft] with a key of its own.
  List<Widget> apply(
    BuildContext context,
    List<Widget> rows, {
    bool Function(Widget row) blank = emptyText,
    required VoidCallback onChanged,
  }) {
    _kept.addAll([
      for (final r in rows)
        if (!blank(r)) r.key!,
    ]);
    final empty = [
      for (final r in rows)
        if (!_kept.contains(r.key)) r,
    ];
    if (empty.length <= 2) return rows;
    return [
      for (final r in rows)
        if (_show || !empty.contains(r)) r,
      _row(
        context,
        [
          for (final r in empty)
            switch (r) {
              InlineText(:final label) => label,
              InlineDate(:final label) => label,
              InlineDraft(:final label) => label,
              _ => '',
            },
        ],
        () {
          _show = !_show;
          onChanged();
        },
      ),
    ];
  }

  /// The last row of the card while several fields are empty: it shows them, and names the ones it is holding.
  Widget _row(BuildContext context, List<String> names, VoidCallback onTap) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return InkWell(
      key: const ValueKey('empty-fields'),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.tr(
                      _show
                          ? 'app.work_page.hide_empty_fields'
                          : 'app.work_page.show_empty_fields',
                    ),
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: scheme.primary,
                    ),
                  ),
                  if (!_show)
                    Text(
                      names.join(listComma(names)),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ),
            // as wide as a pencil, so the chevron stands in the pencils' column
            SizedBox(
              width: 40,
              child: Icon(
                _show ? Ti.chevronUp : Ti.chevronDown,
                size: IconSizes.inline,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
