import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/screens/quote_form_screen.dart';
import 'package:tippani/screens/work_form_screen.dart';
import 'package:tippani/theme/app_theme.dart';
import 'package:tippani/theme/tabler.dart';
import 'package:tippani/widgets/address_fields.dart';

import '../support/memory_library.dart';

// A reader fills in a form on a phone: every field's name, and the help under it, is printed whole, never cut to
// "Port (op…" or "if you want to…". This knows the screen: the words drawn and whether they were cut.

void main() {
  final theme = buildTheme(
    ColorScheme.fromSeed(seedColor: const Color(0xFFB4482D)),
  );

  Future<void> show(WidgetTester t, Widget home) async {
    t.view.physicalSize = const Size(360, 1400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(theme: theme, home: home));
    await t.pumpAndSettle();
  }

  void whole(WidgetTester t, String words) {
    final found = find.text(words);
    expect(found, findsOneWidget, reason: words);
    final paragraph = t.renderObject<RenderParagraph>(found);
    expect(paragraph.didExceedMaxLines, isFalse, reason: '$words was cut');
    expect(
      paragraph.size.width,
      greaterThanOrEqualTo(paragraph.getMaxIntrinsicWidth(double.infinity)),
      reason: '$words was squeezed',
    );
  }

  testWidgets('on a phone the server address form shows the Port label whole', (
    t,
  ) async {
    final c = AddressFieldsController();
    addTearDown(c.dispose);
    await show(
      t,
      Scaffold(
        body: Padding(
          padding: const EdgeInsets.all(16),
          child: AddressFields(controller: c),
        ),
      ),
    );
    whole(t, 'Port');
  });

  testWidgets(
    'on a small phone a long server address is all in sight, and Advanced looks as if it opens',
    (t) async {
      final c = AddressFieldsController();
      addTearDown(c.dispose);
      await show(
        t,
        Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: AddressFields(controller: c),
          ),
        ),
      );
      final host = find.byKey(const Key('address-host'));
      await t.enterText(host, 'tippani.example.org');
      await t.pumpAndSettle();
      // nothing of it is scrolled out of the field, sideways or up
      final scrolls = t.stateList<ScrollableState>(
        find.descendant(of: host, matching: find.byType(Scrollable)),
      );
      for (final s in scrolls) {
        expect(s.position.maxScrollExtent, 0);
      }
      expect(
        find.descendant(
          of: find.byKey(const Key('address-advanced')),
          matching: find.byIcon(Ti.chevronDown),
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets('on a phone a quote from a book shows Page or position whole', (
    t,
  ) async {
    final lib = MemoryLibrary();
    final work = await lib.addWork(const WorkDraft(title: 'Walden'));
    await show(t, QuoteFormScreen(store: lib, workId: work.id));
    whole(t, 'Page or position');
  });

  testWidgets('on a phone the help under a work\'s language is printed whole', (
    t,
  ) async {
    await show(t, WorkFormScreen(store: MemoryLibrary()));
    final help = find.textContaining('if you want to say');
    expect(help, findsOneWidget);
    expect(t.renderObject<RenderParagraph>(help).didExceedMaxLines, isFalse);
  });

  testWidgets(
    'at 150% text a new work\'s kinds are whole words, none broken over two lines',
    (t) async {
      t.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      t.view.physicalSize = const Size(412, 1400);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        MaterialApp(
          theme: theme,
          home: WorkFormScreen(store: MemoryLibrary()),
        ),
      );
      await t.pumpAndSettle();
      for (final kind in ['Book', 'Film', 'Show', 'Game', 'Other']) {
        final words = find.text(kind);
        if (words.evaluate().isEmpty) continue;
        final paragraph = t.renderObject<RenderParagraph>(words.first);
        expect(
          paragraph.size.width,
          greaterThanOrEqualTo(paragraph.getMaxIntrinsicWidth(double.infinity)),
          reason: '$kind broken over two lines',
        );
      }
      expect(find.text('Show'), findsOneWidget);
    },
  );

  testWidgets(
    'at 150% text Save at the top of a new quote keeps a margin from the edge of the screen',
    (t) async {
      t.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      final lib = MemoryLibrary();
      final work = await lib.addWork(const WorkDraft(title: 'Walden'));
      t.view.physicalSize = const Size(412, 1400);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        MaterialApp(
          theme: theme,
          home: QuoteFormScreen(store: lib, workId: work.id),
        ),
      );
      await t.pumpAndSettle();
      final save = find.descendant(
        of: find.byType(AppBar),
        matching: find.byTooltip('Save'),
      );
      expect(save, findsOneWidget);
      // Save is the tick; the cross after it is what stands nearest the edge, and keeps the margin too
      final last = find.descendant(
        of: find.byType(AppBar),
        matching: find.byTooltip('Cancel'),
      );
      expect(412 - t.getRect(save).right, greaterThanOrEqualTo(16));
      expect(412 - t.getRect(last).right, greaterThanOrEqualTo(16));
    },
  );
}
