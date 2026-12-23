import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/library/models.dart';

import '../support/work_page_rig.dart';

/// A BOOK'S PAGE OFFERS "Shelf" (ADR-0098, ADR-0105): the reader presses it, sees a chip for each of their e-readers, and
/// pressing one puts the book on that device's shelf or takes it off. It knows the address the page opens (a synced book, server id 3), what is on the screen, and
/// what the server keeps afterwards (the stand-in's shelves); its setup names the stand-in's KOReader devices.
void main() {
  const both = ['koreader-shelf', 'koreader-setup'];

  Future<WorkPageRig> open(
    WidgetTester t, {
    List<String> features = both,
    bool paired = true,
    bool synced = true,
    WorkKind kind = WorkKind.book,
    bool devices = true,
  }) async {
    final rig = await WorkPageRig.open(
      t,
      features: features,
      paired: paired,
      synced: synced,
      kind: kind,
      koreader: true,
    );
    if (devices) {
      rig.server.koreaderDevices
        ..add({
          'id': 11,
          'name': 'Kobo Libra',
          'created_at': '',
          'last_seen_at': '',
        })
        ..add({
          'id': 12,
          'name': 'Boox Page',
          'created_at': '',
          'last_seen_at': '',
        });
    }
    return rig;
  }

  Future<void> choose(WidgetTester t, String row) async {
    await t.tap(find.text(row));
    await t.pumpAndSettle();
  }

  testWidgets('pressing Shelf lists the devices and a chip puts the book '
      'on that shelf', (t) async {
    final rig = await open(t);
    await WorkPageRig.press(t, 'Shelf');
    expect(find.text('Kobo Libra'), findsOneWidget);
    await choose(t, 'Boox Page');
    expect(find.text('Added to the shelf of Boox Page.'), findsOneWidget);
    expect(rig.server.koreaderShelves[12], [WorkPageRig.serverId]);
    expect(rig.server.koreaderShelves[11] ?? [], isEmpty);
  });

  testWidgets(
    'a book already on a shelf is lit, and pressing it takes it off',
    (t) async {
      final rig = await open(t);
      rig.server.koreaderShelves[11] = [WorkPageRig.serverId];
      await WorkPageRig.press(t, 'Shelf');
      final chip = t.widget<FilterChip>(
        find.widgetWithText(FilterChip, 'Kobo Libra'),
      );
      expect(chip.selected, isTrue);
      await choose(t, 'Kobo Libra');
      expect(find.text('Taken off the shelf of Kobo Libra.'), findsOneWidget);
      expect(rig.server.koreaderShelves[11], isEmpty);
    },
  );

  testWidgets('a book with no ebook in a library folder gets a plain sentence '
      'and nothing is added', (t) async {
    final rig = await open(t);
    rig.server.koreaderNoEbook.add(WorkPageRig.serverId);
    await WorkPageRig.press(t, 'Shelf');
    await choose(t, 'Kobo Libra');
    expect(
      find.textContaining('no ebook in your library folder'),
      findsOneWidget,
    );
    expect(rig.server.koreaderShelves[11] ?? [], isEmpty);
  });

  testWidgets('with no KOReader paired the page points to Settings', (t) async {
    await open(t, devices: false);
    await WorkPageRig.press(t, 'Shelf');
    expect(find.textContaining('No KOReader has paired yet'), findsOneWidget);
  });

  testWidgets('a phone with no server shows the button greyed and says the '
      'server keeps this', (t) async {
    final rig = await open(t, paired: false);
    await WorkPageRig.press(t, 'Shelf');
    expect(
      find.text('The server keeps this. Pair the phone to change it.'),
      findsOneWidget,
    );
    expect(rig.server.paths.where((p) => p.contains('/koreader/')), isEmpty);
  });

  testWidgets('on a paired phone, a book that has not synced says to sync '
      'it', (t) async {
    final rig = await open(t, synced: false);
    await WorkPageRig.press(t, 'Shelf');
    expect(
      find.text('This work is not on the server yet. Sync, then try again.'),
      findsOneWidget,
    );
    expect(find.textContaining('Pair the phone'), findsNothing);
    expect(rig.server.paths.where((p) => p.contains('/koreader/')), isEmpty);
  });

  testWidgets('a server without KOReader shelves shows nothing', (t) async {
    await open(t, features: const []);
    expect(await WorkPageRig.offers(t, 'Shelf'), isFalse);
  });

  testWidgets('a film has no KOReader button', (t) async {
    await open(t, kind: WorkKind.film);
    expect(await WorkPageRig.offers(t, 'Shelf'), isFalse);
  });

  testWidgets('two devices with one name are told apart', (t) async {
    final rig = await open(t, devices: false);
    rig.server.koreaderDevices
      ..add({'id': 21, 'name': 'Kobo', 'created_at': '', 'last_seen_at': ''})
      ..add({'id': 22, 'name': 'Kobo', 'created_at': '', 'last_seen_at': ''});
    await WorkPageRig.press(t, 'Shelf');
    await choose(t, 'Kobo #22');
    expect(rig.server.koreaderShelves[22], [WorkPageRig.serverId]);
    expect(rig.server.koreaderShelves[21] ?? [], isEmpty);
  });
}
