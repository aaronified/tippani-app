import 'package:flutter/material.dart';

import '../koreader/koreader_opener.dart';
import '../l10n/l10n.dart';
import '../tools/koreader_service.dart';

/// "Open books in" KOReader or Readest, at the top of the screen the Settings row opens, because it is the choice the
/// reader comes here to make (ADR-0103). Nothing is drawn where the phone cannot hand a book to another app.
class ReaderChoice extends StatelessWidget {
  const ReaderChoice({super.key});

  @override
  Widget build(BuildContext context) {
    final opener = KoreaderScope.openerOf(context);
    if (opener == null || !opener.supported) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            context.tr('app.reader.choose_title'),
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: 8),
          ValueListenableBuilder(
            valueListenable: opener.reader,
            builder: (context, which, _) => SegmentedButton<EbookReader>(
              key: const ValueKey('reader-choice'),
              showSelectedIcon: false,
              segments: [
                for (final r in EbookReader.values)
                  ButtonSegment(value: r, label: Text(r.name)),
              ],
              selected: {which},
              onSelectionChanged: (v) => opener.choose(v.single),
            ),
          ),
        ],
      ),
    );
  }
}
