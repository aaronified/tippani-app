import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/screens/anthology_tools.dart';
import 'package:tippani/theme/material_surface.dart';

import '../support/work_page_rig.dart';

/// A name is the content on the thing's own page: it is read there in full, not cut to a few words and an ellipsis.
const _long =
    'The Extraordinarily Long and Winding Chronicle of a Title That Never Ends, Being a Complete and Unabridged '
    'Account, With Appendices, Footnotes, Errata, and a Preface by the Translator of the Translator (Vol. 1 of 12)';

/// Every piece of text on the screen that says exactly [text], and whether any of them was cut short.
bool _cut(WidgetTester tester, String text) => tester.allRenderObjects
    .whereType<RenderParagraph>()
    .where((p) => p.text.toPlainText() == text)
    .any((p) => p.didExceedMaxLines);

void main() {
  testWidgets('a work page opens on its whole title, however long', (
    tester,
  ) async {
    await WorkPageRig.open(tester, title: _long);
    expect(find.text(_long), findsWidgets);
    expect(_cut(tester, _long), isFalse);
  });

  testWidgets('an anthology poster with no picture shows the whole title', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 380,
            child: AnthologyPoster(name: '', title: _long),
          ),
        ),
      ),
    );
    expect(find.text(_long), findsOneWidget);
    expect(_cut(tester, _long), isFalse);
  });

  testWidgets(
    'a name too long for the bar goes onto a second line before it is cut',
    (tester) async {
      tester.view.physicalSize = const Size(412, 860);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      const name = 'People and characters in the whole library';
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(appBar: ShellAppBar(title: const Text(name))),
        ),
      );
      expect(find.text(name), findsOneWidget);
      expect(_cut(tester, name), isFalse);
      // and a name that fits stays as it was, in the bar's own type, on one line
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(appBar: ShellAppBar(title: const Text('Tags'))),
        ),
      );
      expect(_cut(tester, 'Tags'), isFalse);
    },
  );
}
