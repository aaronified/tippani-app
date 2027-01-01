import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../../theme/tabler.dart';
import '../dictionaries_screen.dart';
import '../prefs_screens.dart';
import '../prefs_widgets.dart';
import '../reader_choice.dart';
import '../saved_words_screen.dart';
import 'settings_doors.dart';
import 'settings_rows.dart';

/// Settings > Reading & review: which app opens a book, the daily review, the words kept and what stands around a quote.
class ReadingReviewPage extends StatelessWidget {
  const ReadingReviewPage({super.key, required this.doors, this.focus});

  final SettingsDoors doors;
  final String? focus;

  @override
  Widget build(BuildContext context) {
    final h = doors.harness;
    final prefs = h.prefs != null;
    return ListenableBuilder(
      listenable: doors.controller,
      builder: (context, _) {
        final rules = h.contextRules;
        final splitting = Marked(
          'splitting',
          child: SettingsRow(
            icon: Ti.userPlus,
            title: context.tr('app.hub.splitting'),
            subtitle: context.tr('app.hub.splitting_note'),
            onTap: () => SettingsDoors.push(context, const CreditNamesScreen()),
          ),
        );
        return SettingsPage(
          title: context.tr('app.hub.reading'),
          focus: focus,
          children: [
            if (doors.canChooseReader(context))
              Marked(
                'open_in',
                child: ReaderChoice(title: context.tr('app.hub.opening')),
              ),
            if (prefs)
              PrefGroup(
                title: context.tr('app.prefs.daily_review'),
                children: [
                  const Marked('cards', child: CardsADay()),
                  Marked(
                    'asks',
                    child: SettingsRow(
                      icon: Ti.school,
                      title: context.tr('app.hub.asks'),
                      subtitle: context.tr('app.hub.asks_note'),
                      onTap: () => SettingsDoors.push(
                        context,
                        const ReviewPrefsScreen(),
                      ),
                    ),
                  ),
                ],
              ),
            PrefGroup(
              title: context.tr('app.hub.words'),
              children: [
                Marked(
                  'dictionaries',
                  child: SettingsRow(
                    key: const ValueKey('open-dictionaries'),
                    icon: Ti.book,
                    title: context.tr('app.dictionaries.title'),
                    subtitle: context.tr('app.hub.dict_note'),
                    onTap: () =>
                        SettingsDoors.push(context, const DictionariesScreen()),
                  ),
                ),
                Marked(
                  'saved_words',
                  child: SettingsRow(
                    key: const ValueKey('open-saved-words'),
                    icon: Ti.star,
                    title: context.tr('app.saved_words.title'),
                    subtitle: context.tr('app.hub.saved_note'),
                    onTap: () =>
                        SettingsDoors.push(context, const SavedWordsScreen()),
                  ),
                ),
              ],
            ),
            if (prefs && rules != null && doors.controller.paired)
              ContextRuleSettings(rules: rules, more: [splitting])
            else if (prefs)
              PrefGroup(
                title: context.tr('app.hub.around'),
                children: [splitting],
              ),
          ],
        );
      },
    );
  }
}
