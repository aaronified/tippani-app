import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/l10n/l10n.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/listen/listen_scope.dart';
import 'package:tippani/listen/mirror/edition_store.dart';
import 'package:tippani/screens/checks_screen.dart';
import 'package:tippani/screens/library_widgets.dart' show MonogramCover;
import 'package:tippani/theme/material_surface.dart';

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
    final merge = t.getRect(find.widgetWithText(OutlinedButton, 'Merge'));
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
    expect(find.widgetWithText(OutlinedButton, 'Merge'), findsOneWidget);
    await t.tap(find.text('Not duplicates').last);
    await t.pumpAndSettle();
    expect(find.text('No duplicates'), findsOneWidget);
    expect(await library.work(a.id), isNotNull);
    expect(await library.work(b.id), isNotNull);
  });

  testWidgets(
    'two works with one name are told apart by cover, year, kind and count',
    (t) async {
      final old = await library.addWork(
        const WorkDraft(title: 'Walden', creator: 'Thoreau', year: 1854),
      );
      await library.addWork(
        const WorkDraft(title: 'Walden', creator: 'Thoreau', year: 1997),
      );
      await library.addQuote(QuoteDraft(text: 'simplify', workId: old.id));
      await open(t);
      expect(find.text('1854 · Book · 1 quote'), findsOneWidget);
      expect(find.text('1997 · Book · 0 quotes'), findsOneWidget);
      final covers = find.byType(MonogramCover);
      expect(covers, findsNWidgets(2));
      final size = t.getSize(covers.first);
      expect(
        size.height,
        greaterThan(size.width),
        reason: 'a work is not round',
      );
    },
  );

  testWidgets('both answers share one row at the foot of a textured card', (
    t,
  ) async {
    t.view.physicalSize = const Size(412, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await library.addWork(const WorkDraft(title: 'Walden'));
    await library.addWork(const WorkDraft(title: 'Walden'));
    await open(t);
    final no = find.widgetWithText(TextButton, 'Not duplicates');
    final yes = find.widgetWithText(OutlinedButton, 'Merge');
    expect(t.getCenter(no).dy, t.getCenter(yes).dy);
    expect(t.getRect(no).right, lessThan(t.getRect(yes).left));
    expect(
      find.ancestor(of: yes, matching: find.byType(SurfaceCard)),
      findsOneWidget,
    );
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
    await t.tap(find.widgetWithText(OutlinedButton, 'Merge'));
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
