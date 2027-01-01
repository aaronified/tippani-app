import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/app_controller.dart';
import 'package:tippani/library/cover_cache.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/people/people_console.dart';
import 'package:tippani/people/people_directory.dart';
import 'package:tippani/people/people_service.dart';
import 'package:tippani/screens/anthology_tools.dart';
import 'package:tippani/screens/person_screen.dart';
import 'package:tippani/screens/quote_form_screen.dart';
import 'package:tippani/screens/shelf_card.dart';
import 'package:tippani/settings/settings_store.dart';
import 'package:tippani/tools/work_details_source.dart';
import 'package:tippani/tools/work_edit_service.dart';
import 'package:tippani/widgets/date_field.dart';

import '../support/fake_anthologies.dart';
import '../support/fake_server.dart';
import '../support/memory_library.dart';
import '../support/tick.dart';

/// A reader gives a date: a birth, a quote's day, a day a book was finished. Every one is taken by the same field, which
/// accepts figures and dividers, has a calendar that goes before the common era, and keeps what it was not asked to
/// change.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  /// The person page of a record born and died as given, over a fake server.
  Future<FakeServer> person(
    WidgetTester tester, {
    String born = '',
    String died = '',
  }) async {
    tester.view.physicalSize = const Size(800, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late FakeServer server;
    late AppController controller;
    late PairedPeopleDirectory directory;
    await tester.runAsync(() async {
      SharedPreferences.setMockInitialValues({
        'server_url': 'https://q.example.org',
      });
      server = FakeServer();
      controller = AppController(
        SettingsStore(
          await SharedPreferences.getInstance(),
          MemoryTokenVault(),
        ),
        clientFactory: server.factory,
      );
      await controller.load();
      await controller.pair('ABCD2345', 'My phone');
      final dir = await Directory.systemTemp.createTemp('tippani_date');
      addTearDown(() async {
        try {
          await dir.delete(recursive: true);
        } on FileSystemException {
          // Windows may still hold a file
        }
      });
      server.people['author'] = [
        {'id': 3, 'name': 'Plato', 'image_path': ''},
      ];
      server.personDetails[3] = {
        'id': 3,
        'name': 'Plato',
        'kinds': ['author'],
        'bio': 'Wrote dialogues.',
        'born': born,
        'died': died,
        'links': '',
        'note': 'n',
        'aliases': ['Aristocles'],
        'credits': [],
        'roles': [],
        'lines': [],
      };
      directory = PairedPeopleDirectory(
        controller,
        CoverCache(controller, folder: Directory('${dir.path}/covers')),
        folder: Directory('${dir.path}/people'),
      );
      await directory.ready();
    });
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, page) => PeopleDirectoryScope(
          directory: directory,
          child: PeopleServiceScope(
            service: PairedPeopleService(controller),
            child: PeopleConsoleScope(
              console: PairedPeopleConsole(controller),
              child: page!,
            ),
          ),
        ),
        home: Scaffold(
          body: PersonScreen(id: 3, name: 'Plato', onFilter: (_) {}),
        ),
      ),
    );
    await _until(tester, find.text('Born'));
    final folded = find.text('Show empty fields');
    if (folded.evaluate().isNotEmpty) {
      await tester.tap(folded);
      await tester.pumpAndSettle();
    }
    return server;
  }

  Finder row(String key) => find.byKey(ValueKey(key));
  Finder boxOf(String key) =>
      find.descendant(of: row(key), matching: find.byType(TextField));
  String typed(WidgetTester t, String key) =>
      t.widget<TextField>(boxOf(key)).controller!.text;
  bool armed(WidgetTester t, String label) {
    final button = t.widget<IconButton>(
      find.ancestor(
        of: find.byTooltip('Save $label'),
        matching: find.byType(IconButton),
      ),
    );
    return button.style?.backgroundColor?.resolve({}) != null;
  }

  Future<void> edit(WidgetTester t, String label) async {
    await t.tap(find.byTooltip('Edit $label'));
    await t.pumpAndSettle();
  }

  Future<void> tick(WidgetTester t, String label) async {
    await t.tap(find.byTooltip('Save $label'));
    await t.pump();
    await _settle(t);
    await t.pumpAndSettle();
  }

  List<Object?> sent(FakeServer s, String field) => [
    for (final (_, body) in s.personWrites)
      if ((body as Map).containsKey(field)) body[field],
  ];

  testWidgets('a year in the thousands before the common era is written as a '
      'year, with no comma', (t) async {
    await person(t, born: '-1900');
    expect(find.text('1900 BCE'), findsWidgets);
  });

  group('born and died', () {
    testWidgets('only figures and dividers can be typed', (t) async {
      final server = await person(t);
      await edit(t, 'Born');
      await t.enterText(boxOf('person-born'), 'c. kkk1881');
      await t.pump();
      expect(typed(t, 'person-born'), '1881');
      await tick(t, 'Born');
      expect(sent(server, 'born'), ['1881']);
    });

    testWidgets('a rough year before the common era is two switches, and is '
        'read back in words', (t) async {
      final server = await person(t);
      await edit(t, 'Born');
      await t.enterText(boxOf('person-born'), '375');
      await t.tap(find.text('BCE'));
      await t.tap(find.text('Circa'));
      await t.pump();
      await tick(t, 'Born');
      expect(sent(server, 'born'), ['c. -0375']);
      expect(
        find.descendant(
          of: row('person-born'),
          matching: find.text('c. 375 BCE'),
        ),
        findsOneWidget,
      );
      // and the line under the name says it the same way, once the page has read the record again
      final said = find.text('c. 375 BCE');
      for (var i = 0; i < 40 && said.evaluate().length < 2; i++) {
        await _settle(t);
      }
      expect(said, findsNWidgets(2));
    });

    testWidgets('a day that never was is refused, saying why, and the field '
        'stays open', (t) async {
      final server = await person(t);
      await edit(t, 'Born');
      await t.enterText(boxOf('person-born'), '31/02/1900');
      await t.pump();
      await tick(t, 'Born');
      expect(find.text('February 1900 has no day 31.'), findsOneWidget);
      expect(boxOf('person-born'), findsOneWidget);
      expect(sent(server, 'born'), isEmpty);
      await t.enterText(boxOf('person-born'), '29/02/1896');
      await t.pump();
      await tick(t, 'Born');
      expect(sent(server, 'born'), ['1896-02-29']);
      expect(find.text('29 February 1896'), findsWidgets);
    });

    testWidgets('29 February before the common era goes by the year\'s own '
        'number, as the server counts it', (t) async {
      final server = await person(t);
      await edit(t, 'Born');
      await t.tap(find.text('BCE'));
      await t.enterText(boxOf('person-born'), '29/02/5');
      await t.pump();
      await tick(t, 'Born');
      expect(find.text('February 5 BCE has no day 29.'), findsOneWidget);
      expect(sent(server, 'born'), isEmpty);
      await t.enterText(boxOf('person-born'), '29/02/4');
      await t.pump();
      await tick(t, 'Born');
      expect(sent(server, 'born'), ['-0004-02-29']);
    });

    for (final (kept, shown, box) in [
      ('c. 1881', 'c. 1881', '1881'),
      ('384 BCE', '384 BCE', '384'),
      ('c. 384 BCE', 'c. 384 BCE', '384'),
      ('-375', '375 BCE', '375'),
      ('-0375', '375 BCE', '375'),
      ('10/11/1938', '10 November 1938', '10/11/1938'),
      ('1938-11-10', '10 November 1938', '10/11/1938'),
    ]) {
      testWidgets('"$kept" reads "$shown", and opening it and ticking rewrites '
          'nothing', (t) async {
        final server = await person(t, born: kept);
        expect(
          find.descendant(of: row('person-born'), matching: find.text(shown)),
          findsOneWidget,
        );
        await edit(t, 'Born');
        expect(typed(t, 'person-born'), box);
        expect(armed(t, 'Born'), isFalse);
        await tick(t, 'Born');
        expect(sent(server, 'born'), isEmpty);
      });
    }

    testWidgets('the tick lights only for a real change', (t) async {
      await person(t, born: '1938-11-10');
      await edit(t, 'Born');
      await t.enterText(boxOf('person-born'), '1938-11-10');
      await t.pump();
      expect(
        armed(t, 'Born'),
        isFalse,
        reason: 'the same day, typed otherwise',
      );
      await t.enterText(boxOf('person-born'), '11/11/1938');
      await t.pump();
      expect(armed(t, 'Born'), isTrue);
      await t.enterText(boxOf('person-born'), '10/11/1938');
      await t.tap(find.text('Circa'));
      await t.pump();
      expect(armed(t, 'Born'), isTrue);
    });

    testWidgets('a value no date can be made of is shown as kept, and only the '
        'reader changes it', (t) async {
      final server = await person(t, born: 'Third Age 2968');
      expect(find.text('Third Age 2968'), findsWidgets);
      await edit(t, 'Born');
      expect(find.textContaining('Kept as “Third Age 2968”'), findsOneWidget);
      expect(armed(t, 'Born'), isFalse);
      await tick(t, 'Born');
      expect(sent(server, 'born'), isEmpty);
      await edit(t, 'Born');
      await t.tap(find.text('Remove Third Age 2968'));
      await t.pump();
      expect(armed(t, 'Born'), isTrue);
      await tick(t, 'Born');
      expect(sent(server, 'born'), ['']);
    });
  });

  group('the wheels', () {
    testWidgets('a reader may stop at a year, a month or a day', (t) async {
      for (final (stop, box) in [
        ('year', '1938'),
        ('month', '11/1938'),
        ('day', '10/11/1938'),
      ]) {
        await person(t);
        await edit(t, 'Born');
        await t.enterText(boxOf('person-born'), '1938');
        await t.tap(find.byTooltip('Pick Born'));
        await t.pumpAndSettle();
        if (stop == 'year') {
          await t.tap(find.byTooltip('Use 1938'));
        } else {
          await spin(t, 'Month', 11);
          if (stop == 'month') {
            await t.tap(find.byTooltip('Use November 1938'));
          } else {
            await spin(t, 'Day', 10);
            await t.tap(find.byTooltip('Use 10 November 1938'));
          }
        }
        await t.pumpAndSettle();
        expect(typed(t, 'person-born'), box, reason: stop);
        await t.pumpWidget(const SizedBox());
      }
    });

    testWidgets('they go before the common era', (t) async {
      final server = await person(t);
      await edit(t, 'Born');
      await t.enterText(boxOf('person-born'), '3/375');
      await t.tap(find.byTooltip('Pick Born'));
      await t.pumpAndSettle();
      await t.tap(within(find.text('BCE')));
      await t.pumpAndSettle();
      expect(find.text('March 375 BCE'), findsOneWidget);
      await spin(t, 'Day', 15);
      await t.tap(find.byTooltip('Use 15 March 375 BCE'));
      await t.pumpAndSettle();
      await tick(t, 'Born');
      expect(sent(server, 'born'), ['-0375-03-15']);
      expect(find.text('15 March 375 BCE'), findsWidgets);
    });

    testWidgets(
      'they end in the tick and the cross: the tick lights once the '
      'wheels say a date the box does not hold, and the cross keeps the box',
      (t) async {
        await person(t);
        await edit(t, 'Born');
        await t.enterText(boxOf('person-born'), '1938');
        await t.tap(find.byTooltip('Pick Born'));
        await t.pumpAndSettle();
        expect(within(find.byType(FilledButton)), findsNothing);
        expect(within(find.text('Cancel')), findsNothing);
        expect(tickLit(t, find.byTooltip('Use 1938')), isFalse);
        await spin(t, 'Month', 11);
        expect(tickLit(t, find.byTooltip('Use November 1938')), isTrue);
        await spin(t, 'Month', -11);
        expect(tickLit(t, find.byTooltip('Use 1938')), isFalse);
        await t.tap(within(find.text('Circa')));
        await t.pumpAndSettle();
        expect(tickLit(t, find.byTooltip('Use c. 1938')), isTrue);
        await t.tap(within(find.byTooltip('Cancel')));
        await t.pumpAndSettle();
        expect(find.byType(Dialog), findsNothing);
        expect(typed(t, 'person-born'), '1938');
        // an empty box holds no date, so whatever the wheels open on is one to use
        await t.enterText(boxOf('person-born'), '');
        await t.tap(find.byTooltip('Pick Born'));
        await t.pumpAndSettle();
        expect(tickLit(t, useTick), isTrue);
      },
    );

    testWidgets('an empty field reaches any year from the wheels alone', (
      t,
    ) async {
      await person(t);
      await edit(t, 'Born');
      final year = DateTime.now().year;
      await t.tap(find.byTooltip('Pick Born'));
      await t.pumpAndSettle();
      await t.tap(within(find.text('BCE')));
      await t.pumpAndSettle();
      await spin(t, 'Century', 3 - year ~/ 100);
      await spin(t, 'Decade', 1 - year ~/ 10 % 10);
      await spin(t, 'Year', 0 - year % 10);
      await t.tap(find.byTooltip('Use 310 BCE'));
      await t.pumpAndSettle();
      expect(typed(t, 'person-born'), '310');
    });
  });

  group('each wheel', () {
    /// A date box by itself, holding [date], with its wheels open.
    Future<DateController> open(
      WidgetTester t,
      DateSpec spec, [
      String date = '',
    ]) async {
      final c = DateController(spec, date: date);
      addTearDown(c.dispose);
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DateBox(controller: c, label: 'Born'),
          ),
        ),
      );
      await t.tap(find.byTooltip('Pick Born'));
      await t.pumpAndSettle();
      return c;
    }

    Future<void> use(WidgetTester t, String words) async {
      await t.tap(within(find.byTooltip('Use $words')));
      await t.pumpAndSettle();
    }

    testWidgets('takes a tap on a row as well as a turn', (t) async {
      final c = await open(t, DateSpec.lived, '1938-11-10');
      await t.tap(find.descendant(of: wheel('Day'), matching: find.text('12')));
      await t.pumpAndSettle();
      await use(t, '12 November 1938');
      expect(c.text.text, '12/11/1938');
    });

    testWidgets('"—" drops the day, or the month and the day', (t) async {
      await open(t, DateSpec.lived, '1938-11-10');
      await spin(t, 'Day', -10);
      expect(within(find.byTooltip('Use November 1938')), findsOneWidget);
      await spin(t, 'Day', 10);
      await spin(t, 'Month', -11);
      expect(within(find.byTooltip('Use 1938')), findsOneWidget);
    });

    testWidgets('keeps a real day as the month and the year change', (t) async {
      await open(t, DateSpec.lived, '2024-01-31');
      await spin(t, 'Month', 1);
      expect(within(find.byTooltip('Use 29 February 2024')), findsOneWidget);
      await spin(t, 'Year', 1);
      expect(within(find.byTooltip('Use 28 February 2025')), findsOneWidget);
    });

    testWidgets('has no year 0: with century and decade at 0 the year starts '
        'at 1', (t) async {
      await open(t, DateSpec.lived, '100');
      Finder zero() =>
          find.descendant(of: wheel('Year'), matching: find.text('0'));
      expect(zero(), findsOneWidget);
      // 100, and the century is turned to 00
      await spin(t, 'Century', -1);
      expect(within(find.byTooltip('Use 1')), findsOneWidget);
      expect(zero(), findsNothing);
      await spin(t, 'Century', 1);
      expect(within(find.byTooltip('Use 101')), findsOneWidget);
      expect(zero(), findsOneWidget);
    });

    testWidgets('turns a year of 0 into 1 when the decade takes it there', (
      t,
    ) async {
      await open(t, DateSpec.lived, '10');
      await spin(t, 'Decade', -1);
      expect(within(find.byTooltip('Use 1')), findsOneWidget);
    });

    testWidgets('of a reading date offers nothing from the future, no year '
        'under 1000, and no era or Circa', (t) async {
      final c = await open(t, DateSpec.read);
      final now = DateTime.now();
      final limit = DateTime(now.year, now.month, now.day + 1);
      expect(within(find.text('BCE')), findsNothing);
      expect(within(find.text('Circa')), findsNothing);
      // far past either end of the wheels
      await spin(t, 'Century', 40);
      await spin(t, 'Decade', 9);
      await spin(t, 'Year', 9);
      expect(within(find.byTooltip('Use ${limit.year}')), findsOneWidget);
      await spin(t, 'Month', 13);
      await spin(t, 'Day', 32);
      await t.tap(within(useTick));
      await t.pumpAndSettle();
      expect(DateSpec.read.refusal(c.value!), isNull);
      expect(
        c.date,
        '${limit.year}-${'${limit.month}'.padLeft(2, '0')}-'
        '${'${limit.day}'.padLeft(2, '0')}',
      );
      await t.tap(find.byTooltip('Pick Born'));
      await t.pumpAndSettle();
      await spin(t, 'Century', -40);
      await spin(t, 'Decade', -9);
      await spin(t, 'Year', -9);
      await spin(t, 'Month', -13);
      expect(within(find.byTooltip('Use 1000')), findsOneWidget);
    });

    testWidgets('of a year alone is one of three', (t) async {
      final c = await open(t, DateSpec.searchYear, '1990');
      expect(find.byType(ListWheelScrollView), findsNWidgets(3));
      expect(within(find.text('Month')), findsNothing);
      expect(within(find.text('Circa')), findsNothing);
      await spin(t, 'Decade', -1);
      await use(t, '1980');
      expect(c.text.text, '1980');
    });

    testWidgets('of a whole date has no "—"', (t) async {
      await open(t, DateSpec.saved, '2025-03-04');
      expect(within(find.text('—')), findsNothing);
      await spin(t, 'Day', -40);
      await spin(t, 'Month', -13);
      expect(within(find.byTooltip('Use 1 January 2025')), findsOneWidget);
    });

    testWidgets('steps up and down for a screen reader, and says where it is', (
      t,
    ) async {
      final handle = t.ensureSemantics();
      final c = await open(t, DateSpec.lived, '1938-11');
      expect(
        t.getSemantics(wheelSpoken('Month')),
        isSemantics(
          label: 'Month',
          value: 'November',
          increasedValue: 'December',
          decreasedValue: 'October',
          hasIncreaseAction: true,
          hasDecreaseAction: true,
        ),
      );
      expect(
        t.getSemantics(wheelSpoken('Day')),
        isSemantics(label: 'Day', value: 'No day', increasedValue: '1'),
      );
      t.semantics.increase(find.semantics.byLabel('Month'));
      await t.pumpAndSettle();
      t.semantics.increase(find.semantics.byLabel('Day'));
      await t.pumpAndSettle();
      t.semantics.decrease(find.semantics.byLabel('Year'));
      await t.pumpAndSettle();
      await use(t, '1 December 1937');
      expect(c.text.text, '01/12/1937');
      handle.dispose();
    });

    testWidgets('counts where it is when Use is pressed before it stops', (
      t,
    ) async {
      final c = await open(t, DateSpec.lived, '1934');
      final finger = await t.startGesture(t.getCenter(wheel('Year')));
      await finger.moveBy(const Offset(0, -20));
      await finger.moveBy(const Offset(0, -88));
      await t.pump();
      await t.tap(within(useTick));
      await t.pumpAndSettle();
      await finger.up();
      expect(c.text.text, '1936');
    });

    testWidgets('moves without motion where the reader has asked for none', (
      t,
    ) async {
      t.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(t.platformDispatcher.clearAllTestValues);
      await open(t, DateSpec.lived, '1934');
      Finder row(String n) =>
          find.descendant(of: wheel('Year'), matching: find.text(n));
      final middle = t.getCenter(row('4'));
      await t.tap(row('6'));
      await t.pump();
      await t.pump();
      expect(t.getCenter(row('6')).dy, closeTo(middle.dy, 1));
      expect(t.binding.hasScheduledFrame, isFalse);
    });
  });

  testWidgets('a quote said before the common era is kept in the server\'s '
      'form', (t) async {
    t.view.physicalSize = const Size(800, 3200);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final lib = MemoryLibrary();
    await t.pumpWidget(MaterialApp(home: QuoteFormScreen(store: lib)));
    await t.pumpAndSettle();
    await t.tap(find.text('Kind'));
    await t.pumpAndSettle();
    await t.tap(find.text('Letter').last);
    await t.pumpAndSettle();
    await t.enterText(
      find.widgetWithText(TextField, 'The words'),
      'Carthage must be destroyed.',
    );
    await t.enterText(find.widgetWithText(TextField, 'Date'), '150');
    await t.tap(find.text('BCE'));
    await t.tap(find.text('Circa'));
    await t.pump();
    await t.tap(find.byTooltip('Save'));
    await t.pumpAndSettle();
    final said = (await lib.quotes()).single.kindFields;
    expect((said.occasionDate, said.occasionCirca), ('-0150', true));
  });

  testWidgets('a read takes a month, with no era and no Circa, and nothing '
      'from the future', (t) async {
    t.view.physicalSize = const Size(800, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final edit = _Edit();
    await t.pumpWidget(
      MaterialApp(
        home: DetailsScope(
          source: _Source(),
          child: WorkEditScope(
            service: edit,
            child: Scaffold(
              body: SingleChildScrollView(
                child: ShelfCard(
                  work: _read,
                  store: MemoryLibrary(),
                  onChanged: () {},
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    // the dates are words, not the server's digits
    expect(find.text('3 January 2016'), findsOneWidget);
    expect(find.text('2016-01-28'), findsNothing);
    await t.tap(find.byTooltip('Edit Started'));
    await t.pumpAndSettle();
    expect(find.text('BCE'), findsNothing);
    expect(find.text('Circa'), findsNothing);
    final box = find.byType(TextField);
    await t.enterText(box, '1/1/2999');
    await t.tap(find.byTooltip('Save Started'));
    await t.pumpAndSettle();
    expect(find.text('That day has not come yet.'), findsOneWidget);
    expect(edit.writes, isEmpty);
    await t.enterText(box, '12/2015');
    await t.tap(find.byTooltip('Save Started'));
    await t.pumpAndSettle();
    expect(edit.writes, [('2015-12', '2016-01-28')]);
  });

  testWidgets('a fill by the days quotes were saved takes whole dates, typed '
      'day first', (t) async {
    t.view.physicalSize = const Size(900, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final service = FakeAnthologies();
    final a = service.seed('Openings');
    final asked = 'scope=all&added_from=2026-02-01';
    service.fills[asked] = const [];
    await t.pumpWidget(
      MaterialApp(
        home: FillScreen(service: service, anthology: a),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('Saved between'));
    await t.pump();
    final from = find.widgetWithText(TextField, 'From');
    FilledButton fill() =>
        t.widget(find.widgetWithText(FilledButton, 'Fill now'));
    await t.enterText(from, '2/2026');
    await t.pump();
    expect(fill().onPressed, isNull, reason: 'a month is not a day');
    await t.enterText(from, '1/2/2026');
    await t.pump();
    await t.tap(find.text('Preview'));
    await t.pumpAndSettle();
    expect(find.text('Nothing matches.'), findsOneWidget);
  });

  testWidgets('on a small phone at twice the text the wheels keep Cancel and '
      'Use in sight, and draw every number one size', (t) async {
    t.view.physicalSize = const Size(360, 640);
    t.view.devicePixelRatio = 1;
    t.view.padding = const FakeViewPadding(top: 24, bottom: 48);
    t.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearAllTestValues);
    final c = DateController(DateSpec.lived, date: 'c. 1938-11-10');
    addTearDown(c.dispose);
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: DateBox(controller: c, label: 'Born'),
          ),
        ),
      ),
    );
    await t.tap(find.byTooltip('Pick Born'));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    // no scrolling has been done
    expect(within(find.byTooltip('Cancel')).hitTestable(), findsOneWidget);
    expect(
      within(find.byTooltip('Use c. 10 November 1938')).hitTestable(),
      findsOne,
    );
    for (final name in ['Day', 'Month', 'Century', 'Decade', 'Year']) {
      expect(wheel(name).hitTestable(), findsOneWidget, reason: name);
    }
    double drawn(String name, String row) => t
        .getRect(find.descendant(of: wheel(name), matching: find.text(row)))
        .height;
    final one = drawn('Day', '10');
    expect(drawn('Month', 'Nov'), closeTo(one, 0.01));
    expect(drawn('Century', '19'), closeTo(one, 0.01));
    expect(drawn('Year', '8'), closeTo(one, 0.01));
    // and the switches are at most a scroll away, with the answers still there
    await t.ensureVisible(within(find.text('Circa')));
    await t.pumpAndSettle();
    expect(within(find.text('Circa')).hitTestable(), findsOneWidget);
    expect(within(find.byTooltip('Cancel')).hitTestable(), findsOneWidget);
    await spin(t, 'Year', 1);
    expect(t.takeException(), isNull);
  });
}

/// What is in the picker.
Finder within(Finder what) =>
    find.descendant(of: find.byType(Dialog), matching: what);

/// The wheels' tick, whatever date its name says: "Use" and the date in words.
final Finder useTick = find.byWidgetPredicate(
  (w) => w is Tooltip && (w.message ?? '').startsWith('Use '),
  description: 'the tick named "Use" and a date',
);

/// The wheel under the heading [name].
Finder wheel(String name) => find.descendant(
  of: find
      .ancestor(of: within(find.text(name)), matching: find.byType(Column))
      .first,
  matching: find.byType(ListWheelScrollView),
);

/// The same wheel as a screen reader meets it.
Finder wheelSpoken(String name) =>
    find.ancestor(of: wheel(name), matching: find.byType(Semantics)).first;

/// Turns the wheel [name] by [rows], each as tall as a row at the reader's own text size or larger: down the list when
/// positive. A turn past either end stops there.
Future<void> spin(WidgetTester t, String name, int rows) async {
  final extent = t.widget<ListWheelScrollView>(wheel(name)).itemExtent;
  await t.drag(wheel(name), Offset(0, -rows * extent));
  await t.pumpAndSettle();
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 30)),
    );
    await tester.pump();
  }
}

Future<void> _until(WidgetTester tester, Finder what) async {
  for (var i = 0; i < 40 && what.evaluate().isEmpty; i++) {
    await _settle(tester);
  }
}

final _read = Work(
  id: 1,
  kind: WorkKind.book,
  title: 'Walden',
  creator: 'Thoreau',
  year: 1854,
  language: '',
  createdAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
  serverId: 3,
  details: const WorkDetails(
    status: 'completed',
    reads: [
      ReadEntry(
        id: 11,
        startedAt: '2016-01-03',
        finishedAt: '2016-01-28',
        outcome: 'finished',
      ),
    ],
  ),
);

class _Source extends Fake implements WorkDetailsSource {
  @override
  Future<WorkDetails?> fetch(Work work) async => null;
}

class _Edit extends Fake implements WorkEditService {
  final writes = <(String, String)>[];

  @override
  bool get available => true;

  @override
  Future<void> updateRead(
    int id, {
    required String startedAt,
    required String finishedAt,
    required String outcome,
  }) async => writes.add((startedAt, finishedAt));
}
