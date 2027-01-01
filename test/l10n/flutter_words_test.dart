// Flutter's own words (ADR-0154): the text selection menu, the Back button's tooltip and what else the framework says
// follow the app's language, and the numbers stay in Western digits, as the app writes them.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/app.dart';
import 'package:tippani/app_controller.dart';
import 'package:tippani/harness/harness.dart';
import 'package:tippani/l10n/l10n.dart';
import 'package:tippani/settings/settings_store.dart';

import '../support/memory_library.dart';

/// The date the picker last gave back.
DateTime? picked;

/// The app as it opens, in [code], with a page over it that has a Back button and a box of words.
Future<L10n> openPage(WidgetTester t, String code) async {
  t.view.physicalSize = const Size(800, 1600);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  late L10n l10n;
  late Harness harness;
  late AppController controller;
  await t.runAsync(() async {
    SharedPreferences.setMockInitialValues({});
    final store = SettingsStore(
      await SharedPreferences.getInstance(),
      MemoryTokenVault(),
    );
    controller = AppController(store);
    await controller.load();
    l10n = L10n(deviceLanguage: code)..use(code);
    await l10n.loaded;
    harness = Harness.fake(
      store,
      controller: controller,
      library: MemoryLibrary(),
      l10n: l10n,
    );
  });
  Tr.current = l10n;
  addTearDown(() => Tr.current = null);
  await t.pumpWidget(TippaniApp(controller: controller, harness: harness));
  await t.pumpAndSettle();
  Navigator.of(t.element(find.byType(Shell))).push(
    MaterialPageRoute<void>(
      builder: (context) => Scaffold(
        appBar: AppBar(),
        body: Column(
          children: [
            const TextField(),
            TextButton(
              onPressed: () async => picked = await showDatePicker(
                context: context,
                initialDate: DateTime(2026, 12, 26),
                firstDate: DateTime(2000),
                lastDate: DateTime(2027),
              ),
              child: const Text('date'),
            ),
          ],
        ),
      ),
    ),
  );
  await t.pumpAndSettle();
  return l10n;
}

Future<void> selectWords(WidgetTester t) async {
  await t.enterText(find.byType(TextField), 'Walden pond');
  await t.pumpAndSettle();
  await t.longPressAt(
    t.getTopLeft(find.byType(EditableText)) + const Offset(10, 10),
  );
  await t.pumpAndSettle();
}

void main() {
  for (final (code, back, copy, all, cancel, ok) in [
    ('en', 'Back', 'Copy', 'Select all', 'Cancel', 'OK'),
    ('bn', 'ফিরে যান', 'কপি করুন', 'সব বেছে নিন', 'বাতিল করুন', 'ঠিক আছে'),
  ]) {
    testWidgets(
      '$code: Back and the selection menu speak the app\'s language',
      (t) async {
        await openPage(t, code);
        expect(find.byTooltip(back), findsOneWidget);
        await selectWords(t);
        expect(find.text(copy), findsOneWidget);
        expect(find.text(all), findsOneWidget);
      },
    );

    testWidgets('$code: the date picker speaks it too, in Western digits, and '
        'takes a date typed in them', (t) async {
      picked = null;
      await openPage(t, code);
      await t.tap(find.text('date'));
      await t.pumpAndSettle();
      expect(find.text(cancel), findsOneWidget);
      expect(find.text('26'), findsOneWidget);
      expect(find.textContaining(RegExp('[০-৯]')), findsNothing);
      // the pencil: type the date instead
      await t.tap(find.byIcon(Icons.edit_outlined));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField).last, '3/3/2026');
      await t.tap(find.text(ok));
      await t.pumpAndSettle();
      expect(picked, DateTime(2026, 3, 3));
    });
  }

  testWidgets('the words change when the app\'s language does', (t) async {
    final l10n = await openPage(t, 'en');
    expect(find.byTooltip('Back'), findsOneWidget);
    await t.runAsync(() async {
      l10n.use('bn');
      await l10n.loaded;
    });
    await t.pumpAndSettle();
    expect(find.byTooltip('ফিরে যান'), findsOneWidget);
    expect(find.byTooltip('Back'), findsNothing);
  });

  testWidgets('a language Flutter has no words for, or one written right to '
      'left, keeps them English and the app unturned', (t) async {
    for (final code in ['tlh', 'ar']) {
      await openPage(t, code);
      expect(find.byTooltip('Back'), findsOneWidget, reason: code);
      expect(
        Directionality.of(t.element(find.byType(TextField))),
        TextDirection.ltr,
        reason: code,
      );
      await t.pumpWidget(const SizedBox());
    }
  });
}
