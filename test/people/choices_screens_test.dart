// A reader is asked which Bhagat Singh their quote means (ADR-0164): in Import and checks, and from the person's
// page. What they see and press, and what the server is told; a server without the feature is left as it was. Setup
// knows the fake server's records and the routes' answers, since those are the world the screens are drawn from.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/admin/admin_service.dart';
import 'package:tippani/api/offline_writes.dart';
import 'package:tippani/app_controller.dart';
import 'package:tippani/metadata/metadata_service.dart';
import 'package:tippani/people/choices.dart';
import 'package:tippani/people/people_console.dart';
import 'package:tippani/people/people_service.dart';
import 'package:tippani/screens/admin_jobs_screen.dart';
import 'package:tippani/screens/checks_screen.dart';
import 'package:tippani/screens/metadata_tools_screen.dart';
import 'package:tippani/screens/people_console_screen.dart';
import 'package:tippani/screens/person_screen.dart';
import 'package:tippani/settings/settings_store.dart';
import 'package:tippani/widgets/message_bar.dart';

import '../support/fake_admin.dart';
import '../support/fake_metadata.dart';
import '../support/fake_server.dart';

const _name = 'Bhagat Singh';

/// A question as the server answers it.
Map<String, Object?> _question(int id, {String state = 'waiting'}) => {
  'id': id,
  'name': _name,
  'kind': 'speaker',
  'state': state,
  'person_id': 5,
  'works': [
    {
      'kind': 'quote',
      'id': 1,
      'title': '',
      'media_type': '',
      'role': 'speaker',
      'cover': '',
      'quotes': 1,
      'quote': 'They may kill me, but they cannot kill my ideas.',
    },
  ],
  'options': state == 'none'
      ? <Object?>[]
      : [
          {
            'id': 1,
            'name': _name,
            'born': '1907',
            'died': '1931',
            'founded': '',
            'about': 'Indian revolutionary',
            'image': '',
            'signature': '',
            'works': ['Why I Am an Atheist', 'The Jail Notebook'],
            'works_total': 12,
            'sources': ['wikipedia', 'openlibrary'],
          },
          {
            'id': 2,
            'name': _name,
            'born': '1948',
            'died': '',
            'founded': '',
            'about': 'Indian actor',
            'image': '',
            'signature': '',
            'works': <Object?>[],
            'works_total': 0,
            'sources': ['wikidata'],
          },
        ],
  'link_kinds': ['wikipedia', 'wikidata', 'openlibrary'],
};

class _Rig {
  _Rig(this.server, this.controller, this.settings);
  final FakeServer server;
  final AppController controller;
  final SettingsStore settings;

  /// How often the way to the questions was taken.
  int opened = 0;

  late final choices = ServerChoices(
    controller,
    writes: OfflineWrites(controller, settings),
  );

  Widget app(Widget home) => MaterialApp(
    builder: (context, page) => PeopleChoicesScope(
      choices: choices,
      child: PeopleServiceScope(
        service: PairedPeopleService(controller),
        // the app's own message bar, which the pages stand above
        child: AppMessenger(child: page!),
      ),
    ),
    home: home,
  );
}

Future<_Rig> _rig(WidgetTester tester, {bool keeps = true}) async {
  tester.view.physicalSize = const Size(800, 3000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  return (await tester.runAsync(() async {
    SharedPreferences.setMockInitialValues({
      'server_url': 'https://q.example.org',
    });
    final server = FakeServer();
    if (keeps) server.keepsChoices();
    server.personDetails[5] = {
      'id': 5,
      'name': _name,
      'kinds': ['speaker'],
      'aliases': [],
      'credits': [],
      'roles': [],
      'lines': [],
    };
    final settings = SettingsStore(
      await SharedPreferences.getInstance(),
      MemoryTokenVault(),
    );
    final c = AppController(settings, clientFactory: server.factory);
    await c.load();
    await c.pair('ABCD2345', 'My phone');
    await c.refresh();
    return _Rig(server, c, settings);
  }))!;
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _press(WidgetTester tester, Finder what) async {
  await tester.ensureVisible(what);
  await tester.pump();
  await tester.tap(what);
  await _settle(tester);
}

/// Import and checks, on the People tab.
Future<void> _openChecks(WidgetTester tester, _Rig r) async {
  await tester.pumpWidget(r.app(const ChecksScreen()));
  await _settle(tester);
  await _press(tester, find.text('People'));
}

Future<void> _openPerson(WidgetTester tester, _Rig r) async {
  await tester.pumpWidget(
    r.app(PersonScreen(id: 5, name: _name, kind: 'speaker', onFilter: (_) {})),
  );
  await _settle(tester);
}

final _tick = find.byTooltip('Use this person');
final _cross = find.byTooltip('Leave it waiting');

void main() {
  group('Import and checks', () {
    testWidgets(
      'a waiting name is listed, spelt out and answered by choosing',
      (tester) async {
        final r = await _rig(tester);
        r.server.choices[40] = _question(40);
        await _openChecks(tester, r);

        expect(find.text(_name), findsOneWidget);
        expect(find.text('Speaker · Quotes without a work'), findsOneWidget);
        expect(find.text('2 possible'), findsOneWidget);
        // the tab counts it
        expect(
          find.descendant(of: find.byType(Badge), matching: find.text('1')),
          findsOneWidget,
        );

        await _press(tester, find.text(_name));
        expect(find.text('Which Bhagat Singh?'), findsOneWidget);
        expect(find.text('In your library · Speaker'), findsOneWidget);
        expect(find.textContaining('They may kill me'), findsOneWidget);
        expect(find.text('1907 – 1931'), findsOneWidget);
        expect(find.text('born 1948'), findsOneWidget);
        expect(find.text('Indian revolutionary'), findsOneWidget);
        expect(find.text('Why I Am an Atheist'), findsOneWidget);
        expect(find.text('Books · 2 of 12'), findsOneWidget);
        expect(find.text('Wikipedia · Open Library'), findsOneWidget);

        // nothing is chosen yet, so the tick does nothing and wears no count
        final count = find.descendant(
          of: find.ancestor(of: _tick, matching: find.byType(Badge)),
          matching: find.text('1'),
        );
        expect(count, findsNothing);
        await _press(tester, _tick);
        expect(r.server.choiceAnswers, isEmpty);

        await _press(tester, find.text('born 1948'));
        expect(count, findsOneWidget);
        await _press(tester, _tick);
        final (id, body, key) = r.server.choiceAnswers.single;
        expect(id, 40);
        expect(body, {'option': 2});
        expect(key, isNotEmpty);
        expect(find.text('Saved.'), findsOneWidget);
        expect(find.text('Nothing waiting.'), findsOneWidget);
      },
    );

    testWidgets('"None of these" is an answer, and leaves it blank', (
      tester,
    ) async {
      final r = await _rig(tester);
      r.server.choices[40] = _question(40);
      await _openChecks(tester, r);
      await _press(tester, find.text(_name));
      await _press(tester, find.text('None of these'));
      await _press(tester, _tick);
      expect(r.server.choiceAnswers.single.$2, {'none': true});
      expect(find.text('Left blank, never asked again'), findsOneWidget);
      expect(find.text('Nothing waiting.'), findsOneWidget);
    });

    testWidgets('the cross leaves it waiting', (tester) async {
      final r = await _rig(tester);
      r.server.choices[40] = _question(40);
      await _openChecks(tester, r);
      await _press(tester, find.text(_name));
      await _press(tester, find.text('born 1948'));
      await _press(tester, _cross);
      expect(r.server.choiceAnswers, isEmpty);
      expect(find.text('2 possible'), findsOneWidget);
    });

    testWidgets('a pasted link answers it; one that cannot be read says why', (
      tester,
    ) async {
      final r = await _rig(tester);
      r.server.choices[40] = _question(40);
      await _openChecks(tester, r);
      await _press(tester, find.text(_name));
      expect(find.text('Or paste their link'), findsOneWidget);
      expect(
        find.text('A Wikipedia, Wikidata or Open Library link works.'),
        findsOneWidget,
      );

      await tester.enterText(find.byType(TextField), 'https://example.com/x');
      await _settle(tester);
      await _press(tester, _tick);
      expect(
        find.text('paste a Wikipedia, Wikidata, Open Library or TMDB link'),
        findsOneWidget,
      );
      expect(r.server.choiceAnswers, isEmpty);

      await tester.enterText(
        find.byType(TextField),
        'https://en.wikipedia.org/wiki/Bhagat_Singh',
      );
      await _settle(tester);
      await _press(tester, _tick);
      expect(r.server.choiceAnswers.single.$2, {
        'link': 'https://en.wikipedia.org/wiki/Bhagat_Singh',
      });
      expect(find.text('Saved your link'), findsOneWidget);
    });

    testWidgets('with the server away, an answer waits on the phone', (
      tester,
    ) async {
      final r = await _rig(tester);
      r.server.choices[40] = _question(40);
      await _openChecks(tester, r);
      await _press(tester, find.text(_name));
      r.server.unreachable = true;
      await _press(tester, find.text('born 1948'));
      await _press(tester, _tick);
      expect(
        find.text(
          'Saved on this phone. It goes to the server at the next sync.',
        ),
        findsOneWidget,
      );
      expect(find.text(_name), findsNothing);
    });

    testWidgets('a server without the feature has no People tab', (
      tester,
    ) async {
      final r = await _rig(tester, keeps: false);
      await tester.pumpWidget(r.app(const ChecksScreen()));
      await _settle(tester);
      expect(find.text('People'), findsNothing);
      expect(
        r.server.requests.where((q) => q.url.path.contains('/choices')),
        isEmpty,
      );
    });
  });

  testWidgets('fetching the missing people says how many need choosing, with '
      'the way to them', (tester) async {
    final r = await _rig(tester);
    r.server.choices[40] = _question(40);
    r.server.peopleToChoose = 2;
    var opened = 0;
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, page) => PeopleChoicesScope(
          choices: r.choices,
          openList: (_) => opened++,
          child: AppMessenger(child: page!),
        ),
        home: PeopleConsoleScreen(
          console: PairedPeopleConsole(r.controller),
          onFilter: (_) {},
        ),
      ),
    );
    await _settle(tester);
    await _press(tester, find.byTooltip('More'));
    await _press(tester, find.text('Fetch missing photos and details'));
    await _settle(tester);
    expect(find.text('2 need you to choose'), findsOneWidget);
    await _press(tester, find.text('Choose in Checks'));
    expect(opened, 1);
  });

  Future<void> pumpWith(WidgetTester tester, _Rig r, Widget screen) async {
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, page) => PeopleChoicesScope(
          choices: r.choices,
          openList: (_) => r.opened++,
          child: AppMessenger(child: page!),
        ),
        home: screen,
      ),
    );
    await _settle(tester);
  }

  testWidgets('a past job that left names to choose says so, with the way to '
      'them', (tester) async {
    final r = await _rig(tester);
    final admin = FakeAdmin()
      ..past = [
        const JobInfo(
          id: 4,
          kind: 'people',
          state: 'succeeded',
          counts: {'choose': 2},
        ),
      ];
    await pumpWith(
      tester,
      r,
      AdminJobsScreen(service: admin, pollEvery: const Duration(hours: 1)),
    );
    await _press(tester, find.text('Past'));
    expect(find.text('2 need you to choose'), findsOneWidget);
    await _press(tester, find.text('Choose in Checks'));
    expect(r.opened, 1);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a re-check that met a shared name says it needs choosing, not '
      'that a source failed', (tester) async {
    final r = await _rig(tester);
    final metadata = FakeMetadata()
      ..checkResult = const [
        ReverifyItem(type: 'book', id: 1, title: 'Walden', status: 'choose'),
      ];
    await pumpWith(tester, r, MetadataToolsScreen(service: metadata));
    await _press(tester, find.text('Walden'));
    expect(find.textContaining('1 needs you to choose'), findsOneWidget);
    await _press(tester, find.text('Choose in Checks'));
    expect(r.opened, 1);
  });

  testWidgets('typing a link and erasing it leaves nothing chosen', (
    tester,
  ) async {
    final r = await _rig(tester);
    r.server.choices[40] = _question(40);
    await _openChecks(tester, r);
    await _press(tester, find.text(_name));
    await _press(tester, find.text('born 1948'));
    await tester.enterText(find.byType(TextField), 'https://example.com/x');
    await _settle(tester);
    await tester.enterText(find.byType(TextField), '');
    await _settle(tester);
    expect(
      find.descendant(
        of: find.ancestor(of: _tick, matching: find.byType(Badge)),
        matching: find.text('1'),
      ),
      findsNothing,
    );
    await _press(tester, _tick);
    expect(r.server.choiceAnswers, isEmpty);
  });

  testWidgets('an answer given with the server away is moot, not a problem, '
      'where the question has gone by the time it is sent', (tester) async {
    final r = await _rig(tester);
    r.server.choices[40] = _question(40);
    await _openChecks(tester, r);
    await _press(tester, find.text(_name));
    r.server.unreachable = true;
    await _press(tester, find.text('born 1948'));
    await _press(tester, _tick);
    r.server.choices.remove(40);
    r.server.askable.clear();
    r.server.unreachable = false;
    await tester.runAsync(r.choices.writes!.flush);
    await _settle(tester);
    expect(r.choices.writes!.pending.value, 0);
    expect(r.choices.writes!.problems.value, isEmpty);
  });

  testWidgets('a question answered here and not yet sent is not asked again '
      'on the person page', (tester) async {
    final r = await _rig(tester);
    r.server.choices[40] = _question(40);
    await _openPerson(tester, r);
    const waiting =
        'More than one person has this name. Nothing is filled in until you '
        'choose.';
    expect(find.text(waiting), findsOneWidget);
    await _press(tester, find.text('Look up portrait and details'));
    r.server.unreachable = true;
    await _press(tester, find.text('Indian actor'));
    await _press(tester, _tick);
    expect(find.text(waiting), findsNothing);

    // sent: the page reads the record again and shows who was chosen
    r.server.unreachable = false;
    expect(find.textContaining('1948'), findsNothing);
    await tester.runAsync(r.choices.writes!.flush);
    await _settle(tester);
    expect(r.server.choiceAnswers.single.$2, {'option': 2});
    expect(find.textContaining('1948'), findsWidgets);
    expect(find.text(waiting), findsNothing);
  });

  testWidgets('more than three of the reader\'s works are all reachable', (
    tester,
  ) async {
    final r = await _rig(tester);
    r.server.choices[40] = {
      ..._question(40),
      'works': [
        for (var i = 1; i <= 5; i++)
          {
            'kind': 'book',
            'id': i,
            'title': 'Book $i',
            'media_type': 'book',
            'role': 'author',
            'cover': '',
            'quotes': i,
            'quote': 'Line $i',
          },
      ],
    };
    await _openChecks(tester, r);
    await _press(tester, find.text(_name));
    expect(find.text('Book 3'), findsOneWidget);
    expect(find.text('Book 4'), findsNothing);
    await _press(tester, find.text('Show all 5'));
    expect(find.text('Book 4'), findsOneWidget);
    expect(find.text('Book 5'), findsOneWidget);
    expect(find.text('Show all 5'), findsNothing);
  });

  testWidgets('at twice the text size the tick\'s count stops short of the '
      'cross', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final r = await _rig(tester);
    r.server.choices[40] = _question(40);
    await _openChecks(tester, r);
    await _press(tester, find.text(_name));
    await _press(tester, find.text('born 1948'));
    final count = find.descendant(
      of: find.ancestor(of: _tick, matching: find.byType(Badge)),
      matching: find.text('1'),
    );
    final badge = find
        .ancestor(of: count, matching: find.byType(Container))
        .first;
    expect(
      tester.getRect(badge).right,
      lessThanOrEqualTo(tester.getRect(_cross).left),
    );
  });

  testWidgets(
    'a studio\'s link the server will not take is refused naming only '
    'what a studio takes',
    (tester) async {
      final r = await _rig(tester);
      r.server.choices[40] = {
        ..._question(40),
        'kind': 'studio',
        'link_kinds': ['wikipedia', 'wikidata'],
      };
      await _openChecks(tester, r);
      await _press(tester, find.text(_name));
      await tester.enterText(find.byType(TextField), 'https://example.com/x');
      await _settle(tester);
      await _press(tester, find.byTooltip('Use this company'));
      expect(find.text('paste a Wikipedia or Wikidata link'), findsOneWidget);
    },
  );

  group('the person page', () {
    testWidgets('a look-up of a shared name opens the chooser at once', (
      tester,
    ) async {
      final r = await _rig(tester);
      r.server.choices[40] = _question(40);
      await _openPerson(tester, r);
      expect(
        find.text(
          'More than one person has this name. Nothing is filled in until you '
          'choose.',
        ),
        findsOneWidget,
      );
      await _press(tester, find.text('Look up portrait and details'));
      expect(find.text('Which Bhagat Singh?'), findsOneWidget);
      await _press(tester, find.text('Indian revolutionary'));
      await _press(tester, _tick);
      // the page shows the person chosen
      expect(find.textContaining('1907'), findsWidgets);
      expect(find.textContaining('More than one person'), findsNothing);
    });

    testWidgets('a look-up of a name answered "None of these" says so', (
      tester,
    ) async {
      final r = await _rig(tester);
      r.server.choices[40] = _question(40, state: 'none');
      await _openPerson(tester, r);
      await _press(tester, find.text('Look up portrait and details'));
      expect(find.text('Which Bhagat Singh?'), findsNothing);
      expect(find.text('You answered None of these'), findsOneWidget);
      expect(find.text('Show the choices'), findsOneWidget);
    });

    testWidgets('"Not this person?" asks for everybody again', (tester) async {
      final r = await _rig(tester);
      r.server.askable[5] = _question(41);
      await _openPerson(tester, r);
      await _press(tester, find.text('Not this person?'));
      expect(find.text('Which Bhagat Singh?'), findsOneWidget);
      expect(find.text('Indian actor'), findsOneWidget);
      await _press(tester, find.text('Indian actor'));
      await _press(tester, _tick);
      expect(r.server.choiceAnswers.single.$1, 41);
      expect(find.textContaining('1948'), findsWidgets);
    });

    testWidgets('a server without the feature offers no "Not this person?"', (
      tester,
    ) async {
      final r = await _rig(tester, keeps: false);
      await _openPerson(tester, r);
      expect(find.text('Look up portrait and details'), findsOneWidget);
      expect(find.text('Not this person?'), findsNothing);
    });
  });

  group('"Not this person?" on somebody already identified', () {
    /// Record 5 says who it is, and has a biography and a birth year.
    Future<_Rig> identified(WidgetTester tester) async {
      final r = await _rig(tester);
      r.server.personDetails[5]!.addAll({
        'source': 'wikidata',
        'source_id': 'Q100',
        'bio': 'An actor.',
        'born': '1948',
      });
      r.server.askable[5] = _question(41);
      return r;
    }

    const replaces = 'Choosing replaces the biography and years on this page.';

    testWidgets('says what choosing replaces, and "None of these" keeps it', (
      tester,
    ) async {
      final r = await identified(tester);
      await _openPerson(tester, r);
      await _press(tester, find.text('Not this person?'));
      expect(find.text(replaces), findsOneWidget);
      await _press(tester, find.text('None of these'));
      await _press(tester, _tick);
      expect(find.text('Kept, never asked about again'), findsOneWidget);
      expect(find.text('Left blank, never asked again'), findsNothing);
      expect(find.textContaining('1948'), findsWidgets);
    });

    testWidgets('promises nothing about a record that has nothing', (
      tester,
    ) async {
      final r = await _rig(tester);
      r.server.choices[40] = _question(40);
      await _openChecks(tester, r);
      await _press(tester, find.text(_name));
      expect(find.text(replaces), findsNothing);
    });
  });
}
