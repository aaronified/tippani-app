// The chooser on a phone of ordinary size (finding A-05): the reader is asked about a long name with three of their
// own works naming it, and must be able to read the whole name once and see somebody to choose without scrolling.
// Setup knows the fake server's records and the route's answer, since those are what the screen is drawn from.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/api/offline_writes.dart';
import 'package:tippani/app_controller.dart';
import 'package:tippani/people/choices.dart';
import 'package:tippani/people/people_service.dart';
import 'package:tippani/screens/checks_screen.dart';
import 'package:tippani/settings/settings_store.dart';
import 'package:tippani/widgets/message_bar.dart';

import '../support/fake_server.dart';

const _name =
    'Maharaja Sir Bhagat Singh Bahadur of the Northern Provinces and Beyond';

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

void main() {
  testWidgets('a long name is said once and in full, and the first person '
      'to choose is on the first screen under three of the reader\'s works', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 860);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final server = FakeServer()..keepsChoices();
    late AppController controller;
    late SettingsStore settings;
    await tester.runAsync(() async {
      SharedPreferences.setMockInitialValues({
        'server_url': 'https://q.example.org',
      });
      settings = SettingsStore(
        await SharedPreferences.getInstance(),
        MemoryTokenVault(),
      );
      controller = AppController(settings, clientFactory: server.factory);
      await controller.load();
      await controller.pair('ABCD2345', 'My phone');
      await controller.refresh();
    });
    server.choices[40] = {
      'id': 40,
      'name': _name,
      'kind': 'speaker',
      'state': 'waiting',
      'person_id': 5,
      'works': [
        for (var i = 1; i <= 3; i++)
          {
            'kind': 'book',
            'id': i,
            'title': 'Book $i',
            'media_type': 'book',
            'role': 'author',
            'cover': '',
            'quotes': i,
            'quote':
                'A line long enough to run past the end of one row of a '
                'phone, number $i of them.',
          },
      ],
      'options': [
        {
          'id': 1,
          'name': _name,
          'born': '1907',
          'died': '1931',
          'founded': '',
          'about': 'Indian revolutionary',
          'image': '',
          'signature': '',
          'works': ['Why I Am an Atheist'],
          'works_total': 12,
          'sources': ['wikipedia'],
        },
      ],
      'link_kinds': ['wikipedia'],
    };
    final choices = ServerChoices(
      controller,
      writes: OfflineWrites(controller, settings),
    );
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, page) => PeopleChoicesScope(
          choices: choices,
          child: PeopleServiceScope(
            service: PairedPeopleService(controller),
            child: AppMessenger(child: page!),
          ),
        ),
        home: const ChecksScreen(),
      ),
    );
    await _settle(tester);
    await _press(tester, find.text('People'));
    await _press(tester, find.text(_name));

    // the bar asks the short question; the name is on the page, whole, once
    expect(find.text('Choose who'), findsOneWidget);
    final question = find.text('Which $_name?');
    expect(question, findsOneWidget);
    expect(
      tester.widget<Text>(question).overflow,
      isNot(TextOverflow.ellipsis),
    );
    expect(tester.widget<Text>(question).maxLines, isNull);

    // the reader's three works are there, and so is somebody to choose, above the tick
    expect(find.text('Book 3'), findsOneWidget);
    final first = tester.getRect(find.text('Indian revolutionary'));
    final tick = tester.getRect(find.byTooltip('Use this person'));
    expect(first.bottom, lessThan(tick.top));
  });
}
