import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../screens/dictionaries_screen.dart';
import 'dictionary_service.dart';
import 'lookup_sheet.dart';
import 'saved_words.dart';
import 'wiki_lookup.dart';
import '../widgets/chip_wrap.dart';
import '../widgets/app_chip.dart';

/// The words of [text], each once, in the order they first appear, with the punctuation around them left off.
List<String> lookupWords(String text) {
  final seen = <String>{};
  return [
    for (final m in RegExp(
      r"[\p{L}\p{M}\p{N}][\p{L}\p{M}\p{N}'’-]*",
      unicode: true,
    ).allMatches(text))
      if (seen.add(m.group(0)!.toLowerCase()))
        m.group(0)!.replaceAll(RegExp(r"^['’-]+|['’-]+$"), ''),
  ]..removeWhere((w) => w.isEmpty);
}

/// True where the app has a dictionary to look in (the harness makes one; a bare screen in a test may not).
bool canLookUp() =>
    DictionaryService.instance != null && SavedWords.instance != null;

/// Opens the words of a quote as chips; pressing one shows what it means (ADR-0094, ADR-0097, ADR-0101). The same sheet the
/// reader used, now reached from the quote.
Future<void> showQuoteLookup(
  BuildContext context, {
  required String text,
  required String language,
  int? workId,
  String workTitle = '',
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  builder: (ctx) => FractionallySizedBox(
    heightFactor: 0.78,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
          child: Text(
            ctx.tr('app.quote.look_up_title'),
            style: Theme.of(ctx).textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            child: ChipWrap(
              children: [
                for (final w in lookupWords(text))
                  AppChip.action(
                    label: Text(w),
                    onPressed: () => showModalBottomSheet<void>(
                      context: ctx,
                      isScrollControlled: true,
                      useSafeArea: true,
                      showDragHandle: true,
                      builder: (_) => FractionallySizedBox(
                        heightFactor: 0.78,
                        child: DictionarySheet(
                          word: w,
                          language: language,
                          service: DictionaryService.instance!,
                          saved: SavedWords.instance!,
                          workId: workId,
                          workTitle: workTitle,
                          wiki: WikiLookup.instance,
                          onManage: () => Navigator.of(ctx).push(
                            MaterialPageRoute<void>(
                              builder: (_) => const DictionariesScreen(),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    ),
  ),
);
