import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/detail/inline_edit.dart';
import 'package:tippani/l10n/l10n.dart';
import 'package:tippani/screens/imports_waiting_card.dart';
import 'package:tippani/screens/rating_stars.dart';
import 'package:tippani/theme/app_theme.dart';
import 'package:tippani/theme/material_surface.dart';

// LARGE TEXT (issue #318): a phone's width, the app's own theme (whose icons grow with the text) and the reader's text
// made large. What is checked is what a reader sees: nothing runs over its neighbour or out of its box.
void main() {
  Future<void> show(
    WidgetTester t,
    Widget home, {
    double scale = 1.5,
    double width = 412,
  }) async {
    t.view.physicalSize = Size(width, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      L10nScope(
        l10n: L10n(deviceLanguage: 'en'),
        child: MaterialApp(
          theme: buildTheme(const ColorScheme.light()),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: home,
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  testWidgets('a top bar with a back button stays inside its bar', (t) async {
    await show(
      t,
      const Scaffold(
        appBar: ShellAppBar(leading: BackButton(), title: Text('Bookmark')),
      ),
    );
    expect(t.takeException(), isNull);
  });

  for (final scale in [1.5, 2.0]) {
    testWidgets('the five rating stars do not touch one another at '
        '${(scale * 100).round()}% text', (t) async {
      await show(
        t,
        Scaffold(
          body: Center(child: RatingStars(halves: 0, onChanged: (_) {})),
        ),
        scale: scale,
      );
      final glyphs = find.descendant(
        of: find.byKey(const ValueKey('rating-stars')),
        matching: find.byType(RichText),
      );
      expect(glyphs, findsNWidgets(5));
      // a glyph is as wide as it is drawn, whatever its box says: the next one starts no nearer than that
      for (var i = 1; i < 5; i++) {
        final before = t.renderObject<RenderParagraph>(glyphs.at(i - 1));
        expect(
          t.getCenter(glyphs.at(i)).dx - t.getCenter(glyphs.at(i - 1)).dx,
          greaterThanOrEqualTo(
            before.getMaxIntrinsicWidth(double.infinity) - 0.5,
          ),
        );
      }
    });
  }

  testWidgets('the tick that lights stays a disc beside its cross', (t) async {
    await show(
      t,
      Scaffold(
        body: Center(
          child: EditKeys(
            label: 'framing',
            armed: true,
            onSave: () {},
            onDiscard: () {},
          ),
        ),
      ),
    );
    Size disc(String key) => t.getSize(
      find.descendant(
        of: find.byKey(ValueKey(key)),
        matching: find.byType(Material),
      ),
    );
    final tick = disc('edit-tick');
    expect(tick.width, tick.height);
    expect(disc('edit-cross'), tick);
    // and its glyph, half as big again, is inside it
    expect(tick.width, greaterThanOrEqualTo(24));
  });

  testWidgets('the imports banner gives its words the card\'s width, with '
      'Review under them', (t) async {
    await show(
      t,
      Scaffold(body: ImportsWaitingCard(count: 1234, onReview: () {})),
    );
    expect(t.takeException(), isNull);
    final words = t.getRect(find.textContaining('imported quotes'));
    final review = t.getRect(find.text('Review'));
    expect(words.width, greaterThan(250));
    expect(review.top, greaterThanOrEqualTo(words.bottom));
  });

  testWidgets('at normal text the imports banner keeps Review beside its '
      'words', (t) async {
    await show(
      t,
      Scaffold(body: ImportsWaitingCard(count: 3, onReview: () {})),
      scale: 1,
    );
    final words = t.getRect(find.textContaining('imported quotes'));
    final review = t.getRect(find.text('Review'));
    expect(review.left, greaterThanOrEqualTo(words.right));
  });
}
