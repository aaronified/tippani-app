import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/l10n/l10n.dart';
import 'package:tippani/listen/listen_kit.dart';
import 'package:tippani/listen/player/listen_controller.dart';
import 'package:tippani/listen/player/listen_prefs.dart';
import 'package:tippani/screens/listen/abs_cover.dart';
import 'package:tippani/screens/listen/continue_row.dart';
import 'package:tippani/settings/preference_scope.dart';
import 'package:tippani/theme/app_theme.dart';

import '../support/fake_abs.dart';
import '../support/fake_listen.dart';
import '../support/fake_tippani.dart';

// Home's Continue listening with one book whose title is long (finding A-11). A reader sees the title beside the
// cover, using the width that stood empty, where it ran down a column as narrow as the cover; a short title stays
// under its cover. Setup is a fake Audiobookshelf with one book in progress.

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

  const long =
      'The Remarkably Long and Winding Chronicle of a Title That Never Ends';

  testWidgets('one book with a long title: the title stands beside the '
      'cover and is wider than it', (t) async {
    final p = await shown(t, long, const Size(412, 915), 1);
    expect(p.didExceedMaxLines, isFalse);
    final title = t.getRect(find.text(long));
    final cover = t.getRect(find.byType(AbsCover));
    expect(title.left, greaterThan(cover.right));
    expect(title.top, lessThan(cover.bottom));
    expect(title.width, greaterThan(cover.width));
    expect(title.right, lessThanOrEqualTo(412 - 16));
    // the whole tile still opens the book's menu on a long press
    await t.longPress(find.text(long));
    await t.pumpAndSettle();
    expect(find.text('Remove from currently playing'), findsOneWidget);
  });

  testWidgets('a short title stays under its cover', (t) async {
    await shown(t, 'Sapiens', const Size(412, 915), 1);
    final title = t.getRect(find.text('Sapiens'));
    final cover = t.getRect(find.byType(AbsCover));
    expect(title.top, greaterThanOrEqualTo(cover.bottom));
  });
}
