import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/detail/link_chips.dart';
import 'package:tippani/theme/tabler.dart';

/// What a reader sees beside an address they pasted: the provider's own mark when the app knows the site, a plain
/// "opens elsewhere" glyph when it does not. It knows the drawing's widget type (a picture) because nothing else on
/// the screen says that a mark is drawn, and the bundled file names, because a picture whose file is missing draws
/// nothing and says nothing (the widget swallows the error).
void main() {
  Future<void> show(WidgetTester tester, Widget w) => tester.pumpWidget(
    MaterialApp(
      home: Scaffold(body: Center(child: w)),
    ),
  );

  testWidgets('a known site wears its mark, an unknown one the plain glyph', (
    tester,
  ) async {
    await show(
      tester,
      const LinkChips(
        'https://www.imdb.com/title/tt0000001/\nhttps://example.org/a',
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('IMDb'), findsOneWidget);
    expect(find.text('example.org'), findsOneWidget);
    expect(find.byType(SvgPicture), findsOneWidget);
    expect(find.byIcon(Ti.externalLink), findsOneWidget);
  });

  testWidgets('every provider the app names has a mark that draws', (
    tester,
  ) async {
    for (final slug in LinkMark.known) {
      await show(tester, LinkMark(slug));
      await tester.pumpAndSettle();
      expect(find.byType(SvgPicture), findsOneWidget, reason: slug);
      expect(tester.takeException(), isNull, reason: slug);
    }
  });

  testWidgets('every mark the app lists is in the app', (tester) async {
    for (final slug in LinkMark.known) {
      final svg = await rootBundle.loadString(
        'assets/provider_marks/$slug.svg',
      );
      expect(svg, contains('<svg'), reason: slug);
    }
  });

  testWidgets('a name the reader gave still wins, and keeps the mark', (
    tester,
  ) async {
    await show(
      tester,
      const LinkChips(
        'https://en.wikipedia.org/wiki/Walden | Walden on Wikipedia',
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Walden on Wikipedia'), findsOneWidget);
    expect(find.byType(SvgPicture), findsOneWidget);
  });
}
