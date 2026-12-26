// A reader with no server looks a person up from their page, and fetches a film's cast from its page: what they see,
// and that it is gone when they discard it. The suppliers are a fake HTTP client; setup knows the library's calls.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/app_controller.dart';
import 'package:tippani/library/cover_cache.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/lookup/check.dart';
import 'package:tippani/lookup/doors.dart';
import 'package:tippani/lookup/kept_people.dart';
import 'package:tippani/lookup/lookups.dart';
import 'package:tippani/lookup/people_doors.dart';
import 'package:tippani/metadata/supplier_keys.dart';
import 'package:tippani/people/people_service.dart';
import 'package:tippani/screens/person_screen.dart';
import 'package:tippani/screens/work_screen.dart';
import 'package:tippani/settings/settings_store.dart';
import 'package:tippani/tools/work_details_source.dart';
import 'package:tippani/tools/work_edit_service.dart';

import '../support/fake_server.dart';
import '../support/memory_library.dart';
import '../support/work_page_rig.dart' show NoPicker;
import 'casts_test.dart' show tvdb;
import 'doors_test.dart' show Covers;
import 'fake_web.dart';
import 'people_test.dart' show openLibrary;

void main() {
  late MemoryLibrary lib;
  late Covers covers;

  Future<AppController> unpaired(WidgetTester tester) async =>
      (await tester.runAsync(() async {
        SharedPreferences.setMockInitialValues({});
        final c = AppController(
          SettingsStore(
            await SharedPreferences.getInstance(),
            MemoryTokenVault(),
          ),
          clientFactory: FakeServer().factory,
        );
        await c.load();
        return c;
      }))!;

  Future<void> press(WidgetTester tester, Finder what) async {
    await tester.ensureVisible(what);
    await tester.pumpAndSettle();
    await tester.tap(what);
    // a fake supplier's answer is read from a stream, which finishes only when real time is let through
    for (var i = 0; i < 40; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  void tall(WidgetTester tester) {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  testWidgets('a name is looked up from its page, and can be discarded', (
    tester,
  ) async {
    tall(tester);
    lib = MemoryLibrary();
    covers = Covers();
    await lib.addWork(
      const WorkDraft(
        title: 'Who We Are and How We Got Here',
        kind: WorkKind.book,
        creator: 'David Reich',
      ),
    );
    final c = await unpaired(tester);
    final web = openLibrary();
    final service = FallbackPeopleService(
      PairedPeopleService(c),
      PhoneLookups(FakeKeys(), client: web.client),
      KeptPeople(),
      library: lib,
      covers: covers,
    );
    await tester.pumpWidget(
      PeopleServiceScope(
        service: service,
        child: MaterialApp(
          home: PersonScreen(id: 0, name: 'David Reich', onFilter: (_) {}),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await press(tester, find.text('Look up portrait and details'));
    expect(find.text('A geneticist.'), findsOneWidget);
    expect(find.textContaining('1974'), findsWidgets);
    expect(find.textContaining('Looked up by this phone.'), findsWidgets);

    await press(tester, find.text('Discard what this phone looked up'));
    expect(find.text('A geneticist.'), findsNothing);
  });

  testWidgets('a film with no server gets its cast on its page', (
    tester,
  ) async {
    tall(tester);
    lib = MemoryLibrary();
    covers = Covers();
    final film = await lib.addWork(
      const WorkDraft(title: 'The Third Man', kind: WorkKind.film),
    );
    await lib.setWorkDetails(
      film.id,
      const WorkDetails(lookupIds: {'tvdb': '42'}),
    );
    final c = await unpaired(tester);
    final web = tvdb();
    final edit = FallbackWorkEdit(
      PairedWorkEdit(c),
      PhoneChecks(
        PhoneLookups(
          FakeKeys({SupplierField.tvdbKey: 'k'}),
          client: web.client,
        ),
        lib,
        covers,
      ),
    );
    await tester.pumpWidget(
      CoverScope(
        source: covers,
        child: DetailsScope(
          source: PairedWorkDetails(c),
          child: WorkEditScope(
            service: edit,
            child: MaterialApp(
              home: WorkScreen(store: lib, workId: film.id, picker: NoPicker()),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await press(tester, find.byKey(const ValueKey('cast-edit')));
    await press(tester, find.text('Fetch cast from TheTVDB'));
    expect(find.textContaining('Orson Welles as Harry Lime'), findsOneWidget);
    expect(find.textContaining('Looked up by this phone.'), findsWidgets);
  });
}
