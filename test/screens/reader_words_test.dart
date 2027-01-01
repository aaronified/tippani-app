import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/admin/admin_service.dart';
import 'package:tippani/harness/app_log.dart';
import 'package:tippani/harness/files.dart';
import 'package:tippani/harness/harness.dart' show BackupPicker;
import 'package:tippani/harness/log_screen.dart';
import 'package:tippani/harness/server_log_screen.dart';
import 'package:tippani/l10n/l10n.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/screens/admin_update_screen.dart';
import 'package:tippani/screens/boards_screen.dart';
import 'package:tippani/screens/library_screen.dart';
import 'package:tippani/screens/quote_form_screen.dart';
import 'package:tippani/screens/stats_screen.dart';
import 'package:tippani/screens/work_form_screen.dart';
import 'package:tippani/screens/works_view.dart';
import 'package:tippani/settings/preference_scope.dart';
import 'package:tippani/theme/tabler.dart';
import 'package:tippani/tools/server_tools.dart';

import '../server_log_test.dart' show paired;
import '../support/fake_admin.dart';
import '../support/fake_server.dart';
import '../support/memory_library.dart';

// The words a reader is shown (#398, #427): in their language, their dates and names of things, and a count that
// agrees with its noun.

class _Picker implements BackupPicker {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Stats implements ServerTools {
  _Stats(this.data);
  final LibraryStats data;
  @override
  bool get available => true;
  @override
  Future<LibraryStats> stats() async => data;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// [screen] on a tall phone, with the app in [language].
Future<void> open(
  WidgetTester t,
  Widget screen, {
  String language = 'en',
}) async {
  t.view.physicalSize = const Size(800, 3000);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final l = (await t.runAsync(() async {
    final l = L10n(deviceLanguage: language)..use(language);
    await l.loaded;
    return l;
  }))!;
  Tr.current = l;
  addTearDown(() => Tr.current = null);
  await t.pumpWidget(
    L10nScope(
      l10n: l,
      child: MaterialApp(home: screen),
    ),
  );
  await t.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('a form says why it was refused in Bengali', () {
    testWidgets('a work deleted while it was being edited', (t) async {
      final lib = MemoryLibrary();
      final w = await lib.addWork(const WorkDraft(title: 'Walden'));
      await lib.deleteWork(w.id);
      await open(
        t,
        WorkFormScreen(store: lib, work: w),
        language: 'bn',
      );
      await t.enterText(find.byType(TextField).first, 'Walden Pond');
      await t.pump();
      await t.tap(find.widgetWithText(TextButton, 'সেভ'));
      await t.pumpAndSettle();
      expect(find.text('এই উৎসটা আর নেই।'), findsOneWidget);
      expect(find.textContaining('No such work'), findsNothing);
    });

    testWidgets('a quote deleted while it was being edited', (t) async {
      final lib = MemoryLibrary();
      final q = await lib.addQuote(QuoteDraft(text: 'Simplify.'));
      await lib.deleteQuote(q.id);
      await open(
        t,
        QuoteFormScreen(store: lib, quote: q),
        language: 'bn',
      );
      await t.enterText(
        find.widgetWithText(TextField, 'Simplify.'),
        'Simplify, simplify.',
      );
      await t.pump();
      await t.tap(find.widgetWithText(TextButton, 'সেভ'));
      await t.pumpAndSettle();
      expect(find.text('এই উদ্ধৃতিটা আর নেই।'), findsOneWidget);
      expect(find.textContaining('No such quote'), findsNothing);
    });

    testWidgets('a board with a name already taken', (t) async {
      final lib = MemoryLibrary();
      await lib.addBoard('Proverbs');
      await open(t, BoardsScreen(store: lib), language: 'bn');
      await t.tap(find.byIcon(Ti.plus).last);
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField).first, 'Proverbs');
      await t.pump();
      await t.tap(find.byType(FilledButton).last);
      await t.pumpAndSettle();
      expect(find.text('এই নামে আগে থেকেই একটা বোর্ড আছে।'), findsOneWidget);
    });
  });

  testWidgets('the server\'s publishing date is read out as a date', (t) async {
    final admin = FakeAdmin()
      ..update = const UpdateInfo(
        current: 'v3.23.3',
        latest: 'v3.23.3',
        publishedAt: '2026-12-20T12:00:00Z',
      );
    await open(t, AdminUpdateScreen(service: admin));
    expect(find.text('Published 20 December 2026'), findsOneWidget);
  });

  testWidgets('works from before the common era are headed by their decade '
      'there, and kept apart from the first decade after it', (t) async {
    SharedPreferences.setMockInitialValues({
      PreferenceScope.instance.key(PrefKeys.library('t', 'group')): 'decade',
    });
    final lib = MemoryLibrary();
    for (final (title, year) in const [
      ('The Republic', -375),
      ('An Early Ode', -5),
      ('A Later Letter', 4),
      ('Emma', 1815),
    ]) {
      await lib.addWork(WorkDraft(title: title, year: year));
    }
    await open(
      t,
      Scaffold(
        body: WorksView(
          works: await lib.works(),
          onOpen: (_) {},
          sectionKey: 't',
        ),
      ),
    );
    final heads = ['1810s', '1–9', '1–9 BCE', '370s BCE'];
    for (final h in heads) {
      expect(find.text(h), findsOneWidget, reason: h);
    }
    final down = [for (final h in heads) t.getTopLeft(find.text(h)).dy];
    expect(down, [...down]..sort(), reason: 'newest first');
    expect(find.textContaining('-370'), findsNothing);
  });

  testWidgets('a breakdown of one says one author, not one authors', (t) async {
    await open(
      t,
      StatsScreen(
        tools: _Stats(
          LibraryStats.fromJson({
            'breakdown': {
              'authors': {
                'count': 1,
                'top': [
                  {'name': 'Ursula K. Le Guin', 'works': 1, 'quotes': 2},
                ],
              },
            },
          }),
        ),
      ),
    );
    expect(find.text('1 author'), findsOneWidget);
    expect(find.text('1 authors'), findsNothing);
  });

  testWidgets('a director is not announced as an author', (t) async {
    final handle = t.ensureSemantics();
    final lib = MemoryLibrary();
    await lib.addWork(
      const WorkDraft(
        title: 'Casablanca',
        creator: 'Michael Curtiz',
        kind: WorkKind.film,
      ),
    );
    await lib.addWork(
      const WorkDraft(title: 'Walden', creator: 'Michael Thoreau'),
    );
    await open(t, LibraryScreen(store: lib, picker: _Picker()));
    await t.enterText(find.byType(TextField).first, 'Michael');
    await t.pumpAndSettle();
    expect(
      find.bySemanticsLabel(RegExp('^Director Michael Curtiz')),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel(RegExp('^Author Michael Thoreau')),
      findsOneWidget,
    );
    handle.dispose();
  });

  testWidgets('the line between the app log\'s runs is in Bengali', (t) async {
    final files = MemoryAppFiles();
    final first = AppLog(files: files);
    await first.start(version: '0.1.0');
    await first.flush();
    final log = AppLog(files: files);
    await log.start(version: '0.1.0');
    await log.flush();
    await open(t, LogScreen(log: log), language: 'bn');
    await t.tap(find.byType(Switch));
    await t.pumpAndSettle();
    expect(find.textContaining('উপরে আগের বারগুলো'), findsOneWidget);
    expect(find.textContaining('earlier runs above'), findsNothing);
  });

  testWidgets('a server log refused with no words shows the status number', (
    t,
  ) async {
    final server = FakeServer(admin: true)
      ..extra = (request, path) async => path == '/admin/logs'
          ? http.Response('', 500, reasonPhrase: '')
          : null;
    final r = await paired(server);
    await open(t, ServerLogScreen(controller: r.controller));
    expect(
      find.text('The server could not give its log (HTTP 500).'),
      findsOneWidget,
    );
  });
}
