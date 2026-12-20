import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/l10n/l10n.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/listen/listen_scope.dart';
import 'package:tippani/listen/mirror/edition_store.dart';
import 'package:tippani/screens/checks_screen.dart';

import '../support/memory_library.dart';

void main() {
  late MemoryLibrary library;
  late MemoryEditionStore editions;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    library = MemoryLibrary();
    editions = MemoryEditionStore();
  });

  Future<void> open(WidgetTester t) async {
    await t.pumpWidget(
      L10nScope(
        l10n: L10n(deviceLanguage: 'en'),
        child: ListenScope(
          kit: null,
          editions: editions,
          child: MaterialApp(home: ChecksScreen(library: library)),
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.textContaining('Duplicates'));
    await t.pumpAndSettle();
  }

  testWidgets('at 150% text on a small phone both answers stay on the card', (
    t,
  ) async {
    t.view.physicalSize = const Size(360, 1400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await library.addWork(const WorkDraft(title: 'Walden'));
    await library.addWork(const WorkDraft(title: 'Walden'));
    await t.pumpWidget(
      L10nScope(
        l10n: L10n(deviceLanguage: 'en'),
        child: ListenScope(
          kit: null,
          editions: editions,
          child: MaterialApp(
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: const TextScaler.linear(1.5)),
              child: child!,
            ),
            home: ChecksScreen(library: library),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.ensureVisible(find.textContaining('Duplicates'));
    await t.pumpAndSettle();
    await t.tap(find.textContaining('Duplicates'));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    final merge = t.getRect(find.text('Merge into the chosen one'));
    expect(merge.right, lessThanOrEqualTo(360));
  });

  testWidgets('says so when no two works are alike', (t) async {
    await library.addWork(const WorkDraft(title: 'Walden', creator: 'Thoreau'));
    await open(t);
    expect(find.text('No duplicates'), findsOneWidget);
  });

  testWidgets('"Not duplicates" removes the pair and keeps both works', (
    t,
  ) async {
    final a = await library.addWork(const WorkDraft(title: 'Walden'));
    final b = await library.addWork(const WorkDraft(title: 'Walden'));
    await open(t);
    expect(find.text('Merge into the chosen one'), findsOneWidget);
    await t.tap(find.text('Not duplicates').last);
    await t.pumpAndSettle();
    expect(find.text('No duplicates'), findsOneWidget);
    expect(await library.work(a.id), isNotNull);
    expect(await library.work(b.id), isNotNull);
  });

  testWidgets('lists a pair, and merging keeps the chosen one', (t) async {
    final plain = await library.addWork(
      const WorkDraft(title: 'Walden', creator: 'Thoreau'),
    );
    final audio = await library.addWork(
      const WorkDraft(title: 'Walden', creator: 'Thoreau'),
    );
    await editions.put(
      Edition(
        workId: audio.id,
        type: EditionType.audio,
        sourceId: 'abs',
        remoteId: 'li-1',
      ),
    );
    await library.addQuote(QuoteDraft(text: 'simplify', workId: plain.id));
    await open(t);
    expect(find.text('Walden · Thoreau'), findsNWidgets(2));
    expect(find.textContaining('Audiobook'), findsOneWidget);
    // the one with a quote is suggested; choose the audiobook one instead
    await t.tap(find.byType(RadioListTile<int>).last);
    await t.pumpAndSettle();
    await t.tap(find.text('Merge into the chosen one'));
    await t.pumpAndSettle();
    expect(await library.work(plain.id), isNotNull, reason: 'asked first');
    await t.tap(find.widgetWithText(FilledButton, 'Merge'));
    await t.pumpAndSettle();
    expect(await library.work(plain.id), isNull);
    expect(await library.work(audio.id), isNotNull);
    expect((await library.quotes(workId: audio.id)).single.text, 'simplify');
    expect(find.text('No duplicates'), findsOneWidget);
  });
}
