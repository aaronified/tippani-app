import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/app.dart';
import 'package:tippani/app_controller.dart';
import 'package:tippani/harness/harness.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/screens/library_widgets.dart' show EmptyState;
import 'package:tippani/screens/quote_context_screen.dart';
import 'package:tippani/screens/source_files_screen.dart';
import 'package:tippani/settings/settings_store.dart';
import 'package:tippani/sources/sources_service.dart';
import 'package:tippani/tools/quote_context.dart';

import '../support/fake_sources.dart';
import '../support/memory_library.dart';

/// Answers that there is nothing stored until [found] is set.
class _Source implements QuoteContextSource {
  QuoteContext? found;
  var asked = 0;

  @override
  Future<QuoteContext?> fetch(
    Quote quote,
    Work? work, {
    int? before,
    int? after,
  }) async {
    asked++;
    return found;
  }
}

final _quote = Quote(
  id: 1,
  workId: 1,
  text: 'Simplify, simplify.',
  translation: '',
  language: '',
  speaker: '',
  chapter: '',
  location: '',
  note: '',
  color: 'yellow',
  favorite: false,
  notedAt: DateTime.utc(2026),
  source: 'manual',
  createdAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
  tags: const [],
  serverId: 7,
);

Work _work(WorkKind kind) => Work(
  id: 1,
  kind: kind,
  title: 'Walden',
  creator: '',
  year: null,
  language: '',
  createdAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
);

/// A quote no file holds: the app's empty state, what to do about it, and the way there.
void main() {
  late _Source source;
  late int opened;

  Future<void> open(
    WidgetTester tester,
    Work? work, {
    bool canAttach = true,
  }) async {
    source = _Source();
    opened = 0;
    await tester.pumpWidget(
      SourcesScope(
        open: !canAttach ? null : (_) async => opened++,
        child: ContextScope(
          source: source,
          child: MaterialApp(
            home: QuoteContextScreen(quote: _quote, work: work),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  for (final (kind, hint) in [
    (WorkKind.book, 'Attach its ebook or text file in Source files'),
    (WorkKind.film, 'Attach its subtitles in Source files'),
    (WorkKind.show, 'Attach its subtitles in Source files'),
  ]) {
    testWidgets('a ${kind.name} says which file to attach and offers Source '
        'files', (tester) async {
      await open(tester, _work(kind));
      expect(find.byType(EmptyState), findsOneWidget);
      expect(find.text('No lines around this quote'), findsOneWidget);
      expect(find.textContaining(hint), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Source files'), findsOneWidget);
    });
  }

  for (final (name, work) in [
    ('a game', _work(WorkKind.game)),
    ('a quote of no work', null),
  ]) {
    testWidgets('$name can have no file, so no way to attach one is offered', (
      tester,
    ) async {
      await open(tester, work);
      expect(find.byType(EmptyState), findsOneWidget);
      expect(find.textContaining('can have a source file'), findsOneWidget);
      expect(find.byType(FilledButton), findsNothing);
    });
  }

  testWidgets('with no server to attach on there is no button', (tester) async {
    await open(tester, _work(WorkKind.book), canAttach: false);
    expect(find.byType(EmptyState), findsOneWidget);
    expect(find.byType(FilledButton), findsNothing);
  });

  testWidgets('back from Source files the server is asked again', (
    tester,
  ) async {
    await open(tester, _work(WorkKind.book));
    expect(source.asked, 1);
    source.found = QuoteContext.fromJson({
      'before': 'Earlier paragraph.',
      'body': 'Simplify, simplify.',
      'after': '',
      'unit': 'paragraph',
      'span': {'before': 1, 'after': 0},
      'stored': {'before': 1, 'after': 0},
    });
    await tester.tap(find.text('Source files'));
    await tester.pumpAndSettle();
    expect(opened, 1);
    expect(source.asked, 2);
    expect(find.text('Earlier paragraph.'), findsOneWidget);
  });

  testWidgets('in the app the button opens the Source files screen', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final store = SettingsStore(
      await SharedPreferences.getInstance(),
      MemoryTokenVault(),
    );
    final controller = AppController(store);
    final harness = Harness.fake(
      store,
      controller: controller,
      library: MemoryLibrary(),
      sources: FakeSources(),
      contexts: _Source(),
    );
    await tester.pumpWidget(
      TippaniApp(controller: controller, harness: harness),
    );
    await tester.pumpAndSettle();
    tester
        .state<NavigatorState>(find.byType(Navigator).first)
        .push(
          MaterialPageRoute<void>(
            builder: (_) =>
                QuoteContextScreen(quote: _quote, work: _work(WorkKind.book)),
          ),
        );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Source files'));
    await tester.pumpAndSettle();
    expect(find.byType(SourceFilesScreen), findsOneWidget);
  });
}
