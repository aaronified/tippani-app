import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/l10n/locale_file.dart';

/// What a Bengali reader sees is the app's Bengali file, line for line, so the rules a reader would notice are checked
/// over that file: one way to write a number, one word for each thing, and no line left in English. The words are the
/// server's Bengali style sheet's (its §3 and v3 rulings) and the glossary in docs/wiki/Developing.md.
void main() {
  final bn = parseLocale(
    File('assets/l10n/app.bn.txt').readAsStringSync().replaceAll('\r\n', '\n'),
  ).keys;
  final en = parseLocale(
    File('assets/l10n/app.en.txt').readAsStringSync().replaceAll('\r\n', '\n'),
  ).keys;

  test('a Bengali reader sees numbers in Western digits, counted with টা', () {
    final bengaliDigit = RegExp('[০-৯]');
    // a classifier straight after a number or a {count}: 3টি, {n}টির
    final countedWithTi = RegExp(r'[0-9}] ?টি');
    final wrong = [
      for (final e in bn.entries)
        if (bengaliDigit.hasMatch(e.value) || countedWithTi.hasMatch(e.value))
          '${e.key} = ${e.value}',
    ];
    expect(wrong, isEmpty, reason: 'write 12 and 12টা, never ১২ or 12টি');
  });

  test('a Bengali reader sees one word for each thing', () {
    // the word a reader would otherwise meet for the same thing on another screen -> the one the app uses
    const retired = {
      'আমদানি': 'ইমপোর্ট',
      'রপ্তানি': 'এক্সপোর্ট',
      'কুইজ': 'অনুশীলনী',
      'রচনা': 'উৎস',
      'হাইলাইট': 'উদ্ধৃতি',
      'টীকা': 'উদ্ধৃতি or নোট',
      'প্রচ্ছদ': 'কভার',
      'ধারাবাহিক': 'শো',
      'হালনাগাদ': 'আপডেট',
      'ব্যবহারকারী': 'ইউজার',
      'ঝুড়ি': 'ডাস্টবিন',
      'সংরক্ষ': 'সেভ',
      'অপেক্ষমাণ': 'যাচাই বাকি',
      'কোনো': 'কোনও',
      'একটি': 'একটা',
      'প্রতিটি': 'প্রতিটা',
      'টিপ্পানি': 'টিপ্পনী',
      'টিপ্পনি': 'টিপ্পনী',
      'এমবি': 'MB',
    };
    final wrong = [
      for (final e in bn.entries)
        for (final r in retired.entries)
          if (e.value.contains(r.key)) '${e.key}: ${r.key} -> ${r.value}',
    ];
    expect(wrong, isEmpty);
  });

  test('a quote is উদ্ধৃতি, and উক্তি only where it is a quote on its own', () {
    // the Quotes tab, its boards and a quote with no work: the app's lines about those alone
    const onItsOwn = {
      'app.add.loose',
      'app.add.standalone_quote',
      'app.board.no_quotes_on_this_board_yet',
      'app.boards.no_boards_yet_a_board_is',
      'app.boards.removed_keeps.one',
      'app.boards.removed_keeps.other',
      'app.checks_tabs.quote_on_its_own',
      'app.checks_tabs.quotes_on_their_own',
      'app.count.standalone_quote.one',
      'app.count.standalone_quote.other',
      'app.library.searched_quotes',
      'app.quiz.save_a_highlight_a_line_or',
      'app.quote_form.no_work_a_standalone_quote',
      'app.staging.quotes_of_their_own',
      'app.staging.will_be_saved_as_quotes_of',
      'app.tour.boards_body',
    };
    final wrong = [
      for (final e in bn.entries)
        if (e.value.contains('উক্তি') && !onItsOwn.contains(e.key))
          '${e.key} = ${e.value}',
    ];
    expect(wrong, isEmpty, reason: 'see the words table in Developing.md');
  });

  test('a Bengali reader meets no line left in English', () {
    // a line may stay as the English when it holds nothing but names, codes and values
    const keepAsIs = {
      'app.work.rating_source_grimmory', // a product's name
      'app.work.rating_source_audiobookshelf',
      'app.readest.title',
      'app.address.host_hint', // an example address
      'app.koreader.menu_path', // KOReader's own menu, which is English
      'app.share.png_size',
    };
    final word = RegExp('[A-Za-z]{3,}');
    final wrong = [
      for (final e in en.entries)
        if (!keepAsIs.contains(e.key) &&
            bn[e.key] == e.value &&
            word.hasMatch(e.value.replaceAll(RegExp(r'\{[^}]*\}'), '')))
          '${e.key} = ${e.value}',
    ];
    expect(wrong, isEmpty);
  });
}
