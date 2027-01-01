import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/screens/works_view.dart';
import 'package:tippani/widgets/address_fields.dart';

import '../support/work_page_rig.dart';

// A reader runs an eye down the left of a card or a page: the lines start on one edge. This knows the screen: the
// words on it and where they are drawn.

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets(
    'on a library card the author and year start under the title, not a step in',
    (t) async {
      t.view.physicalSize = const Size(412, 900);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final prefs = await SharedPreferences.getInstance();
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: WorksView(
              works: [
                Work(
                  id: 1,
                  kind: WorkKind.book,
                  title: 'Walden',
                  creator: 'Henry David Thoreau',
                  year: 1854,
                  language: '',
                  createdAt: DateTime.utc(2026),
                  updatedAt: DateTime.utc(2026),
                ),
              ],
              onOpen: (_) {},
              sectionKey: 'books',
              prefs: prefs,
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(
        t.getTopLeft(find.text('Henry David Thoreau · 1854')).dx,
        t.getTopLeft(find.text('Walden')).dx,
      );
    },
  );

  testWidgets(
    'Advanced, under the server address, starts on the edge the line above it starts on',
    (t) async {
      final c = AddressFieldsController();
      addTearDown(c.dispose);
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(16),
              child: AddressFields(controller: c),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(
        t.getTopLeft(find.text('Advanced')).dx,
        t.getTopLeft(find.byKey(const Key('address-paste-hint'))).dx,
      );
    },
  );

  testWidgets(
    'on a work\'s page the author starts on the edge the Read and Add buttons start on',
    (t) async {
      await WorkPageRig.open(t, creator: 'Henry Thoreau');
      // the row of author pills, as drawn: where its first pill starts
      final author = t.getTopLeft(
        find
            .ancestor(
              of: find.text('Henry Thoreau').first,
              matching: find.byType(Row),
            )
            .last,
      );
      final add = t.getTopLeft(
        find
            .ancestor(
              of: find.text('Add a quote').first,
              matching: find.bySubtype<ButtonStyleButton>(),
            )
            .first,
      );
      expect(author.dx, add.dx);
    },
  );
}
