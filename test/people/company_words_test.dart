// A studio or a publisher is a company and is called one (ADR-0164): on its page, waiting and not, and in the chooser,
// where each list of works is headed by what it holds. What the reader reads and presses; setup knows the fake server's
// records and the routes' answers, since those are the world the screens are drawn from.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/app_controller.dart';
import 'package:tippani/people/choices.dart';
import 'package:tippani/people/people_service.dart';
import 'package:tippani/screens/person_screen.dart';
import 'package:tippani/settings/settings_store.dart';
import 'package:tippani/widgets/message_bar.dart';

import '../support/fake_server.dart';

const _name = 'Monolith';

Map<String, Object?> _option(int id, String about, List<String> sources) => {
  'id': id,
  'name': _name,
  'about': about,
  'works': ['Blood $id'],
  'works_total': 1,
  'sources': sources,
};

Map<String, Object?> _question(
  int id,
  String kind,
  List<Map<String, Object?>> options,
) => {
  'id': id,
  'name': _name,
  'kind': kind,
  'state': 'waiting',
  'person_id': 5,
  'works': <Object?>[],
  'options': options,
  'link_kinds': ['wikipedia', 'wikidata'],
};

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

/// The page of record 5, with [record] added to it and [question] standing where given; [askable] is what "Not this
/// company?" is answered with.
Future<void> _page(
  WidgetTester tester, {
  required Map<String, Object?> record,
  Map<String, Object?>? question,
  Map<String, Object?>? askable,
  String kind = 'studio',
}) async {
  tester.view.physicalSize = const Size(800, 3000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  late final AppController c;
  await tester.runAsync(() async {
    SharedPreferences.setMockInitialValues({
      'server_url': 'https://q.example.org',
    });
    final server = FakeServer()..keepsChoices();
    server.personDetails[5] = {
      'id': 5,
      'name': _name,
      'aliases': [],
      'credits': [],
      'roles': [],
      'lines': [],
      ...record,
    };
    if (question != null) server.choices[question['id']! as int] = question;
    if (askable != null) server.askable[5] = askable;
    c = AppController(
      SettingsStore(await SharedPreferences.getInstance(), MemoryTokenVault()),
      clientFactory: server.factory,
    );
    await c.load();
    await c.pair('ABCD2345', 'My phone');
    await c.refresh();
  });
  await tester.pumpWidget(
    MaterialApp(
      builder: (context, page) => PeopleChoicesScope(
        choices: ServerChoices(c),
        child: PeopleServiceScope(
          service: PairedPeopleService(c),
          child: AppMessenger(child: page!),
        ),
      ),
      home: PersonScreen(id: 5, name: _name, kind: kind, onFilter: (_) {}),
    ),
  );
  await _settle(tester);
}

void main() {
  testWidgets('a studio\'s page and its chooser say company', (tester) async {
    await _page(
      tester,
      record: {
        'kinds': ['studio'],
      },
      question: _question(40, 'studio', [
        _option(1, 'A studio in Washington', ['igdb']),
        _option(2, 'A studio in Tokyo', ['wikidata']),
      ]),
    );
    expect(
      find.text(
        'More than one company has this name. Nothing is filled in until you '
        'choose.',
      ),
      findsOneWidget,
    );
    expect(find.textContaining('More than one person'), findsNothing);
    expect(find.text('Choose who'), findsNothing);
    await _press(tester, find.text('Choose which'));
    expect(find.byTooltip('Use this company'), findsOneWidget);
    expect(find.byTooltip('Use this person'), findsNothing);
    expect(find.text('Or paste its link'), findsOneWidget);
    expect(find.text('Or paste their link'), findsNothing);
    // a studio's lists are games, whichever source gave them
    expect(find.text('Games'), findsNWidgets(2));
  });

  testWidgets('a game\'s director is a studio, and nobody by the name is no '
      'company', (tester) async {
    await _page(
      tester,
      kind: 'director',
      record: {
        'kinds': <Object?>[],
        'credits': [
          {
            'kind': 'movie',
            'work_id': 3,
            'title': 'Night Shift',
            'role': 'director',
            'media_type': 'game',
          },
        ],
      },
      askable: _question(41, 'studio', const []),
    );
    expect(find.text('Not this person?'), findsNothing);
    await _press(tester, find.text('Not this company?'));
    expect(find.text('No company found by this name.'), findsOneWidget);
    expect(find.text('Nobody found by this name.'), findsNothing);
  });

  testWidgets('a publisher\'s lists are headed by what each holds', (
    tester,
  ) async {
    await _page(
      tester,
      kind: 'publisher',
      record: {
        'kinds': ['publisher'],
      },
      askable: _question(42, 'publisher', [
        _option(1, 'Makes games', ['igdb', 'wikidata']),
        _option(2, 'An imprint', ['wikidata']),
      ]),
    );
    await _press(tester, find.text('Not this company?'));
    expect(find.text('Games'), findsOneWidget);
    expect(find.text('Known for'), findsOneWidget);
    expect(find.text('Books'), findsNothing);
    expect(find.text('Works'), findsNothing);
  });

  testWidgets('a person is still called one, a speaker\'s films headed "Known '
      'for"', (tester) async {
    await _page(
      tester,
      kind: 'speaker',
      record: {
        'kinds': ['speaker'],
      },
      askable: _question(43, 'speaker', [
        _option(1, 'An actor', ['tmdb']),
        _option(2, 'A writer', ['wikipedia', 'openlibrary']),
      ]),
    );
    expect(find.text('Not this company?'), findsNothing);
    await _press(tester, find.text('Not this person?'));
    expect(find.text('Known for'), findsOneWidget);
    expect(find.text('Books'), findsOneWidget);
    expect(find.byTooltip('Use this person'), findsOneWidget);
    expect(find.text('Or paste their link'), findsOneWidget);
  });
}
