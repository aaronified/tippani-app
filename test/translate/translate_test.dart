import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/harness/harness.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/screens/quote_screen.dart';
import 'package:tippani/translate/translate_service.dart';

import '../support/memory_library.dart';

/// A reader opens a quote in a language they do not read and asks for its translation. The server is a stand-in that
/// answers or refuses; what is checked is what the reader sees and what the quote keeps.
void main() {
  late MemoryLibrary lib;
  late Quote quote;
  final asked = <String>[];

  Future<void> open(
    WidgetTester tester, {
    required bool offered,
    String language = 'Bengali',
    Future<String> Function(String, String, String)? ask,
  }) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    asked.clear();
    lib = MemoryLibrary();
    quote = await lib.addQuote(
      QuoteDraft(text: 'অতি সন্ন্যাসীতে গাজন নষ্ট', language: language),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: TranslateScope(
          service: TranslateService(
            offered: () => offered,
            ask:
                ask ??
                (text, from, to) async {
                  asked.add('$from>$to');
                  return 'Too many ascetics spoil the festival';
                },
          ),
          child: QuoteScreen(
            store: lib,
            quoteId: quote.id,
            picker: _NoPicker(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    addTearDown(() => tester.pumpWidget(const SizedBox()));
  }

  testWidgets('pressing Translate fills the translation and keeps it', (
    tester,
  ) async {
    await open(tester, offered: true);
    await tester.tap(find.text('Translate'));
    await tester.pumpAndSettle();
    expect(asked, ['bn>en']);
    expect(find.text('Too many ascetics spoil the festival'), findsOneWidget);
    expect(
      (await lib.quote(quote.id))!.translation,
      'Too many ascetics spoil the festival',
    );
    expect(find.text('Translate'), findsNothing);
  });

  testWidgets('a server that does not offer translation draws no button', (
    tester,
  ) async {
    await open(tester, offered: false);
    expect(find.text('Translate'), findsNothing);
    expect(asked, isEmpty);
  });

  testWidgets('a language the app cannot name draws no button', (tester) async {
    await open(
      tester,
      offered: true,
      language: 'Old Bengali dialect of Sylhet',
    );
    expect(find.text('Translate'), findsNothing);
  });

  testWidgets('a busy translator says so and keeps the button', (tester) async {
    await open(
      tester,
      offered: true,
      ask: (_, _, _) async =>
          throw const TranslateException(TranslateFailure.busy),
    );
    await tester.tap(find.text('Translate'));
    await tester.pumpAndSettle();
    expect(
      find.text('The translator is busy. Try again shortly.'),
      findsOneWidget,
    );
    expect(find.text('Translate'), findsOneWidget);
    expect((await lib.quote(quote.id))!.translation, '');
  });

  test('a language typed as a code or as a name is understood', () {
    expect(languageCode('bn'), 'bn');
    expect(languageCode('Bengali'), 'bn');
    expect(languageCode(' Hindi '), 'hi');
    expect(languageCode('pt-BR'), 'pt');
    expect(languageCode('Klingon pidgin'), isNull);
    expect(targetLanguage('bn', 'bn'), 'en');
    expect(targetLanguage('fr', 'bn'), 'bn');
  });
}

class _NoPicker implements BackupPicker {
  @override
  Future<bool> save(String fileName, Uint8List bytes) async => false;
  @override
  Future<PickedFile?> pick() async => null;
}
