import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/app.dart';
import 'package:tippani/app_controller.dart';
import 'package:tippani/harness/harness.dart';
import 'package:tippani/listen/listen_kit.dart';
import 'package:tippani/listen/player/listen_controller.dart';
import 'package:tippani/listen/player/listen_prefs.dart';
import 'package:tippani/settings/preference_scope.dart';
import 'package:tippani/settings/settings_store.dart';

import '../support/fake_abs.dart';
import '../support/fake_tippani.dart';
import '../support/fake_listen.dart';
import '../support/memory_library.dart';

Map<String, Object?> book(String id, String title) => {
  'itemId': id,
  'title': title,
  'author': 'Yuval Noah Harari',
  'state': 'done',
  'bytesDone': 9463408,
  'bytesTotal': 9463408,
  'bytesPerSecond': 0,
  'tracks': 1,
  'error': null,
};

void main() {
  late FakeListenBackend backend;
  late ListenKit kit;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    backend = FakeListenBackend();
    final abs = (await connectedAbs(FakeAbs(), account: 'phone')).account;
    final player = ListenController(backend);
    final prefs = ListenPrefs(scope: PreferenceScope(), player: player);
    await prefs.load();
    kit = ListenKit(abs: abs, player: player, prefs: prefs);
  });

  Future<void> open(WidgetTester t, {Size size = const Size(800, 2400)}) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final store = SettingsStore(
      await SharedPreferences.getInstance(),
      MemoryTokenVault(),
    );
    final c = AppController(store);
    await c.load();
    await t.pumpWidget(
      TippaniApp(
        controller: c,
        harness: Harness.fake(
          store,
          controller: c,
          library: MemoryLibrary(),
          listen: kit,
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  Future<void> goDownloads(WidgetTester t) async {
    await t.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Downloads'),
      ),
    );
    await t.pumpAndSettle();
  }

  testWidgets(
    'the bottom tabs float: clear of the screen\'s edges, with a shadow under them',
    (t) async {
      await open(t);
      final screen = t.view.physicalSize / t.view.devicePixelRatio;
      final bar = t.getRect(find.byType(NavigationBar));
      expect(bar.left, greaterThanOrEqualTo(8));
      expect(screen.width - bar.right, greaterThanOrEqualTo(8));
      expect(screen.height - bar.bottom, greaterThanOrEqualTo(8));
      final card = t.widget<Container>(
        find.byKey(const ValueKey('floating-tabs')),
      );
      expect((card.decoration as BoxDecoration).boxShadow, isNotEmpty);
      expect(
        card.foregroundDecoration,
        isNotNull,
        reason: 'an edge line, so the card is seen on a dark page',
      );
    },
  );

  testWidgets(
    'the page runs behind the floating tabs, with no band under them',
    (t) async {
      await open(t);
      final screen = t.view.physicalSize / t.view.devicePixelRatio;
      final page = t.getRect(find.byType(IndexedStack).first);
      final bar = t.getRect(find.byType(NavigationBar));
      expect(page.bottom, screen.height);
      expect(page.bottom, greaterThan(bar.top));
    },
  );

  testWidgets('at 150% text every bottom tab still shows its name, whole', (
    t,
  ) async {
    t.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    await open(t, size: const Size(440, 1100));
    final bar = find.byType(NavigationBar);
    final names = [
      for (final d in t.widget<NavigationBar>(bar).destinations)
        (d as NavigationDestination).label,
    ];
    expect(names, containsAll(['Boards', 'Downloads', 'Settings']));
    for (final name in names) {
      final label = find.descendant(of: bar, matching: find.text(name));
      expect(label, findsOneWidget, reason: name);
      // a tab whose name is hidden keeps the words in the bar but draws them clear
      final fade = t.widget<FadeTransition>(
        find.ancestor(of: label, matching: find.byType(FadeTransition)).first,
      );
      expect(fade.opacity.value, 1, reason: '$name is shown');
      final tab = t.getRect(
        find
            .ancestor(of: label, matching: find.byType(NavigationDestination))
            .first,
      );
      final words = t.getRect(label);
      expect(words.width, lessThanOrEqualTo(tab.width), reason: name);
      expect(
        t.renderObject<RenderParagraph>(label).didExceedMaxLines,
        isFalse,
        reason: name,
      );
    }
  });

  testWidgets(
    'the bottom bar has a Downloads tab, and it says when nothing is downloaded',
    (t) async {
      await open(t);
      await goDownloads(t);
      expect(find.textContaining('No books on this phone yet'), findsOneWidget);
    },
  );

  testWidgets(
    'books from Audiobookshelf are listed under their source, with the total',
    (t) async {
      await open(t);
      backend.pushDownloads([book('a', 'Sapiens'), book('b', 'Homo Deus')]);
      await t.pump();
      await goDownloads(t);
      expect(find.text('AUDIOBOOKS · AUDIOBOOKSHELF'), findsOneWidget);
      expect(find.text('Sapiens'), findsOneWidget);
      expect(find.text('Homo Deus'), findsOneWidget);
      expect(find.textContaining('Total on this phone'), findsOneWidget);
      // the total has a line of its own, under the group's name and not beside it
      final header = t.getRect(find.text('AUDIOBOOKS · AUDIOBOOKSHELF'));
      final total = t.getRect(find.textContaining('Total on this phone'));
      expect(total.top, greaterThanOrEqualTo(header.bottom));
      expect(
        total.bottom,
        lessThanOrEqualTo(t.getRect(find.text('Sapiens')).top),
      );
    },
  );

  testWidgets(
    'at 150% text the source\'s name is whole: the total moves down rather than break it',
    (t) async {
      t.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      // the test font is wider than the app's: at this width the name fits a line of its own, not beside the total
      await open(t, size: const Size(512, 1100));
      backend.pushDownloads([book('a', 'Sapiens'), book('b', 'Homo Deus')]);
      await t.pump();
      await goDownloads(t);
      final words = t.renderObject<RenderParagraph>(
        find.text('AUDIOBOOKS · AUDIOBOOKSHELF'),
      );
      expect(
        words.size.width,
        greaterThanOrEqualTo(words.getMaxIntrinsicWidth(double.infinity)),
        reason: 'the source name was broken over two lines',
      );
    },
  );

  testWidgets('deleting a book from the tab asks first and then removes it', (
    t,
  ) async {
    await open(t);
    backend.pushDownloads([book('a', 'Sapiens')]);
    await t.pump();
    await goDownloads(t);
    await t.tap(find.byTooltip('Delete download'));
    await t.pumpAndSettle();
    expect(backend.methods, isNot(contains('deleteDownload')));
    await t.tap(find.text('Remove'));
    await t.pumpAndSettle();
    expect(backend.methods.last, 'deleteDownload');
  });
}
