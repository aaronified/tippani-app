import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../theme/tabler.dart';

/// A year as the reader says it: "400 BCE" for -400, and a plain number for the rest. The server keeps BCE years as
/// negative numbers (-4000 to 3000, no year 0).
String yearText(BuildContext context, int year) =>
    year < 0 ? context.tr('app.year.bce', {'n': -year}) : '$year';

/// Asks for a year in any era: digits, and CE or BCE beside them (a date picker cannot go before 1000, and a minus sign
/// is not how anyone says 400 BCE). Returns the year (negative for BCE), or null when cancelled.
Future<int?> askYear(BuildContext context, int? current) => showDialog<int>(
  context: context,
  builder: (_) => _YearDialog(current: current),
);

class _YearDialog extends StatefulWidget {
  const _YearDialog({required this.current});

  final int? current;

  @override
  State<_YearDialog> createState() => _YearDialogState();
}

// the dialog owns its controller: it is built until the dialog has finished leaving, which is after askYear returns
class _YearDialogState extends State<_YearDialog> {
  late bool _bce = widget.current != null && widget.current! < 0;
  late final _digits = TextEditingController(
    text: widget.current == null ? '' : '${widget.current!.abs()}',
  );
  String? _error;

  @override
  void dispose() {
    _digits.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(context.tr('common.field.year.label')),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          key: const ValueKey('year-digits'),
          controller: _digits,
          autofocus: true,
          keyboardType: TextInputType.number,
          textCapitalization: TextCapitalization.none,
          decoration: InputDecoration(errorText: _error),
        ),
        const SizedBox(height: 12),
        Row(
          spacing: 8,
          children: [
            ChoiceChip(
              key: const ValueKey('year-ce'),
              label: Text(context.tr('app.year.ce')),
              selected: !_bce,
              onSelected: (_) => setState(() => _bce = false),
            ),
            ChoiceChip(
              key: const ValueKey('year-bce'),
              label: Text(context.tr('app.year.bce_word')),
              selected: _bce,
              onSelected: (_) => setState(() => _bce = true),
            ),
          ],
        ),
      ],
    ),
    actions: [
      IconButton(
        tooltip: context.tr('app.reader.cancel'),
        icon: const Icon(Ti.x, color: Colors.red),
        onPressed: () => Navigator.pop(context),
      ),
      IconButton(
        tooltip: context.tr('app.reader.save'),
        icon: const Icon(Ti.check),
        onPressed: () {
          final n = int.tryParse(_digits.text.trim());
          if (n == null || n <= 0 || n > (_bce ? 4000 : 3000)) {
            setState(() => _error = context.tr('app.year.range'));
            return;
          }
          Navigator.pop(context, _bce ? -n : n);
        },
      ),
    ],
  );
}
