import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/detail/inline_edit.dart';
import 'package:tippani/l10n/l10n.dart';
import 'package:tippani/text/rich_description.dart';

/// What the reader sees of a description a provider sent as HTML with entities, or typed as Markdown.
void main() {
  const meditations =
      'Few ancient works have been as influential as the <b>Meditations</b> of Marcus Aurelius '
      '(A.D. 161&#8211;180). Marcus\'s insights and advice&#8212;on everything&#8212;have made it required.'
      '<br>In Gregory Hays\'s new translation&#8212;the first in thirty-five years.';

  Future<void> show(WidgetTester t, Widget w) => t.pumpWidget(
    L10nScope(
      l10n: L10n(deviceLanguage: 'en'),
      child: MaterialApp(
        home: Scaffold(body: SingleChildScrollView(child: w)),
      ),
    ),
  );

  Finder said(String s) => find.textContaining(s, findRichText: true);

  testWidgets('HTML tags and entities are drawn, not printed', (t) async {
    await show(t, const RichDescription(meditations));
    expect(said('<b>'), findsNothing);
    expect(said('&#8211;'), findsNothing);
    expect(said('161–180'), findsOneWidget);
    expect(said('advice—on everything—have'), findsOneWidget);
    expect(said('<br>'), findsNothing);
    expect(said('\nIn Gregory Hays'), findsOneWidget);
  });

  testWidgets('Markdown is drawn as formatting', (t) async {
    await show(
      t,
      const RichDescription(
        '# Title\n\nA **bold** and _slanted_ word.\n\n- one\n- two',
      ),
    );
    expect(said('**'), findsNothing);
    expect(said('# '), findsNothing);
    expect(said('A bold and slanted word.'), findsOneWidget);
    expect(said('•  one'), findsOneWidget);
  });

  testWidgets(
    'a script never runs and never shows; a javascript link is plain',
    (t) async {
      await show(
        t,
        const RichDescription(
          'Before<script>alert(1)</script> <a href="javascript:alert(1)">click</a> after '
          '<img src=x onerror="alert(1)"><a href="https://example.org/a">site</a>',
        ),
      );
      expect(said('alert'), findsNothing);
      expect(said('Before click after site'), findsOneWidget);
    },
  );

  testWidgets('plain words with a stray star or underscore are left alone', (
    t,
  ) async {
    await show(t, const RichDescription('2 * 3 = 6 and snake_case_name <3'));
    expect(said('2 * 3 = 6 and snake_case_name <3'), findsOneWidget);
  });

  testWidgets(
    'the field shows formatting, and the editor shows what is stored',
    (t) async {
      await show(
        t,
        InlineText(
          label: 'Description',
          value: meditations,
          rich: true,
          multiline: true,
          stacked: true,
          onSave: (_) async {},
        ),
      );
      expect(said('161–180'), findsOneWidget);
      await t.tap(find.byTooltip('Edit Description'));
      await t.pumpAndSettle();
      expect(find.byType(TextField), findsOneWidget);
      expect(
        (t.widget<TextField>(find.byType(TextField)).controller!).text,
        contains('<b>Meditations</b>'),
      );
    },
  );
}
