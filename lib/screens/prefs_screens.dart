import 'dart:convert';

import 'package:flutter/material.dart';

import '../account/account_service.dart';
import '../account/preferences.dart';
import '../l10n/l10n.dart';
import '../library/models.dart';
import '../theme/app_theme.dart';
import 'prefs_widgets.dart';
import 'settings/settings_rows.dart';
import 'quote_form_screen.dart'
    show builtInColourName, quoteColour, quoteColourName;
import '../theme/tabler.dart';
import '../theme/material_surface.dart';
import '../theme/icon_sizes.dart';
import '../widgets/chip_wrap.dart';
import '../widgets/app_field.dart';
import '../widgets/toggles.dart';
import '../widgets/app_chip.dart';
import '../widgets/dialogs.dart';
import '../widgets/text_prompt.dart';

const _sizes = [75, 100, 125, 150, 175, 200];

/// The line heights and lengths offered, tight to loose and narrow to wide; 0 is the app's own and the full width.
const _leadings = [0, 130, 145, 155, 170, 190];
const _measures = [45, 55, 66, 80, 0];

/// The offered step closest to [value], for one the account holds that is not among them.
int _nearest(List<int> steps, int value) =>
    steps.reduce((a, b) => (a - value).abs() <= (b - value).abs() ? a : b);

String _leadingWords(BuildContext context, int v) => context.tr(switch (v) {
  130 => 'settings.appearance.quote-leading.tight',
  145 => 'settings.appearance.quote-leading.snug',
  155 => 'settings.appearance.quote-leading.normal',
  170 => 'settings.appearance.quote-leading.relaxed',
  190 => 'settings.appearance.quote-leading.loose',
  _ => 'app.prefs.the_app_s_own',
});

String _measureWords(BuildContext context, int v) => context.tr(switch (v) {
  45 => 'app.prefs.length_narrow',
  55 => 'app.prefs.length_medium',
  66 => 'app.prefs.length_wide',
  80 => 'app.prefs.length_wider',
  _ => 'app.prefs.the_full_width',
});

/// The text group of Look & language: the two sizes, a quote set as they leave it, how a quote's lines fall, and the
/// way to the typefaces by language.
class TextSettings extends StatelessWidget {
  const TextSettings({super.key});

  @override
  Widget build(BuildContext context) {
    final p = PrefsScope.of(context);
    final theme = Theme.of(context);
    final faces = p.fontsByLanguage;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PrefGroup(
          title: context.tr('app.hub.text'),
          children: [
            Marked(
              'text_size',
              child: StepTile(
                title: context.tr('settings.appearance.text-size.label'),
                icon: Ti.typography,
                steps: _sizes,
                value: p.sizeUi,
                onChanged: (v) => savePrefs(context, {'sizeUi': v}),
              ),
            ),
            Marked(
              'quote_size',
              child: StepTile(
                title: context.tr('app.prefs.quote_size'),
                icon: Ti.textSize,
                steps: _sizes,
                value: p.sizeDisplay,
                onChanged: (v) => savePrefs(context, {'sizeDisplay': v}),
              ),
            ),
          ],
        ),
        // what the choices above and below do, as they are chosen: between the two, so it is in sight from either
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: SurfaceCard(
            color: theme.colorScheme.surfaceContainerHigh,
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: quoteMeasure(
                context,
                17,
                Text(
                  context.tr('app.prefs.the_only_thing_that_makes_life'),
                  key: const ValueKey('reading-sample'),
                  style: quoteStyle(context, size: 17),
                ),
              ),
            ),
          ),
        ),
        PrefGroup(
          children: [
            // sliders in words, as the sizes are sliders: nothing opens over the sample while one is chosen
            Marked(
              'line_height',
              child: StepTile(
                title: context.tr('app.prefs.line_height'),
                icon: Ti.lineHeight,
                steps: _leadings,
                value: _nearest(_leadings, p.quoteLeading),
                words: (v) => _leadingWords(context, v),
                onChanged: (v) => savePrefs(context, {'quoteLeading': v}),
              ),
            ),
            Marked(
              'line_length',
              child: StepTile(
                title: context.tr('app.prefs.line_length'),
                icon: Ti.viewportWide,
                steps: _measures,
                value: _nearest(_measures, p.quoteMeasure),
                words: (v) => _measureWords(context, v),
                onChanged: (v) => savePrefs(context, {'quoteMeasure': v}),
              ),
            ),
            Marked(
              'typeface',
              child: ListTile(
                leading: const Icon(Ti.language),
                title: Text(context.tr('app.prefs.typeface_by_language')),
                subtitle: faces.isEmpty
                    ? null
                    : Text(faces.keys.map(_capital).join(', ')),
                trailing: const Icon(Ti.chevronRight),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const TypefacesScreen(),
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

String _capital(String s) =>
    s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

String _faceName(BuildContext context, String token) => switch (token) {
  'newsreader' => context.tr('vocab.face.newsreader.name'),
  'noto-serif-bengali' => context.tr('vocab.face.noto-serif-bengali.name'),
  'noto-serif-devanagari' => context.tr(
    'vocab.face.noto-serif-devanagari.name',
  ),
  'source-serif-4' => context.tr('vocab.face.source-serif-4.name'),
  _ => token,
};

/// The typeface the reader chose for quotes in a language.
class TypefacesScreen extends StatelessWidget {
  const TypefacesScreen({super.key});

  static String _blob(Map<String, String> m) => m.isEmpty ? '' : jsonEncode(m);

  @override
  Widget build(BuildContext context) {
    final faces = PrefsScope.of(context).fontsByLanguage;
    return PrefPage(
      title: context.tr('app.prefs.typeface_by_language'),
      children: [
        PrefGroup(
          footer: context.tr('app.prefs.quotes_in_a_language_you_list'),
          children: [
            for (final e in faces.entries)
              ListTile(
                title: Text(_capital(e.key)),
                subtitle: Text(_faceName(context, e.value)),
                trailing: IconButton(
                  tooltip: context.tr('common.action.remove.label'),
                  icon: const Icon(Ti.x),
                  onPressed: () {
                    final next = {...faces}..remove(e.key);
                    savePrefs(context, {'fontsByLanguage': _blob(next)});
                  },
                ),
                onTap: () => _addFace(context, faces, e.key),
              ),
            ListTile(
              leading: const Icon(Ti.plus),
              title: Text(context.tr('settings.languages.add.label')),
              onTap: () => _addFace(context, faces, null),
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _addFace(
    BuildContext context,
    Map<String, String> faces,
    String? language,
  ) async {
    final picked = await showDialog<(String, String)>(
      context: context,
      builder: (_) => _FaceDialog(
        language: language,
        face: language == null ? 'source-serif-4' : faces[language]!,
      ),
    );
    if (picked == null || picked.$1.isEmpty || !context.mounted) return;
    await savePrefs(context, {
      'fontsByLanguage': _blob({...faces, picked.$1: picked.$2}),
    });
  }
}

/// Which marks split one credit line into several names.
class CreditNamesScreen extends StatelessWidget {
  const CreditNamesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final p = PrefsScope.of(context);
    return PrefPage(
      title: context.tr('app.hub.splitting'),
      children: [
        PrefGroup(
          title: context.tr('app.prefs.names_in_a_credit'),
          footer: context.tr('app.prefs.a_credit_such_as_pratchett_gaiman'),
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: prefInset,
                vertical: 16,
              ),
              child: ChipWrap(
                children: [
                  for (final (token, label) in [
                    ('comma', context.tr('app.prefs.commas')),
                    ('semicolon', context.tr('app.prefs.semicolons')),
                    ('amp', '&'),
                    ('and', context.tr('app.prefs.the_word_and')),
                  ])
                    AppChip.filter(
                      controlKey: ValueKey('sep-$token'),
                      label: Text(label),
                      selected: p.creditSeparators.contains(token),
                      onSelected: (on) {
                        final now = {...p.creditSeparators};
                        on ? now.add(token) : now.remove(token);
                        final ordered = [
                          for (final t in ['comma', 'semicolon', 'amp', 'and'])
                            if (now.contains(t)) t,
                        ];
                        savePrefs(context, {
                          'creditSeparators': ordered.isEmpty
                              ? 'none'
                              : ordered.join(','),
                        });
                      },
                    ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// The six colours quotes can take: what each is called, which shade it is, and which are offered.
class ColoursScreen extends StatelessWidget {
  const ColoursScreen({super.key});

  static final palette = [
    ('#E5C355', 'vocab.swatch.sun.label'),
    ('#DF9A5B', 'vocab.swatch.amber.label'),
    ('#D98CA6', 'vocab.swatch.rose.label'),
    ('#E8A0C0', 'vocab.swatch.blush.label'),
    ('#C2555F', 'vocab.swatch.crimson.label'),
    ('#A8739E', 'vocab.swatch.mauve.label'),
    ('#8A7BC8', 'vocab.swatch.violet.label'),
    ('#6E8FD0', 'vocab.swatch.periwinkle.label'),
    ('#7FA6C9', 'vocab.swatch.sky.label'),
    ('#5AA8B5', 'vocab.swatch.teal.label'),
    ('#6FBF9F', 'vocab.swatch.mint.label'),
    ('#4FA98A', 'vocab.swatch.jade.label'),
    ('#7CB342', 'vocab.swatch.leaf.label'),
    ('#B5C05A', 'vocab.swatch.moss.label'),
    ('#B0806B', 'vocab.swatch.clay.label'),
    ('#8C7F6E', 'vocab.swatch.stone.label'),
  ];

  @override
  Widget build(BuildContext context) {
    final p = PrefsScope.of(context);
    return PrefPage(
      title: context.tr('metadata.categories.colours.title'),
      children: [
        PrefGroup(
          footer: context.tr('app.prefs.the_first_colour_is_the_one'),
          children: [
            for (var i = 0; i < ServerPrefs.colourSlots.length; i++)
              _slot(context, p, i),
          ],
        ),
      ],
    );
  }

  Widget _slot(BuildContext context, ServerPrefs p, int i) {
    final token = ServerPrefs.colourSlots[i];
    final n = i + 1;
    return ListTile(
      key: ValueKey('slot-$token'),
      leading: InkWell(
        customBorder: const CircleBorder(),
        onTap: () => _pick(context, p, n, token),
        child: Semantics(
          button: true,
          label: context.tr('app.prefs.choose_a_shade'),
          child: CircleAvatar(backgroundColor: quoteColour(token), radius: 16),
        ),
      ),
      title: Text(quoteColourName(token)),
      subtitle: Text(
        i == 0
            ? context.tr('app.prefs.used_when_none_is_picked')
            : (p.colourHidden(token)
                  ? context.tr('app.prefs.hidden_from_the_pickers')
                  : context.tr('app.prefs.shown_in_the_pickers')),
      ),
      onTap: i == 0 ? null : () => _name(context, p, n, token),
      trailing: i == 0
          ? null
          : AppSwitch(
              value: !p.colourHidden(token),
              onChanged: (on) => savePrefs(context, {'catHidden$n': !on}),
            ),
    );
  }

  Future<void> _pick(
    BuildContext context,
    ServerPrefs p,
    int n,
    String token,
  ) async {
    final chosen = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                ctx.tr('app.prefs.a_shade_for_name', {
                  'name': quoteColourName(token),
                }),
                style: Theme.of(ctx).textTheme.titleMedium,
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  for (final (hex, name) in palette)
                    Tooltip(
                      message: ctx.tr(name),
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: () => Navigator.pop(ctx, hex),
                        child: CircleAvatar(
                          radius: 20,
                          backgroundColor: Color(
                            0xFF000000 | int.parse(hex.substring(1), radix: 16),
                          ),
                          child: p.colourHex(token).toUpperCase() == hex
                              ? const Icon(Ti.check, size: IconSizes.dense)
                              : null,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              TextButton(
                onPressed: () => Navigator.pop(ctx, ''),
                child: Text(ctx.tr('app.prefs.back_to_the_built_in_shade')),
              ),
            ],
          ),
        ),
      ),
    );
    if (chosen == null || !context.mounted) return;
    await savePrefs(context, {'catColor$n': chosen});
  }

  Future<void> _name(
    BuildContext context,
    ServerPrefs p,
    int n,
    String token,
  ) async {
    final text = await askText(
      context,
      title: context.tr('app.prefs.name_this_colour'),
      initial: p.colourName(token),
      hint: builtInColourName(token),
      leading: CircleAvatar(radius: 10, backgroundColor: quoteColour(token)),
      helper: context.tr('app.prefs.leave_it_empty_for_the_built'),
      maxLength: 15,
      action: context.tr('common.action.save.label'),
      caps: TextCapitalization.words,
      needed: false,
    );
    if (text == null || !context.mounted) return;
    await savePrefs(context, {'catName$n': text});
  }
}

/// Which parts of the library show as sections, and how long the Bin keeps things.
class SectionsScreen extends StatelessWidget {
  const SectionsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final p = PrefsScope.of(context);
    final lastShown =
        [
          !p.hideLibrary,
          !p.hideCatalogue,
          !p.hideQuotes,
        ].where((b) => b).length ==
        1;
    Widget section(String key, String title, String hint, bool hidden) {
      final onlyOne = lastShown && !hidden;
      return AppSwitchRow(
        controlKey: ValueKey('section-$key'),
        title: Text(title),
        subtitle: Text(
          onlyOne ? context.tr('app.prefs.at_least_one_of_these_three') : hint,
        ),
        value: !hidden,
        onChanged: onlyOne ? null : (on) => savePrefs(context, {key: !on}),
      );
    }

    return PrefPage(
      title: context.tr('shell.dock.sections.label'),
      children: [
        PrefGroup(
          title: context.tr('common.action.show.label'),
          children: [
            section(
              'hideLibrary',
              context.tr('nav.tab.library.label'),
              context.tr('nav.section.library.what'),
              p.hideLibrary,
            ),
            section(
              'hideCatalogue',
              context.tr('nav.tab.movies.label'),
              context.tr('nav.section.movies.what'),
              p.hideCatalogue,
            ),
            section(
              'hideQuotes',
              context.tr('nav.tab.quotes.label'),
              context.tr('nav.section.quotes.what'),
              p.hideQuotes,
            ),
            AppSwitchRow(
              controlKey: const ValueKey('section-showAnthologies'),
              title: Text(context.tr('nav.tab.anthologies.label')),
              subtitle: Text(context.tr('nav.section.anthologies.what')),
              value: p.showAnthologies || !p.known,
              onChanged: (on) => savePrefs(context, {'showAnthologies': on}),
            ),
          ],
        ),
      ],
    );
  }
}

/// How many cards the daily review draws.
class CardsADay extends StatelessWidget {
  const CardsADay({super.key});

  @override
  Widget build(BuildContext context) {
    final p = PrefsScope.of(context);
    final said = context.tr('app.prefs.sr_daily', {'sr_daily': p.srDaily});
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: prefInset),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    context.tr('app.prefs.cards_a_day'),
                    style: settingTitleStyle(context),
                  ),
                ),
                Text(said, style: Theme.of(context).textTheme.labelLarge),
              ],
            ),
          ),
          CardSliders(
            child: Slider(
              value: p.srDaily.clamp(5, 20).toDouble(),
              min: 5,
              max: 20,
              divisions: 15,
              label: said,
              onChanged: (v) => savePrefs(context, {'srDaily': v.round()}),
            ),
          ),
        ],
      ),
    );
  }
}

/// How the daily review is drawn and paced. The server keeps these, so a change here reaches the web too.
class ReviewPrefsScreen extends StatelessWidget {
  const ReviewPrefsScreen({super.key});

  static const _media = ['books', 'movies', 'quotes'];

  static List<String> scope(String value) {
    final toks = [
      for (final t in value.toLowerCase().split(','))
        if (t.trim().isNotEmpty) t.trim(),
    ];
    final out = <String>{};
    for (final t in toks) {
      if (t == 'both' || t == 'all') return _media;
      if (t == 'screen') {
        out.add('movies');
      } else if (_media.contains(t)) {
        out.add(t);
      }
    }
    return out.isEmpty
        ? _media
        : [
            for (final m in _media)
              if (out.contains(m)) m,
          ];
  }

  /// What seeing a quote does to its wait: nothing at 1.0, else so many times as long.
  static String _seenLabel(BuildContext context, double times) =>
      times <= 1 ? context.tr('app.prefs.seen_off') : timesLabel(times);

  @override
  Widget build(BuildContext context) {
    final p = PrefsScope.of(context);
    final on = scope(p.srReviewScope);
    return PrefPage(
      title: context.tr('app.prefs.daily_review'),
      children: [
        PrefGroup(
          title: context.tr('app.prefs.each_day'),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(prefInset, 16, prefInset, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.tr('settings.review-scope.title'),
                    style: settingTitleStyle(context),
                  ),
                  const SizedBox(height: 8),
                  ChipWrap(
                    children: [
                      for (final (m, label) in [
                        ('books', context.tr('nav.tab.library.label')),
                        ('movies', context.tr('nav.tab.movies.label')),
                        ('quotes', context.tr('nav.tab.quotes.label')),
                      ])
                        AppChip.filter(
                          controlKey: ValueKey('scope-$m'),
                          label: Text(label),
                          selected: on.contains(m),
                          // the deck cannot be emptied of every medium
                          onSelected: on.contains(m) && on.length == 1
                              ? null
                              : (sel) {
                                  final now = {...on};
                                  sel ? now.add(m) : now.remove(m);
                                  savePrefs(context, {
                                    'srReviewScope': [
                                      for (final x in _media)
                                        if (now.contains(x)) x,
                                    ].join(','),
                                  });
                                },
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
        PrefGroup(
          title: context.tr('app.prefs.questions'),
          children: [
            ChoiceTile<String>(
              title: context.tr('settings.quiz.tier.title'),
              value: p.srTier,
              choices: [
                Choice(
                  'easy',
                  context.tr('settings.quiz.tier.easy.label'),
                  context.tr('settings.quiz.tier.easy.note'),
                ),
                Choice(
                  'medium',
                  context.tr('settings.quiz.tier.medium.label'),
                  context.tr('settings.quiz.tier.medium.note'),
                ),
                Choice(
                  'hard',
                  context.tr('settings.quiz.tier.hard.label'),
                  context.tr('settings.quiz.tier.hard.note'),
                ),
                Choice(
                  'random',
                  context.tr('settings.quiz.tier.random.label'),
                  context.tr('settings.quiz.tier.random.note'),
                ),
              ],
              onChanged: (v) => savePrefs(context, {'srTier': v}),
            ),
            ChoiceTile<String>(
              title: context.tr('app.prefs.a_new_quote_counts_as'),
              value: p.srStart,
              choices: [
                Choice(
                  'unseen',
                  context.tr('app.prefs.new_to_you'),
                  context.tr('app.prefs.asked_often_at_first'),
                ),
                Choice(
                  'mastered',
                  context.tr('app.prefs.already_known'),
                  context.tr('app.prefs.for_quotes_you_know_already'),
                ),
              ],
              onChanged: (v) => savePrefs(context, {'srStart': v}),
            ),
            AppSwitchRow(
              title: Text(context.tr('settings.quiz.submit.aria')),
              subtitle: Text(context.tr('app.prefs.tap_to_choose_then_submit')),
              value: p.srSubmit,
              onChanged: (v) => savePrefs(context, {'srSubmit': v}),
            ),
          ],
        ),
        PrefGroup(
          title: context.tr('settings.quiz.group.schedule.title'),
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 8, bottom: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: prefInset),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            context.tr(
                              'app.prefs.wait_longer_for_quotes_you_see',
                            ),
                            style: settingTitleStyle(context),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Text(
                          _seenLabel(context, p.srSeen),
                          style: Theme.of(context).textTheme.labelLarge,
                        ),
                      ],
                    ),
                  ),
                  CardSliders(
                    child: Slider(
                      value: p.srSeen.clamp(1.0, 1.5),
                      min: 1.0,
                      max: 1.5,
                      divisions: 10,
                      label: _seenLabel(context, p.srSeen),
                      onChanged: (v) => savePrefs(context, {
                        'srSeen': double.parse(v.toStringAsFixed(2)),
                      }),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: prefInset),
                    child: Text(
                      context.tr('app.prefs.a_quote_you_share_or_favourite'),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            AppSwitchRow(
              title: Text(context.tr('settings.quiz.practice-counts.title')),
              subtitle: Text(
                context.tr('app.prefs.practice_answers_count_too'),
              ),
              value: p.srPracticeCounts,
              onChanged: (v) => savePrefs(context, {'srPracticeCounts': v}),
            ),
          ],
        ),
        for (final deck in const ['daily', 'practice'])
          PrefGroup(
            title: context.tr(
              deck == 'daily'
                  ? 'app.prefs.questions_in_the_daily_review'
                  : 'app.prefs.questions_in_practice',
            ),
            children: [
              for (final kind in ServerPrefs.questionKinds)
                if (!(deck == 'daily' && kind == 'flip'))
                  _QuestionSwitch(deck: deck, kind: kind, prefs: p),
            ],
          ),
        PrefGroup(
          children: [
            ListTile(
              leading: const Icon(Ti.reload),
              title: Text(context.tr('app.prefs.back_to_the_defaults')),
              subtitle: Text(
                context.tr('app.prefs.puts_the_settings_on_these_pages'),
              ),
              onTap: () => _reset(context),
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _reset(BuildContext context) async {
    final yes = await confirmDialog(
      context,
      title: context.tr('app.prefs.put_these_settings_back'),
      body: context.tr('app.prefs.language_text_size_colours_sections_and'),
      yes: context.tr('app.prefs.put_them_back'),
      danger: true,
    );
    if (yes != true || !context.mounted) return;
    final source = PrefsScope.sourceOf(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    final refusal = await source?.reset();
    if (refusal != null) {
      messenger?.showSnackBar(SnackBar(content: Text(refusal)));
    }
  }
}

/// How many lines of the source (before and after) show around a quote, for everything.
class ContextRuleSettings extends StatefulWidget {
  const ContextRuleSettings({
    super.key,
    required this.rules,
    this.more = const [],
  });

  final ContextRules rules;

  /// Rows that stand on the same card, under the two amounts.
  final List<Widget> more;

  @override
  State<ContextRuleSettings> createState() => _ContextRuleSettingsState();
}

class _ContextRuleSettingsState extends State<ContextRuleSettings> {
  ContextRule? _rule;
  String? _problem;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final r = await widget.rules.global();
    if (!mounted) return;
    setState(() {
      _rule = r.value;
      _problem = r.error;
    });
  }

  Future<void> _set(ContextRule next) async {
    final before = _rule;
    setState(() => _rule = next);
    final r = await widget.rules.setGlobal(next);
    if (!mounted) return;
    if (!r.ok) {
      setState(() => _rule = before);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(r.error!)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final rule = _rule;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_problem != null) PrefNote(_problem!),
        PrefGroup(
          title: context.tr('app.hub.around'),
          footer: context.tr('app.prefs.how_many_lines_of_the_book'),
          children: [
            if (rule != null) ...[
              Marked(
                'lines_before',
                child: _half(
                  context,
                  context.tr('app.hub.lines_before'),
                  rule.before,
                  (v) => _set(ContextRule(before: v, after: rule.after)),
                ),
              ),
              Marked(
                'lines_after',
                child: _half(
                  context,
                  context.tr('app.hub.lines_after'),
                  rule.after,
                  (v) => _set(ContextRule(before: rule.before, after: v)),
                ),
              ),
            ],
            ...widget.more,
          ],
        ),
      ],
    );
  }

  Widget _half(
    BuildContext context,
    String label,
    int? value,
    ValueChanged<int?> onChanged,
  ) => Column(
    children: [
      AppSwitchRow(
        title: Text(label),
        subtitle: Text(
          value == null
              ? context.tr('app.prefs.the_built_in_amount')
              : context.tr('app.prefs.n_lines', {'n': value}),
        ),
        value: value != null,
        onChanged: (on) => onChanged(on ? 3 : null),
      ),
      if (value != null)
        CardSliders(
          child: Slider(
            value: value.toDouble(),
            min: 0,
            max: ContextRules.max.toDouble(),
            divisions: ContextRules.max,
            label: context.tr('app.prefs.value', {'value': value}),
            onChanged: (v) => onChanged(v.round()),
          ),
        ),
    ],
  );
}

/// The same rule for one work, with the choice of what to do to quotes already adjusted wider than it.
Future<void> showWorkContextRule(
  BuildContext context,
  ContextRules rules,
  Work work,
) async {
  final id = work.serverId;
  if (id == null) return;
  final scope = work.kind == WorkKind.book || work.kind == WorkKind.other
      ? 'book'
      : 'movie';
  final current = await rules.forWork(scope, id);
  if (!context.mounted) return;
  if (!current.ok) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(current.error!)));
    return;
  }
  var before = current.value?.before;
  var after = current.value?.after;
  var enforce = '';
  final save = await showModalBottomSheet<bool>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) {
        Widget half(String label, int? v, ValueChanged<int?> on) => Column(
          children: [
            AppSwitchRow(
              title: Text(label),
              subtitle: Text(
                v == null
                    ? ctx.tr('app.prefs.follows_your_setting_for_everything')
                    : ctx.tr('app.prefs.n_lines', {'n': v}),
              ),
              value: v != null,
              onChanged: (b) => set(() => on(b ? 3 : null)),
            ),
            if (v != null)
              CardSliders(
                child: Slider(
                  value: v.toDouble(),
                  min: 0,
                  max: ContextRules.max.toDouble(),
                  divisions: ContextRules.max,
                  label: '$v',
                  onChanged: (x) => set(() => on(x.round())),
                ),
              ),
          ],
        );
        return SafeArea(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  title: Text(
                    ctx.tr('app.prefs.context_for_title', {
                      'title': work.title,
                    }),
                    style: Theme.of(ctx).textTheme.titleMedium,
                  ),
                ),
                half(ctx.tr('app.prefs.before'), before, (v) => before = v),
                half(ctx.tr('app.prefs.after'), after, (v) => after = v),
                RadioGroup<String>(
                  groupValue: enforce,
                  onChanged: (v) => set(() => enforce = v ?? ''),
                  child: Column(
                    children: [
                      AppRadioRow<String>(
                        value: '',
                        title: Text(
                          ctx.tr('app.prefs.leave_quotes_already_adjusted'),
                        ),
                      ),
                      AppRadioRow<String>(
                        value: 'clamp',
                        title: Text(
                          ctx.tr('app.prefs.bring_wider_ones_down_to_this'),
                        ),
                      ),
                      AppRadioRow<String>(
                        value: 'clear',
                        title: Text(ctx.tr('app.prefs.clear_every_adjustment')),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: prefInset,
                    vertical: 16,
                  ),
                  child: FilledButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: Text(ctx.tr('common.action.save.label')),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
  if (save != true || !context.mounted) return;
  final r = await rules.setForWork(
    scope,
    id,
    ContextRule(before: before, after: after),
    enforce: enforce,
  );
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(
        r.ok
            ? ((r.value ?? 0) > 0
                  ? context.tr('app.prefs.saved_n_quotes_changed', {
                      'n': r.value,
                    })
                  : context.tr('account.notify.saved'))
            : r.error!,
      ),
    ),
  );
}

class _FaceDialog extends StatefulWidget {
  const _FaceDialog({required this.language, required this.face});

  final String? language;
  final String face;

  @override
  State<_FaceDialog> createState() => _FaceDialogState();
}

class _FaceDialogState extends State<_FaceDialog> {
  late final _name = TextEditingController(text: widget.language ?? '');
  late String _face = widget.face;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(context.tr('app.prefs.typeface_for_a_language')),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AppTextField(
          textCapitalization: TextCapitalization.none,
          controller: _name,
          enabled: widget.language == null,
          autofocus: widget.language == null,
          label: context.tr('common.field.language.label'),
          hint: context.tr('vocab.font-role.bengali.label'),
        ),
        const SizedBox(height: 12),
        AppDropdown<String>(
          value: _face,
          label: context.tr('app.prefs.typeface'),
          items: [
            for (final t in quoteFaces.keys)
              DropdownMenuItem(value: t, child: Text(_faceName(context, t))),
          ],
          onChanged: (v) => setState(() => _face = v ?? _face),
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(context.tr('common.action.cancel.label')),
      ),
      FilledButton(
        onPressed: () =>
            Navigator.pop(context, (_name.text.trim().toLowerCase(), _face)),
        child: Text(context.tr('common.action.save.label')),
      ),
    ],
  );
}

/// One kind of question a deck may ask. The last kind that suits every card cannot be switched off, so a deck is
/// never configured into one that has nothing to ask a book.
class _QuestionSwitch extends StatelessWidget {
  const _QuestionSwitch({
    required this.deck,
    required this.kind,
    required this.prefs,
  });

  final String deck, kind;
  final ServerPrefs prefs;

  @override
  Widget build(BuildContext context) {
    final on = prefs.questionsFor(deck);
    final asked = on.contains(kind);
    final next = asked ? on.where((k) => k != kind).toList() : [...on, kind];
    final ordered = [
      for (final k in ServerPrefs.questionKinds)
        if (next.contains(k)) k,
    ];
    final leavesNothing = !ordered.any(ServerPrefs.universalQuestions.contains);
    return AppSwitchRow(
      title: Text(context.tr('quiz.question.$kind.label')),
      subtitle: Text(context.tr('app.prefs.hint_$kind')),
      value: asked,
      onChanged: asked && leavesNothing
          ? null
          : (_) => savePrefs(context, {
              'srQuestions': prefs.questionsDocument(deck, ordered),
            }),
    );
  }
}
