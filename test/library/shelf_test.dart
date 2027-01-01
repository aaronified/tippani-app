import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/api/server_call.dart';
import 'package:tippani/app_controller.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/screens/shelf_card.dart';
import 'package:tippani/settings/settings_store.dart';
import 'package:tippani/tools/work_details_source.dart';
import 'package:tippani/tools/work_edit_service.dart';

import '../support/fake_server.dart';
import '../support/memory_library.dart';

Work _work({
  WorkKind kind = WorkKind.book,
  int? serverId = 3,
  WorkDetails details = const WorkDetails(),
}) => Work(
  id: 1,
  kind: kind,
  title: 'Walden',
  creator: 'Thoreau',
  year: 1854,
  language: '',
  createdAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
  serverId: serverId,
  details: details,
);

/// A source that answers like the server: it moves the status and keeps a read log.
class _Shelf implements WorkDetailsSource {
  final puts = <(String, int)>[];
  final formats = <String>[];
  String? refuse;

  @override
  Future<WorkDetails?> fetch(Work work) async => null;

  @override
  Future<WorkDetails?> setStatus(
    Work work,
    String status, {
    int progress = 0,
    String format = 'text',
  }) async {
    formats.add(format);
    if (refuse != null) throw ServerException(refuse!);
    puts.add((status, progress));
    if (format == 'audio') {
      return work.details.copyWith(
        audioStatus: status,
        audioProgress: progress,
      );
    }
    return work.details.copyWith(
      status: status,
      progress: progress,
      reads: [
        ...work.details.reads,
        if (status == 'completed')
          const ReadEntry(
            startedAt: '2026-11-01',
            finishedAt: '2026-11-07',
            outcome: 'finished',
          ),
      ],
    );
  }
}

/// The edit service as far as the read log goes: it notes what it was asked.
class _Edit implements WorkEditService {
  final calls = <String>[];

  @override
  Future<void> setSeries(Work work, String name, double index) async {}

  @override
  bool get available => true;

  @override
  Future<void> addRead(
    Work work, {
    required String startedAt,
    required String finishedAt,
    required String outcome,
    String format = 'text',
  }) async => calls.add('add $outcome $format');

  @override
  Future<void> updateRead(
    int readId, {
    required String startedAt,
    required String finishedAt,
    required String outcome,
  }) async => calls.add('update $readId $outcome');

  @override
  Future<void> deleteRead(int readId) async => calls.add('delete $readId');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('the shelf record', () {
    test('reads the status, the progress and the read log', () {
      final d = WorkDetails.fromJson({
        'status': 'reading',
        'progress': 140,
        'reads': [
          {
            'started_at': '2026-01',
            'finished_at': '2026-03',
            'outcome': 'finished',
          },
          {'started_at': '2026-11-01', 'finished_at': '', 'outcome': 'open'},
          7,
        ],
      });
      expect(d.status, 'reading');
      expect(d.progress, 100, reason: 'kept between 0 and 100');
      expect(d.reads, hasLength(2));
      expect(d.timesFinished, 1);
      expect(WorkDetails.fromJson(d.toJson()).toJson(), d.toJson());
    });

    test('the in-progress word is the server\'s for each kind', () {
      expect(activeStatusOf(WorkKind.book), 'reading');
      expect(activeStatusOf(WorkKind.film), 'watching');
      expect(activeStatusOf(WorkKind.show), 'watching');
      expect(activeStatusOf(WorkKind.game), 'playing');
    });
  });

  group('the server', () {
    late FakeServer server;
    late PairedWorkDetails source;

    setUp(() async {
      SharedPreferences.setMockInitialValues({
        'server_url': 'https://q.example.org',
      });
      server = FakeServer();
      final controller = AppController(
        SettingsStore(
          await SharedPreferences.getInstance(),
          MemoryTokenVault(),
        ),
        clientFactory: server.factory,
      );
      await controller.load();
      await controller.pair('ABCD2345', 'My phone');
      source = PairedWorkDetails(controller);
      server.seed('/books', {'title': 'Walden', 'status': ''}, id: 3);
    });

    test(
      'a status is sent to the work\'s own route, and the answer kept',
      () async {
        final d = await source.setStatus(_work(), 'reading', progress: 30);
        expect(server.statusWrites.single, {
          'route': '/books',
          'id': 3,
          'status': 'reading',
          'progress': 30,
        });
        expect(d!.status, 'reading');
        expect(d.progress, 30);
      },
    );

    test('finishing adds a finished read', () async {
      final d = await source.setStatus(_work(), 'completed', progress: 100);
      expect(d!.timesFinished, 1);
    });

    test('a refusal arrives in the server\'s words', () async {
      await source.setStatus(_work(), 'completed', progress: 100);
      await expectLater(
        source.setStatus(_work(), 'paused'),
        throwsA(
          isA<ServerException>().having(
            (e) => e.message,
            'message',
            contains('can only be started again'),
          ),
        ),
      );
    });

    test('a work the server does not have is not asked', () async {
      expect(await source.setStatus(_work(serverId: null), 'reading'), isNull);
      expect(server.statusWrites, isEmpty);
    });
  });

  group('the card', () {
    late MemoryLibrary lib;
    late _Shelf shelf;
    late Work work;
    var changed = 0;

    Future<void> open(
      WidgetTester tester, {
      Work? w,
      bool paired = true,
    }) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      lib = MemoryLibrary();
      shelf = _Shelf();
      changed = 0;
      work = w ?? _work();
      await tester.pumpWidget(
        MaterialApp(
          home: DetailsScope(
            source: paired ? shelf : null,
            child: Scaffold(
              body: ShelfCard(
                work: work,
                store: lib,
                onChanged: () => changed++,
              ),
            ),
          ),
        ),
      );
    }

    testWidgets('offers the book\'s own words, and sends the one pressed', (
      tester,
    ) async {
      await open(tester);
      expect(find.text('Reading'), findsOneWidget);
      expect(find.text('Watching'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('shelf-reading')));
      await tester.pumpAndSettle();
      expect(shelf.puts.single.$1, 'reading');
      expect(changed, 1);
    });

    testWidgets('a book with an audiobook has a Book / Audiobook switch', (
      tester,
    ) async {
      await open(
        tester,
        w: _work().withDetails(
          const WorkDetails(
            status: 'completed',
            audioStatus: 'reading',
            audioProgress: 40,
          ),
        ),
      );
      expect(find.byKey(const ValueKey('shelf-format')), findsOneWidget);
      // a finished book yields to the audiobook being listened to, so the audiobook is shown first
      expect(find.text('Listening'), findsWidgets);
      await tester.tap(find.text('Book'));
      await tester.pumpAndSettle();
      expect(find.text('Listening'), findsNothing);
      await tester.tap(find.text('Audiobook'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('shelf-completed')));
      await tester.pumpAndSettle();
      expect(shelf.formats.last, 'audio');
      expect(shelf.puts.last.$1, 'completed');
    });

    testWidgets('no audiobook, no switch: the book alone, as before', (
      tester,
    ) async {
      await open(tester);
      expect(find.byKey(const ValueKey('shelf-format')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('shelf-reading')));
      await tester.pumpAndSettle();
      expect(shelf.formats.single, 'text');
    });

    testWidgets('a film says Watching, a game Playing', (tester) async {
      await open(tester, w: _work(kind: WorkKind.film));
      expect(find.text('Watching'), findsOneWidget);
      await open(tester, w: _work(kind: WorkKind.game));
      expect(find.text('Playing'), findsOneWidget);
    });

    testWidgets(
      'a work in progress shows its bar, and moving it sends the number',
      (tester) async {
        await open(
          tester,
          w: _work(details: const WorkDetails(status: 'reading', progress: 40)),
        );
        expect(find.text('40%'), findsOneWidget);
        await tester.drag(find.byType(Slider), const Offset(120, 0));
        await tester.pumpAndSettle();
        expect(shelf.puts.single.$1, 'reading');
        expect(shelf.puts.single.$2, greaterThan(40));
      },
    );

    testWidgets('finished shows how many times', (tester) async {
      await open(
        tester,
        w: _work(
          details: const WorkDetails(
            status: 'completed',
            progress: 100,
            reads: [
              ReadEntry(
                startedAt: '2025',
                finishedAt: '2025',
                outcome: 'finished',
              ),
              ReadEntry(
                startedAt: '2026',
                finishedAt: '2026',
                outcome: 'finished',
              ),
            ],
          ),
        ),
      );
      expect(find.text('Finished 2 times.'), findsOneWidget);
      expect(find.byType(Slider), findsNothing);
    });

    testWidgets('a refusal is shown in the server\'s words', (tester) async {
      await open(tester);
      shelf.refuse = 'a completed book can only be started again';
      await tester.tap(find.byKey(const ValueKey('shelf-paused')));
      await tester.pumpAndSettle();
      expect(
        find.text('a completed book can only be started again'),
        findsOneWidget,
      );
      expect(changed, 0);
    });

    testWidgets(
      'with no server the card reads and explains, and does not send',
      (tester) async {
        await open(tester, paired: false);
        // nothing to press that could not work, and nothing said of a server the phone does not have
        expect(find.byType(ChoiceChip), findsNothing);
        expect(find.byType(Slider), findsNothing);
        expect(find.textContaining('server'), findsNothing);
        expect(find.textContaining('Status'), findsOneWidget);
        expect(shelf.puts, isEmpty);
      },
    );

    testWidgets('the button says where the reader is, and opens the choices', (
      tester,
    ) async {
      final shelf = _Shelf();
      await tester.pumpWidget(
        MaterialApp(
          home: DetailsScope(
            source: shelf,
            child: Scaffold(
              body: ShelfButton(
                work: _work(
                  details: const WorkDetails(status: 'reading', progress: 40),
                ),
                store: MemoryLibrary(),
                onChanged: () {},
              ),
            ),
          ),
        ),
      );
      expect(find.text('Reading · 40%'), findsOneWidget);
      expect(find.byKey(const ValueKey('shelf-paused')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('shelf-button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('shelf-paused')));
      await tester.pumpAndSettle();
      expect(shelf.puts.single.$1, 'paused');
    });
  });

  testWidgets('the sheet and the date typed in it stay above the keyboard', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => DetailsScope(
          source: _Shelf(),
          child: WorkEditScope(service: _Edit(), child: child!),
        ),
        home: Scaffold(
          body: ShelfButton(
            work: _work(
              details: const WorkDetails(
                status: 'completed',
                reads: [
                  ReadEntry(
                    id: 11,
                    startedAt: '2016-01-03',
                    finishedAt: '2016-01-28',
                    outcome: 'finished',
                  ),
                ],
              ),
            ),
            store: MemoryLibrary(),
            onChanged: () {},
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('shelf-button')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byKey(const ValueKey('read-ended-11')),
        matching: find.textContaining('2016'),
      ),
    );
    await tester.pumpAndSettle();
    final typing = find.byType(EditableText);
    expect(typing, findsOneWidget);
    tester.view.viewInsets = const FakeViewPadding(bottom: 340);
    await tester.showKeyboard(typing);
    await tester.pumpAndSettle();
    expect(tester.getRect(typing).bottom, lessThanOrEqualTo(800 - 340));
  });

  group('the reads in the sheet', () {
    Future<_Edit> open(WidgetTester tester) async {
      tester.view.physicalSize = const Size(800, 2000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final edit = _Edit();
      await tester.pumpWidget(
        MaterialApp(
          home: DetailsScope(
            source: _Shelf(),
            child: WorkEditScope(
              service: edit,
              child: Scaffold(
                body: SingleChildScrollView(
                  child: ShelfCard(
                    work: _work(
                      details: const WorkDetails(
                        status: 'completed',
                        reads: [
                          ReadEntry(
                            id: 11,
                            startedAt: '2016-01-03',
                            finishedAt: '2016-01-28',
                            outcome: 'finished',
                          ),
                        ],
                      ),
                    ),
                    store: MemoryLibrary(),
                    onChanged: () {},
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      return edit;
    }

    testWidgets('a past read shows its dates and can be taken out', (
      tester,
    ) async {
      final edit = await open(tester);
      expect(find.text('3 January 2016'), findsOneWidget);
      expect(find.text('28 January 2016'), findsOneWidget);
      await tester.tap(find.byTooltip('Delete'));
      await tester.pumpAndSettle();
      expect(edit.calls, isEmpty);
      await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
      await tester.pumpAndSettle();
      expect(edit.calls, ['delete 11']);
    });

    testWidgets('how it ended can be changed', (tester) async {
      final edit = await open(tester);
      await tester.tap(find.byKey(const ValueKey('read-outcome-11')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('read-outcome-abandoned')));
      await tester.pumpAndSettle();
      expect(edit.calls, ['update 11 abandoned']);
    });

    testWidgets('Add a read logs one finished today', (tester) async {
      final edit = await open(tester);
      await tester.tap(find.byKey(const ValueKey('add-read')));
      await tester.pumpAndSettle();
      expect(edit.calls, ['add finished text']);
    });
  });
}
