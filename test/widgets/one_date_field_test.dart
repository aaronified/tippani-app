import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// ADR-0158: a date or a year is asked for by `lib/widgets/date_field.dart` and nowhere else, so that changing how one
/// is entered changes them all. This reads the source rather than the screen, because the rule is about where a field
/// is written: a second date field would look right on the day it was added.
void main() {
  const home = 'lib/widgets/date_field.dart';

  /// Another way of asking for a date.
  final banned = RegExp(
    r'\b(showDatePicker|showDateRangePicker|CalendarDatePicker|DatePickerDialog|DateRangePickerDialog|'
    r'InputDatePickerFormField|YearPicker|CupertinoDatePicker)\b|TextInputType\.datetime',
  );

  /// A box for words, by any of the names the app's forms give one.
  final box = RegExp(
    r'\b(?:TextField|TextFormField|InlineText|ComboField|askText|askBulkText|box|_field)\(',
  );

  /// Names that say the box takes a date: a field's label token, or what it is bound to.
  final dated = RegExp(
    r'field\.(?:year|born|died|date)\.|born_in|app\.detail\.date|app\.shelf\.(?:started|ended)\b|'
    r'anthologies\.fill\.(?:from|to)\.|(?<!common\.|app\.)\b_?(?:year|date|born|died)\b|'
    r'Date\b|WorkField\.year',
  );

  final controller = RegExp(
    r'\b_?(?:year|date|born|died|occasion|started|finished)\w*\s*=\s*TextEditingController\b',
    caseSensitive: false,
  );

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

  List<String> breaches(String path, String source) {
    int line(int at) => '\n'.allMatches(source.substring(0, at)).length + 1;
    return [
      for (final m in banned.allMatches(source))
        '$path:${line(m.start)} ${m[0]}',
      for (final m in controller.allMatches(source))
        '$path:${line(m.start)} ${m[0]}',
      for (final m in box.allMatches(source))
        if (dated.hasMatch(arguments(source, m.end)))
          '$path:${line(m.start)} a box for a date',
    ];
  }

  test('no screen asks for a date except through the one date field', () {
    final found = <String>[];
    var read = 0;
    for (final f in Directory('lib').listSync(recursive: true)) {
      final path = f.path.replaceAll('\\', '/');
      if (f is! File || !path.endsWith('.dart') || path == home) continue;
      if (path.endsWith('english.g.dart')) continue;
      read++;
      // words in comments ask nobody for anything
      final source = f.readAsStringSync().replaceAll(
        RegExp(r'^\s*//.*$', multiLine: true),
        '',
      );
      found.addAll(breaches(path, source));
    }
    expect(read, greaterThan(200), reason: 'the scan found the screens');
    expect(
      found,
      isEmpty,
      reason:
          'use DateBox or InlineDate from $home, with a DateSpec for what is '
          'different:\n${found.join('\n')}',
    );
  });

  test('the scan catches each way a second date field was written before', () {
    for (final old in [
      'showDatePicker(context: context, firstDate: a, lastDate: b)',
      'TextField(keyboardType: TextInputType.datetime)',
      "box(_date, context.tr('app.detail.date'), help: h)",
      "InlineText(label: context.tr('common.field.born.label'), value: p.born)",
      'TextField(controller: _year, keyboardType: TextInputType.number)',
      "_field(year!, context.tr('common.field.year.label'))",
      "TextField(decoration: InputDecoration(labelText: context.tr("
          "'app.people_console_actions.born_in_the_story')))",
      'late final _year = TextEditingController(text: y);',
    ]) {
      expect(breaches('x.dart', old), isNotEmpty, reason: old);
    }
  });
}
