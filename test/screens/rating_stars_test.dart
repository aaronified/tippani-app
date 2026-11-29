import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/l10n/l10n.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/screens/rating_stars.dart';

import '../support/memory_library.dart';

void main() {
  Future<List<int>> show(WidgetTester t, {int halves = 0}) async {
    final got = <int>[];
    await t.pumpWidget(
      L10nScope(
        l10n: L10n(deviceLanguage: 'en'),
        child: MaterialApp(
          home: Scaffold(
            body: Center(
              child: RatingStars(halves: halves, onChanged: got.add),
            ),
          ),
        ),
      ),
    );
    return got;
  }

  final stars = find.byKey(const ValueKey('rating-stars'));

  group('the stars', () {
    testWidgets('a tap sets the star it lands on, in halves', (t) async {
      final got = await show(t);
      final box = t.getTopLeft(stars);
      // 26 wide each: x = 100 is in the fourth star's right half, so four stars
      await t.tapAt(box + const Offset(100, 20));
      expect(got, [8]);
    });

    testWidgets('pressing and dragging sets it when the finger lifts', (
      t,
    ) async {
      final got = await show(t, halves: 8);
      final g = await t.startGesture(
        t.getTopLeft(stars) + const Offset(100, 20),
      );
      for (var i = 0; i < 6; i++) {
        await g.moveBy(const Offset(-10, 0));
        await t.pump();
      }
      expect(got, isEmpty, reason: 'nothing is saved while the finger is down');
      await g.up();
      await t.pump();
      expect(got, hasLength(1));
      expect(got.single, lessThan(8));
    });

    testWidgets('dragging off the left end clears it', (t) async {
      final got = await show(t, halves: 6);
      final g = await t.startGesture(
        t.getTopLeft(stars) + const Offset(60, 20),
      );
      for (var i = 0; i < 12; i++) {
        await g.moveBy(const Offset(-10, 0));
        await t.pump();
      }
      await g.up();
      await t.pump();
      expect(got, [0]);
    });

    testWidgets('a rating that did not change is not reported', (t) async {
      final got = await show(t, halves: 8);
      await t.tapAt(t.getTopLeft(stars) + const Offset(100, 20));
      expect(got, isEmpty);
    });
  });

  group('the rating belongs to the phone', () {
    test('fetching the record from the server leaves it', () async {
      final lib = MemoryLibrary();
      final w = await lib.addWork(const WorkDraft(title: 'Walden'));
      await lib.setWorkRating(w.id, 9);
      await lib.setWorkDetails(w.id, const WorkDetails(description: 'x'));
      expect((await lib.work(w.id))!.details.rating, 9);
      expect((await lib.work(w.id))!.details.description, 'x');
    });

    test('it survives being written and read as JSON', () {
      final d = const WorkDetails(rating: 7, favorite: true);
      final back = WorkDetails.fromJson(d.toJson());
      expect(back.rating, 7);
      expect(back.favorite, isTrue);
      expect(d.isEmpty, isFalse);
    });
  });
}
