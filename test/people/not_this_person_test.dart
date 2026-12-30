// "Not this person?" with no server, on a person this phone has already identified (ADR-0164): the reader looks, closes
// the chooser with the cross, and Checks has nothing waiting. The suppliers are a fake HTTP client; setup knows the
// library's calls and the lookup service that stands for what the reader did before.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/app_controller.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/lookup/kept_people.dart';
import 'package:tippani/lookup/people_doors.dart';
import 'package:tippani/lookup/phone_choices.dart';
import 'package:tippani/people/choices.dart';
import 'package:tippani/people/people_service.dart';
import 'package:tippani/screens/checks_screen.dart';
import 'package:tippani/screens/person_screen.dart';
import 'package:tippani/settings/settings_store.dart';

import '../lookup/doors_test.dart' show Covers, phone;
import '../lookup/namesake_web.dart';
import '../support/fake_server.dart';
import '../support/memory_library.dart';

const _name = 'Bhagat Singh';

/// A fake supplier's answer is read from a stream, which finishes only when real time is let through.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 40; i++) {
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
  testWidgets('looking again and crossing out leaves nothing waiting', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final lib = MemoryLibrary();
    final web = bhagatSingh();
    final covers = Covers();
    late final AppController controller;
    late final PhoneChoices mine;
    late final KeptPeople kept;
    late final FallbackPeopleService service;
    await tester.runAsync(() async {
      SharedPreferences.setMockInitialValues({});
      controller = AppController(
        SettingsStore(
          await SharedPreferences.getInstance(),
          MemoryTokenVault(),
        ),
        clientFactory: FakeServer().factory,
      );
      await controller.load();
      await lib.addWork(
        const WorkDraft(
          title: 'Why I Am an Atheist',
          kind: WorkKind.book,
          creator: _name,
        ),
      );
      // made where real time runs, as their first reads finish only there
      kept = KeptPeople();
      mine = PhoneChoices(phone(web), lib, kept: kept, covers: covers);
      service = FallbackPeopleService(
        PairedPeopleService(controller),
        phone(web),
        kept,
        library: lib,
        covers: covers,
        choices: mine,
      );
      // the reader looked him up before, and their book settled who he is
      await service.lookUp('author', _name);
    });
    final choices = AppChoices(ServerChoices(controller), mine);
    Widget app(Widget home) => MaterialApp(
      builder: (context, page) => PeopleChoicesScope(
        choices: choices,
        child: PeopleServiceScope(service: service, child: page!),
      ),
      home: home,
    );

    await tester.pumpWidget(
      app(PersonScreen(id: 0, name: _name, onFilter: (_) {})),
    );
    await _settle(tester);
    await _press(tester, find.text('Not this person?'));
    expect(find.text('Which Bhagat Singh?'), findsOneWidget);
    expect(
      find.text('Choosing replaces the biography and years on this page.'),
      findsOneWidget,
    );
    await _press(tester, find.byTooltip('Leave it waiting'));

    await tester.pumpWidget(app(const ChecksScreen()));
    await _settle(tester);
    await _press(tester, find.text('People'));
    expect(find.text('Nothing waiting.'), findsOneWidget);
  });
}
