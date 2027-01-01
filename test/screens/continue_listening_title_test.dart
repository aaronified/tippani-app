import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/l10n/l10n.dart';
import 'package:tippani/listen/listen_kit.dart';
import 'package:tippani/listen/player/listen_controller.dart';
import 'package:tippani/listen/player/listen_prefs.dart';
import 'package:tippani/screens/listen/continue_row.dart';
import 'package:tippani/settings/preference_scope.dart';
import 'package:tippani/theme/app_theme.dart';

import '../support/fake_abs.dart';
import '../support/fake_listen.dart';
import '../support/fake_tippani.dart';

// Home's Continue listening says the whole title, broken between words (issue #360): what is checked is how the title
// is drawn under its cover.

void main() {
  Future<RenderParagraph> shown(
    WidgetTester t,
    String title,
    Size size,
    double scale,
  ) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    SharedPreferences.setMockInitialValues({});
    final server = FakeAbs();
    ((server.book['media']! as Map)['metadata']! as Map)['title'] = title;
    final connected = await connectedAbs(server, account: 'phone');
    final player = ListenController(FakeListenBackend());
    final prefs = ListenPrefs(scope: PreferenceScope(), player: player);
    await prefs.load();
    final kit = ListenKit(abs: connected.account, player: player, prefs: prefs);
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
          home: Scaffold(
            body: SingleChildScrollView(child: ContinueListeningRow(kit: kit)),
          ),
        ),
      ),
    );
    addTearDown(() => t.pumpWidget(const SizedBox()));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    return t.renderObject<RenderParagraph>(find.text(title));
  }

  /// Every word of [title] stands on one line, and no line is left out.
  void expectWhole(RenderParagraph p, String title) {
    expect(p.didExceedMaxLines, isFalse, reason: 'the title is cut');
    for (final word in RegExp(r'\S+').allMatches(title)) {
      final tops = {
        for (final box in p.getBoxesForSelection(
          TextSelection(baseOffset: word.start, extentOffset: word.end),
        ))
          box.top.round(),
      };
      expect(tops, hasLength(1), reason: '"${word[0]}" is broken or missing');
    }
  }

  // the test's font is a square a letter, so its words are far wider than the app's: the longest here is wider than a
  // cover and narrower than the page
  const long =
      'The Remarkably Long and Winding Chronicle of a Title That Never Ends';

  for (final size in const [Size(360, 640), Size(412, 915)]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('a long title is said whole at ${size.width.round()} and '
          '${(scale * 100).round()}%', (t) async {
        expectWhole(await shown(t, long, size, scale), long);
        final title = t.getRect(find.text(long));
        expect(title.right, lessThanOrEqualTo(size.width - 16));
      });
    }
  }

  testWidgets('a short title keeps its cover\'s width', (t) async {
    await shown(t, 'Sapiens', const Size(412, 915), 1);
    expect(t.getSize(find.text('Sapiens')).width, lessThanOrEqualTo(96));
  });
}
