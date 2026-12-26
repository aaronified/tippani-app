// After the phone has looked a person up, the page says so in one place: its own line, with no message over it saying
// the same. The suppliers are a fake HTTP client; setup knows the library's calls and the server's person record.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/app_controller.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/lookup/kept_people.dart';
import 'package:tippani/lookup/lookups.dart';
import 'package:tippani/lookup/people_doors.dart';
import 'package:tippani/people/people_service.dart';
import 'package:tippani/screens/person_screen.dart';
import 'package:tippani/settings/settings_store.dart';

import '../support/fake_server.dart';
import '../support/memory_library.dart';
import 'doors_test.dart' show Covers;
import 'fake_web.dart';
import 'people_test.dart' show openLibrary;

void main() {
  for (final paired in [false, true]) {
    testWidgets(
      paired
          ? 'a person the server has, looked up by the phone while it is away, '
                'is told so once'
          : 'a person looked up with no server is told so once',
      (tester) async {
        tester.view.physicalSize = const Size(800, 2400);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final server = FakeServer();
        server.personDetails[3] = {
          'id': 3,
          'name': 'David Reich',
          'kinds': ['author'],
          'aliases': <String>[],
          'credits': <Object>[],
          'roles': <Object>[],
          'lines': <Object>[],
        };
        final c = (await tester.runAsync(() async {
          SharedPreferences.setMockInitialValues({
            'server_url': 'https://q.example.org',
          });
          final c = AppController(
            SettingsStore(
              await SharedPreferences.getInstance(),
              MemoryTokenVault(),
            ),
            clientFactory: server.factory,
          );
          await c.load();
          if (paired) await c.pair('ABCD2345', 'My phone');
          return c;
        }))!;
        final lib = MemoryLibrary();
        await lib.addWork(
          const WorkDraft(
            title: 'Who We Are and How We Got Here',
            kind: WorkKind.book,
            creator: 'David Reich',
          ),
        );
        final service = FallbackPeopleService(
          PairedPeopleService(c),
          PhoneLookups(FakeKeys(), client: openLibrary().client),
          KeptPeople(),
          library: lib,
          covers: Covers(),
        );
        Future<void> settle() async {
          for (var i = 0; i < 40; i++) {
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 5)),
            );
            await tester.pump(const Duration(milliseconds: 100));
          }
        }

        await tester.pumpWidget(
          PeopleServiceScope(
            service: service,
            child: MaterialApp(
              home: PersonScreen(
                id: paired ? 3 : 0,
                name: 'David Reich',
                onFilter: (_) {},
              ),
            ),
          ),
        );
        await settle();
        if (paired) server.unreachable = true;

        final look = find.text('Look up portrait and details');
        await tester.ensureVisible(look);
        await tester.pumpAndSettle();
        await tester.tap(look);
        await settle();

        expect(find.text('Looked up by this phone.'), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(SnackBar),
            matching: find.textContaining('Looked up by this phone'),
          ),
          findsNothing,
        );
      },
    );
  }
}
