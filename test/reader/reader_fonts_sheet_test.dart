import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/l10n/l10n.dart';
import 'package:tippani/reader/reader_controller.dart';
import 'package:tippani/reader/reader_fonts_sheet.dart';

// A reader chooses the typeface. It knows the font list on the screen (each name, and "Book's own" naming the book's font
// when the page has said which it is) and what a press does to how the page is set.

class _Link implements EngineLink {
  final calls = <String>[];
  @override
  Future<void> run(String fn, [List<Object?> a = const []]) async =>
      calls.add(fn);
}

void main() {
  testWidgets('every face is listed by name and a press sets the page in it', (
    t,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final c = ReaderController(
      link: _Link(),
      memory: ReaderMemory(await SharedPreferences.getInstance()),
      bookKey: '1/EPUB',
    );
    c.onMessage(
      jsonEncode({
        'type': 'relocate',
        'fraction': 0.1,
        'cfi': 'epubcfi(/6/2)',
        'bookFont': 'Garamond',
      }),
    );
    await t.pumpWidget(
      L10nScope(
        l10n: L10n(deviceLanguage: 'en'),
        child: MaterialApp(
          home: Scaffold(body: ReaderFontSheet(c: c)),
        ),
      ),
    );
    await t.pump();
    expect(find.text("Book's own · Garamond"), findsOneWidget);
    for (final name in [
      'Serif',
      'Sans',
      'Mono',
      'Libron',
      'Atkinson Hyperlegible',
      'Literata',
    ]) {
      expect(find.text(name), findsOneWidget, reason: name);
    }
    await t.tap(find.text('Atkinson Hyperlegible'));
    await t.pump();
    expect(c.style.font, 'atkinson');
    expect(c.style.overrideFont, isTrue);
    await t.tap(find.text("Book's own · Garamond"));
    await t.pump();
    expect(c.style.font, 'book');
    expect(c.style.overrideFont, isFalse);
    await t.pump(const Duration(seconds: 1));
  });
}
