import 'package:flutter/material.dart';

import '../l10n/l10n.dart';

/// A year as the reader says it: "400 BCE" for -400, and a plain number for the rest. The server keeps BCE years as
/// negative numbers (-4000 to 3000, no year 0).
String yearText(BuildContext context, int year) =>
    year < 0 ? context.tr('app.year.bce', {'n': -year}) : '$year';

/// A birth or death as a person's page reads it: the server keeps a year before the common era as a negative number,
/// so "-375" reads "375 BCE"; a date or anything else is shown as kept.
String livedYear(BuildContext context, String kept) {
  final bce = RegExp(r'^-(\d+)$').firstMatch(kept.trim());
  return bce == null ? kept : yearText(context, -int.parse(bce.group(1)!));
}

/// A work's year as drawn anywhere it appears: [yearText], and "c. " before it when the reader said it is a guess. The
/// one place that decides how a circa year reads, so the header, a shelf row and the Year row cannot differ.
String workYearText(BuildContext context, int year, {bool circa = false}) {
  final y = yearText(context, year);
  return circa ? context.tr('app.detail.circa_short', {'year': y}) : y;
}

/// What the year dialog hands back: the year (negative for BCE) and whether it is a guess.
typedef YearChoice = ({int year, bool circa});

/// Asks for a year in any era: digits, and CE or BCE beside them (a date picker cannot go before 1000, and a minus sign
/// is not how anyone says 400 BCE), and a Circa switch for a year that is a guess. Returns both, or null when cancelled.
Future<YearChoice?> askYear(
  BuildContext context,
  int? current, {
  bool circa = false,
}) => showDialog<YearChoice>(
  context: context,
  builder: (_) => _YearDialog(current: current, circa: circa),
);

class _YearDialog extends StatefulWidget {
  const _YearDialog({required this.current, required this.circa});

  final int? current;
  final bool circa;

  @override
  State<_YearDialog> createState() => _YearDialogState();
}

// the dialog owns its controller: it is built until the dialog has finished leaving, which is after askYear returns
class _YearDialogState extends State<_YearDialog> {
  late bool _bce = widget.current != null && widget.current! < 0;
  late final _digits = TextEditingController(
    text: widget.current == null ? '' : '${widget.current!.abs()}',
  );
  late bool _circa = widget.circa;

  /// The year typed, in the chosen era, or null while it cannot be one (the server keeps -4000 to 3000, no year 0).
  int? get _year {
    final n = int.tryParse(_digits.text.trim());
    if (n == null || n <= 0 || n > (_bce ? 4000 : 3000)) return null;
    return _bce ? -n : n;
  }

  void _done() {
    final y = _year;
    if (y != null) Navigator.pop(context, (year: y, circa: _circa));
  }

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
          decoration: InputDecoration(
            errorText: _year == null && _digits.text.trim().isNotEmpty
                ? context.tr('app.year.range')
                : null,
            errorMaxLines: 3,
          ),
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) => _done(),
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
        const SizedBox(height: 12),
        // the same switch, the same word, as a quote's date
        FilterChip(
          key: const ValueKey('year-circa'),
          label: Text(context.tr('app.detail.circa')),
          selected: _circa,
          onSelected: (v) => setState(() => _circa = v),
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(context.tr('common.action.cancel.label')),
      ),
      FilledButton(
        onPressed: _year == null ? null : _done,
        child: Text(context.tr('common.action.save.label')),
      ),
    ],
  );
}
