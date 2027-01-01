// The author's line on the player (finding A-13). A book by several authors is playing: the line is drawn whole
// and scrolls, as the title over it does, where it ended in an ellipsis. A short name is one centred line as
// before. Setup is a fake player reporting what is playing.
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/l10n/l10n.dart';
import 'package:tippani/listen/listen_kit.dart';
import 'package:tippani/listen/player/listen_controller.dart';
import 'package:tippani/listen/player/listen_prefs.dart';
import 'package:tippani/screens/listen/player_screen.dart';
import 'package:tippani/settings/preference_scope.dart';
import 'package:tippani/theme/app_theme.dart';

import '../support/fake_abs.dart';
import '../support/fake_listen.dart';
import '../support/fake_tippani.dart';

const _many =
    'Yuval Noah Harari, Daniel Kahneman, Amos Tversky and Richard Thaler, '
    'read by Derek Perkins';

void main() {
  Future<void> playing(WidgetTester t, String author) async {
    t.view.physicalSize = const Size(412, 860);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    SharedPreferences.setMockInitialValues({});
    final backend = FakeListenBackend();
    final connected = await connectedAbs(FakeAbs(), account: 'phone');
    final player = ListenController(backend);
    final prefs = ListenPrefs(scope: PreferenceScope(), player: player);
    await prefs.load();
    final kit = ListenKit(abs: connected.account, player: player, prefs: prefs);
    await t.pumpWidget(
      L10nScope(
        l10n: L10n(deviceLanguage: 'en'),
        child: MaterialApp(
          theme: buildTheme(const ColorScheme.light()),
          home: PlayerScreen(kit: kit),
        ),
      ),
    );
    addTearDown(() => t.pumpWidget(const SizedBox()));
    backend.push({...snapshotOf(playing: false), 'author': author});
    await t.pump();
    await t.pump();
  }

  testWidgets('several authors are drawn whole and scroll into view', (
    t,
  ) async {
    await playing(t, _many);
    expect(t.takeException(), isNull);
    final words = find.text(_many);
    expect(words, findsOneWidget);
    final p = t.renderObject<RenderParagraph>(words);
    expect(p.didExceedMaxLines, isFalse, reason: 'the author is cut');
    expect(p.size.width, greaterThan(412), reason: 'nothing to scroll');
    final end = t.getRect(words).right;
    // it waits a second and then moves along to its end
    await t.pump(const Duration(seconds: 2));
    await t.pump(const Duration(seconds: 3));
    expect(t.getRect(words).right, lessThan(end));
  });

  testWidgets('one author is a single centred line', (t) async {
    await playing(t, 'Yuval Noah Harari');
    final r = t.getRect(find.text('Yuval Noah Harari'));
    expect((r.left + r.right) / 2, closeTo(206, 1));
  });
}
