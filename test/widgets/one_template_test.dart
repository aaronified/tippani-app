import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// ADR-0158: one template per kind of field or control, and what differs is a parameter of it. This reads the source
/// rather than the screen, because the rule is about where a control is written: a second copy looks right on the day
/// it is added and is the one that gets missed when the look changes. Dates have their own reading of the source, in
/// `one_date_field_test.dart`.
void main() {
  const widgets = 'lib/widgets';
  const fields = '$widgets/app_field.dart';

  /// The arguments of the call opening at [from], to its closing bracket.
  String arguments(String source, int from) {
    var depth = 1;
    var i = from;
    while (i < source.length && depth > 0) {
      if (source[i] == '(') depth++;
      if (source[i] == ')') depth--;
      i++;
    }
    return source.substring(from, i);
  }

  /// A constructor by any of [names]: not the end of a longer name, nor a member of something else.
  RegExp call(String names) => RegExp(
    '(?<![\\w.])(?:$names)(?:\\.(?:adaptive|elevated|icon|outlined|filled|'
    'filledTonal|extended))?\\s*(?:<[^()]*>)?\\s*\\(',
  );

  /// One kind of control: [raw] finds it written by hand, and [when] narrows that to the calls whose arguments match.
  /// [homes] are its templates. [allowed] counts the places elsewhere that are a different thing, each with its reason.
  final rules =
      <
        ({
          String use,
          RegExp raw,
          RegExp? when,
          List<String> homes,
          Map<String, int> allowed,
        })
      >[
        (
          use: 'AppTextField or AppSearchField',
          raw: call('TextField|TextFormField|CupertinoTextField'),
          when: null,
          // the home page's search of pills is a search of its own
          homes: [fields, '$widgets/token_search.dart'],
          allowed: const {},
        ),
        (
          use: 'AppSearchField',
          raw: call('AppTextField'),
          when: RegExp(r'Ti\.search\b'),
          homes: [fields],
          allowed: const {},
        ),
        (
          use: 'DateBox or InlineDate',
          raw: call('AppTextField'),
          when: RegExp(
            r'field\.(?:year|born|died|date)\.|born_in|app\.detail\.date|'
            r'app\.shelf\.(?:started|ended)\b|anthologies\.fill\.(?:from|to)\.|'
            r'(?<!common\.|app\.)\b_?(?:year|date|born|died)\b|Date\b|'
            r'WorkField\.year|TextInputType\.datetime',
          ),
          homes: ['$widgets/date_field.dart'],
          allowed: const {},
        ),
        (
          use: 'AppDropdown',
          raw: call('DropdownButton|DropdownButtonFormField|DropdownMenu'),
          when: null,
          homes: [fields],
          // a menu that is typed into to find one of many anthologies: the only one of its kind
          allowed: const {'lib/screens/anthology_tools.dart': 1},
        ),
        (
          use: 'a row or a box from toggles.dart',
          raw: call(
            'Switch|SwitchListTile|Checkbox|CheckboxListTile|Radio|RadioListTile',
          ),
          when: null,
          homes: ['$widgets/toggles.dart'],
          allowed: const {},
        ),
        (
          use: 'AppChip',
          raw: call('Chip|FilterChip|ChoiceChip|ActionChip|InputChip|RawChip'),
          when: null,
          homes: ['$widgets/app_chip.dart'],
          allowed: const {},
        ),
        (
          use: 'ErrorLine, or ProblemNote where there is more to say',
          raw: call('Text'),
          when: RegExp(
            r'color:\s*(?:[\w.()]*\.error\b|red\b|dangerColor\()',
            multiLine: true,
          ),
          homes: ['$widgets/problem_note.dart'],
          allowed: const {
            // a red entry in a menu is an action: "Remove from the anthology", "Delete", "Unlink", "Delete for good"
            'lib/screens/anthologies_screen.dart': 2,
            'lib/screens/listen/abs_book_screen.dart': 1,
            'lib/screens/listen/bookmarks_screen.dart': 1,
            'lib/screens/tools_screens.dart': 1,
            // the heading over putting a backup back, which is a warning and not a failure
            'lib/screens/admin_backup_screen.dart': 1,
            // how often a quote was forgotten: a figure
            'lib/screens/quiz_screen.dart': 1,
            // the title of a row that deletes
            'lib/theme/danger.dart': 1,
          },
        ),
        (
          use: 'confirmDialog',
          raw: call('AlertDialog'),
          when: RegExp(
            r'content:\s*(?:const\s+)?Text\([\s\S]*Navigator[\w.()]*\.pop\('
            r'(?:\w+,\s*)?true\)',
          ),
          homes: ['$widgets/dialogs.dart'],
          allowed: const {},
        ),
        (
          use: 'askText from text_prompt.dart',
          raw: RegExp(r'Future<String\?>\s+askText\('),
          when: null,
          homes: ['$widgets/text_prompt.dart'],
          allowed: const {},
        ),
        (
          use: 'EditKeys',
          raw: call('IconButton'),
          when: RegExp(r'Ti\.check\b'),
          homes: ['lib/detail/inline_edit.dart'],
          // the tick that closes a cast being edited: each row has saved itself, and there is nothing to discard
          allowed: const {'lib/screens/work_details_section.dart': 1},
        ),
        (
          use: 'EmptyState',
          raw: call('Center'),
          when: RegExp(
            r'^\s*child:\s*(?:Padding\(\s*padding:[^;]*?child:\s*)?'
            // words with nothing put into them: a figure or a date set in the middle is not a state
            r"(?:const\s+)?Text\(\s*context\.tr\(\s*'[\w.]+',?\s*\)",
          ),
          homes: ['lib/screens/library_widgets.dart'],
          // "Listening" while the microphone is open is what the page is doing, not that it has nothing
          allowed: const {'lib/screens/voice_screen.dart': 1},
        ),
        (
          use: 'ProblemState',
          raw: call('OutlinedButton'),
          when: RegExp(r'common\.source\.retry'),
          homes: ['$widgets/problem_note.dart'],
          // one row or section that could not be read, on a page that otherwise could
          allowed: const {'lib/screens/account_screen.dart': 1},
        ),
      ];

  /// Where [source], read as the file at [path], writes a control by hand: the line of each, by the template to use.
  Map<String, List<int>> breaches(String path, String source) {
    int line(int at) => '\n'.allMatches(source.substring(0, at)).length + 1;
    return {
      for (final r in rules)
        if (!r.homes.contains(path))
          r.use: [
            for (final m in r.raw.allMatches(source))
              if (r.when == null || r.when!.hasMatch(arguments(source, m.end)))
                line(m.start),
          ],
    }..removeWhere((_, lines) => lines.isEmpty);
  }

  test('no screen writes a control that has a template', () {
    final found = <String>[];
    final used = <String, int>{};
    var read = 0;
    for (final f in Directory('lib').listSync(recursive: true)) {
      final path = f.path.replaceAll('\\', '/');
      if (f is! File || !path.endsWith('.dart')) continue;
      if (path.endsWith('english.g.dart')) continue;
      read++;
      // words in comments draw nothing
      final source = f.readAsStringSync().replaceAll(
        RegExp(r'^\s*//.*$', multiLine: true),
        '',
      );
      for (final MapEntry(key: use, value: lines) in breaches(
        path,
        source,
      ).entries) {
        final rule = rules.firstWhere((r) => r.use == use);
        final ok = rule.allowed[path] ?? 0;
        if (ok > 0) used['$use $path'] = lines.length;
        if (lines.length > ok) {
          found.add('$path, lines ${lines.join(', ')}: use $use');
        }
      }
    }
    expect(read, greaterThan(200), reason: 'the scan found the screens');
    expect(found, isEmpty, reason: found.join('\n'));
    // a place that no longer needs its exception loses it, so that the count cannot shelter a new copy
    expect(used, {
      for (final r in rules)
        for (final MapEntry(key: path, value: n) in r.allowed.entries)
          '${r.use} $path': n,
    });
  });

  test('the scan catches each control as it was written before', () {
    for (final old in [
      'TextField(controller: c, textCapitalization: TextCapitalization.none)',
      'TextFormField(initialValue: v)',
      'AppTextField(prefixIcon: const Icon(Ti.search), hint: h)',
      "AppTextField(controller: _year, label: context.tr('x'))",
      "DropdownButtonFormField<String>(items: items, onChanged: set)",
      'DropdownButton<int>(value: v, items: items, onChanged: set)',
      'SwitchListTile(value: on, onChanged: set)',
      'Switch.adaptive(value: on, onChanged: set)',
      'Checkbox(value: on, onChanged: set)',
      'CheckboxListTile(value: on, onChanged: set)',
      'RadioListTile<int>(value: 1)',
      'FilterChip(label: l, onSelected: set)',
      'const Chip(label: Text(name))',
      'Text(_problem!, style: TextStyle(color: scheme.error))',
      'Text(m, style: TextStyle(color: Theme.of(context).colorScheme.error))',
      'AlertDialog(title: Text(t), content: Text(b), actions: [FilledButton('
          'onPressed: () => Navigator.pop(context, true), child: Text(y))])',
      'Future<String?> askText(BuildContext context)',
      'IconButton(icon: const Icon(Ti.check), onPressed: save)',
      "Center(child: Text(context.tr('app.tools.the_bin_is_empty')))",
      "Center(child: Padding(padding: const EdgeInsets.all(24), "
          "child: Text(context.tr('app.series.none'))))",
      'OutlinedButton(onPressed: _load, child: '
          "Text(context.tr('common.source.retry')))",
    ]) {
      expect(breaches('x.dart', old), isNotEmpty, reason: old);
    }
  });

  test('the scan lets the templates be used', () {
    for (final now in [
      'AppTextField(controller: c, textCapitalization: caps)',
      'AppSearchField(hint: h, onChanged: set)',
      'AppDropdown<int>.inline(value: v, items: items, onChanged: set)',
      'AppSwitchRow(title: t, value: on, onChanged: set)',
      'AppCheckBox(value: on, onChanged: set)',
      'AppChip.filter(label: l, onSelected: set)',
      'ErrorLine(_problem!)',
      'confirmDialog(context, title: t, body: b)',
      'ProblemState(cause: c, onRetry: _load)',
    ]) {
      expect(breaches('x.dart', now), isEmpty, reason: now);
    }
  });
}
