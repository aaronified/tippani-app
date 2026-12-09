// What a reader sees of a book's ratings and file types (Tippani ADR-0954; the app's ADR-0075): the pills under a work's
// title, the ratings beside them (solid and gold when the reader's own, hollow and grey when inherited, a headphone for the
// audiobook's), the rating filter's scope, and the two rows of stars on the work's page.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/library/work_filters.dart';
import 'package:tippani/library/work_rating.dart';
import 'package:tippani/screens/library_widgets.dart';
import 'package:tippani/screens/work_filter_ui.dart';
import 'package:tippani/theme/tabler.dart';

import '../support/work_page_rig.dart';

int _n = 2000;

Work _w(
  String title, {
  List<FileFormat>? formats,
  int rating = 0,
  int audioRating = 0,
  InheritedRating? bookIn,
  InheritedRating? audioIn,
  WorkKind kind = WorkKind.book,
}) => Work(
  id: ++_n,
  kind: kind,
  title: title,
  creator: '',
  year: 1900,
  language: '',
  createdAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
  details: WorkDetails(
    formats: formats,
    rating: rating,
    audioRating: audioRating,
    bookInherited: bookIn,
    audioInherited: audioIn,
  ),
);

const _epub = FileFormat('EPUB', extension: 'epub', source: 'grimmory');
const _pdf = FileFormat('PDF', extension: 'pdf', source: 'grimmory');
const _audiobook = FileFormat('AUDIOBOOK', source: 'grimmory');

void main() {
  Future<void> row(
    WidgetTester tester,
    Work w, {
    WorkForms forms = const WorkForms(),
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: WorkFormsRow(work: w, forms: forms),
        ),
      ),
    );
  }

  group('the pills under a title', () {
    testWidgets('the real file types, and Audiobook, replace Book file', (
      tester,
    ) async {
      await row(tester, _w('A', formats: const [_epub, _pdf, _audiobook]));
      expect(find.text('EPUB'), findsOneWidget);
      expect(find.text('PDF'), findsOneWidget);
      expect(find.text('Audiobook'), findsOneWidget);
      expect(find.text('Book file'), findsNothing);
    });

    testWidgets('a work with no named type says Book file as before', (
      tester,
    ) async {
      await row(tester, _w('A'), forms: const WorkForms(file: true));
      expect(find.text('Book file'), findsOneWidget);
    });

    testWidgets('a named type shows once and not beside Book file', (
      tester,
    ) async {
      await row(
        tester,
        _w('A', formats: const [_epub, _epub]),
        forms: const WorkForms(file: true),
      );
      expect(find.text('EPUB'), findsOneWidget);
      expect(find.text('Book file'), findsNothing);
    });

    testWidgets('a book the server says has no file gets a Notes only pill', (
      tester,
    ) async {
      await row(tester, _w('A', formats: const []));
      expect(find.text('Notes only'), findsOneWidget);
    });

    testWidgets(
      'no Notes only where the server did not say, or the phone holds a file',
      (tester) async {
        await row(tester, _w('A'));
        expect(find.text('Notes only'), findsNothing);
        await row(
          tester,
          _w('B', formats: const []),
          forms: const WorkForms(file: true),
        );
        expect(find.text('Notes only'), findsNothing);
      },
    );

    testWidgets('a film is not given a Notes only pill', (tester) async {
      await row(tester, _w('A', formats: const [], kind: WorkKind.film));
      expect(find.text('Notes only'), findsNothing);
    });
  });

  group('the ratings beside them', () {
    testWidgets(
      'the reader\'s own is a solid star; the audiobook\'s a headphone',
      (tester) async {
        await row(
          tester,
          _w(
            'A',
            formats: const [_epub, _audiobook],
            rating: 9,
            audioRating: 7,
          ),
        );
        final book = find.byKey(const ValueKey('rating-mark-book'));
        final audio = find.byKey(const ValueKey('rating-mark-audio'));
        expect(book, findsOneWidget);
        expect(audio, findsOneWidget);
        expect(
          find.descendant(of: book, matching: find.byIcon(Ti.starFilled)),
          findsOneWidget,
        );
        expect(
          find.descendant(of: book, matching: find.text('4.5')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: audio, matching: find.byIcon(Ti.headphones)),
          findsOneWidget,
        );
        expect(
          find.descendant(of: audio, matching: find.text('3.5')),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'an inherited one is a hollow star, and holding it names the source',
      (tester) async {
        await row(
          tester,
          _w(
            'A',
            formats: const [_epub],
            bookIn: const InheritedRating(8, 'grimmory'),
          ),
        );
        final book = find.byKey(const ValueKey('rating-mark-book'));
        expect(
          find.descendant(of: book, matching: find.byIcon(Ti.star)),
          findsOneWidget,
        );
        expect(
          find.descendant(of: book, matching: find.byIcon(Ti.starFilled)),
          findsNothing,
        );
        await tester.longPress(book);
        await tester.pumpAndSettle();
        expect(
          find.text('From Grimmory, until you rate it: 4.0 of 5 stars'),
          findsOneWidget,
        );
      },
    );

    testWidgets('the reader\'s own beats an inherited one', (tester) async {
      await row(
        tester,
        _w(
          'A',
          formats: const [_epub],
          rating: 6,
          bookIn: const InheritedRating(10, 'grimmory'),
        ),
      );
      final book = find.byKey(const ValueKey('rating-mark-book'));
      expect(
        find.descendant(of: book, matching: find.text('3.0')),
        findsOneWidget,
      );
      expect(find.text('5.0'), findsNothing);
    });

    testWidgets('a work with no rating shows no mark', (tester) async {
      await row(tester, _w('A', formats: const [_epub]));
      expect(find.byKey(const ValueKey('rating-mark-book')), findsNothing);
      expect(find.byKey(const ValueKey('rating-mark-audio')), findsNothing);
    });
  });

  group('the filter sheet', () {
    final works = [
      _w('A', formats: const [_epub], rating: 9),
      _w('B', formats: const [_pdf, _audiobook], audioRating: 9),
      _w('C', formats: const []),
    ];

    Future<void> sheet(
      WidgetTester tester, {
      List<Work>? ws,
      WorkFilters filters = WorkFilters.none,
      List<WorkFilters>? seen,
    }) async {
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showWorkFilterSheet(
                  context,
                  works: ws ?? works,
                  sets: WorkFormSets.none,
                  filters: filters,
                  catalogue: false,
                  onChanged: (f) => seen?.add(f),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    testWidgets('File type lists the types the library has, with counts', (
      tester,
    ) async {
      await sheet(tester);
      expect(find.byKey(const ValueKey('filter-form-epub')), findsOneWidget);
      expect(find.byKey(const ValueKey('filter-form-pdf')), findsOneWidget);
      expect(find.byKey(const ValueKey('filter-form-audio')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('filter-form-notesOnly')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('filter-form-mobi')), findsNothing);
      expect(find.byKey(const ValueKey('filter-form-file')), findsNothing);
      final epub = find.byKey(const ValueKey('filter-form-epub'));
      expect(
        find.descendant(of: epub, matching: find.text('1')),
        findsOneWidget,
      );
    });

    testWidgets('with no named type it offers Book file as before', (
      tester,
    ) async {
      await sheet(tester, ws: [_w('A'), _w('B')]);
      expect(find.byKey(const ValueKey('filter-form-file')), findsOneWidget);
      expect(find.byKey(const ValueKey('filter-form-epub')), findsNothing);
    });

    testWidgets('pressing a type keeps the works with it', (tester) async {
      final seen = <WorkFilters>[];
      await sheet(tester, seen: seen);
      await tester.tap(find.byKey(const ValueKey('filter-form-pdf')));
      await tester.pumpAndSettle();
      expect(seen.last.forms, {WorkForm.pdf});
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('filter-show')),
          matching: find.text('Show 1 work'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('the rating has Any, Book and Audio, and Any is the start', (
      tester,
    ) async {
      await sheet(tester);
      for (final s in RatingScope.values) {
        expect(
          find.byKey(ValueKey('filter-rating-scope-${s.name}')),
          findsOneWidget,
        );
      }
      final control = tester.widget<SegmentedButton<RatingScope>>(
        find.byKey(const ValueKey('filter-rating-scope')),
      );
      expect(control.selected, {RatingScope.any});
    });

    testWidgets('choosing Audio reads the audiobook\'s rating', (tester) async {
      final seen = <WorkFilters>[];
      await sheet(tester, seen: seen);
      await tester.tap(find.byKey(const ValueKey('filter-rating-scope-audio')));
      await tester.pumpAndSettle();
      expect(seen.last.ratingScope, RatingScope.audio);
      await tester.tap(find.byKey(const ValueKey('filter-rating-four')));
      await tester.pumpAndSettle();
      expect(seen.last.rating, WorkRatingFloor.four);
      expect(seen.last.ratingScope, RatingScope.audio);
      // only B has an audiobook rating of 4.0 or more
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('filter-show')),
          matching: find.text('Show 1 work'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('the chip says whose rating it is', (tester) async {
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: WorkFilterStrip(
              catalogue: false,
              filters: const WorkFilters(
                rating: WorkRatingFloor.four,
                ratingScope: RatingScope.audio,
              ),
              shown: 1,
              total: 3,
              onChanged: (_) {},
            ),
          ),
        ),
      );
      expect(find.text('Audio: 4.0 and up'), findsOneWidget);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: WorkFilterStrip(
              catalogue: false,
              filters: const WorkFilters(rating: WorkRatingFloor.four),
              shown: 1,
              total: 3,
              onChanged: (_) {},
            ),
          ),
        ),
      );
      expect(find.text('4.0 and up'), findsOneWidget);
    });
  });

  group('the work page', () {
    final stars = find.byKey(const ValueKey('rating-stars'));

    Future<void> tapAt(WidgetTester t, Finder f, double part) async {
      final r = t.getRect(f);
      await t.tapAt(Offset(r.left + r.width * part, r.center.dy));
      await t.pumpAndSettle();
    }

    testWidgets(
      'an inherited rating shows with its source until the reader rates',
      (tester) async {
        await WorkPageRig.open(
          tester,
          features: const ['ratings'],
          record: {
            'ratings': {
              'book': {
                'own': null,
                'inherited': {'value': 8, 'source': 'grimmory'},
              },
              'audio': {
                'own': null,
                'inherited': {'value': 6, 'source': 'audiobookshelf'},
              },
            },
            'formats': [
              {'format': 'EPUB'},
              {'format': 'AUDIOBOOK'},
            ],
          },
        );
        expect(
          find.text('From Grimmory, until you rate it: 4.0 of 5 stars'),
          findsOneWidget,
        );
        expect(
          find.text('From Audiobookshelf, until you rate it: 3.0 of 5 stars'),
          findsOneWidget,
        );
        expect(stars, findsNWidgets(2));
      },
    );

    testWidgets(
      'the audiobook row is there only for a work with an audiobook',
      (tester) async {
        await WorkPageRig.open(
          tester,
          features: const ['ratings'],
          record: {
            'ratings': {
              'book': {'own': 6, 'inherited': null},
              'audio': {'own': null, 'inherited': null},
            },
            'formats': [
              {'format': 'EPUB'},
            ],
          },
        );
        expect(stars, findsOneWidget);
      },
    );

    testWidgets(
      'rating the book sets it on the phone and sends it to the server',
      (tester) async {
        final rig = await WorkPageRig.open(
          tester,
          features: const ['ratings'],
          record: {
            'formats': [
              {'format': 'EPUB'},
            ],
          },
        );
        await tapAt(tester, stars.first, 0.9);
        expect((await rig.library.work(rig.workId))!.details.rating, 9);
        await tester.runAsync(() => Future<void>.delayed(Duration.zero));
        await tester.pumpAndSettle();
        expect(rig.server.ratingWrites, [
          {'id': WorkPageRig.serverId, 'book': 9},
        ]);
      },
    );

    testWidgets('rating the audiobook is its own rating, sent as audio', (
      tester,
    ) async {
      final rig = await WorkPageRig.open(
        tester,
        features: const ['ratings'],
        record: {
          'formats': [
            {'format': 'AUDIOBOOK'},
          ],
        },
      );
      await tapAt(tester, stars.last, 0.9);
      final d = (await rig.library.work(rig.workId))!.details;
      expect(d.audioRating, 9);
      expect(d.rating, 0, reason: 'the book\'s rating is not touched');
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pumpAndSettle();
      expect(rig.server.ratingWrites, [
        {'id': WorkPageRig.serverId, 'audio': 9},
      ]);
    });

    testWidgets('a server that has no ratings is not written to', (
      tester,
    ) async {
      final rig = await WorkPageRig.open(tester);
      await tapAt(tester, stars.first, 0.9);
      expect((await rig.library.work(rig.workId))!.details.rating, 9);
      expect(rig.server.ratingWrites, isEmpty);
      expect(
        rig.server.requests.where((r) => r.url.path.endsWith('/ratings')),
        isEmpty,
      );
    });

    testWidgets(
      'a refusal comes back in the server\'s words and the stars stay',
      (tester) async {
        final rig = await WorkPageRig.open(
          tester,
          features: const ['ratings'],
          record: {
            'formats': [
              {'format': 'EPUB'},
            ],
          },
        );
        rig.server.refuseRatings = 'Grimmory is not reachable from the server.';
        await tapAt(tester, stars.first, 0.9);
        await tester.runAsync(() => Future<void>.delayed(Duration.zero));
        await tester.pumpAndSettle();
        expect(
          find.text('Grimmory is not reachable from the server.'),
          findsOneWidget,
        );
        expect((await rig.library.work(rig.workId))!.details.rating, 9);
      },
    );
  });
}
