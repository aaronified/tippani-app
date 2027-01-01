// What becomes of each thing a standalone quote holds when the reader moves it onto a work with no server (ADR-0165):
// the same cases as the server's own tests of `POST /quotes/{id}/attach` (Tippani ADR-0996), in the same words, so
// the two mappings cannot drift apart unseen. Driven through the app's own action over the real SQLite store, and
// checked by reading the quote back.
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tippani/library/kind_fields.dart';
import 'package:tippani/library/library_store.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/sync/quote_attach.dart';

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  late SqliteLibraryStore lib;
  late QuoteAttach attach;

  setUp(() async {
    lib = await SqliteLibraryStore.open(
      inMemoryDatabasePath,
      singleInstance: false,
    );
    attach = QuoteAttach(lib);
  });
  tearDown(() => lib.close());

  Future<Quote> moved(QuoteDraft loose, Work work) async {
    final q = await lib.addQuote(loose);
    expect(await attach.attach(q, work), isA<Attached>());
    return (await lib.quote(q.id))!;
  }

  Future<Work> book(
    String title,
    String author, {
    List<CastMember>? cast,
  }) async {
    final w = await lib.addWork(WorkDraft(title: title, creator: author));
    if (cast != null) await lib.setWorkDetails(w.id, WorkDetails(cast: cast));
    return (await lib.work(w.id))!;
  }

  Future<Work> screen(
    String title,
    WorkKind kind, {
    String director = '',
    List<CastMember> cast = const [],
  }) async {
    final w = await lib.addWork(
      WorkDraft(title: title, kind: kind, creator: director),
    );
    await lib.setWorkDetails(w.id, WorkDetails(cast: cast));
    return (await lib.work(w.id))!;
  }

  test('a quote moves with everything: what fits where it goes, the rest into the note in its order', () async {
    final haunted = await book('The Demon-Haunted World', 'Carl Sagan');
    final q = await moved(
      QuoteDraft(
        text: 'Science is more than a body of knowledge.',
        translation: 'A translation',
        language: 'English',
        note: 'Read this aloud.',
        speaker: 'Carl Sagan',
        chapter: 'Preface',
        location: 'Ithaca',
        color: 'blue',
        favorite: true,
        notedAt: DateTime.utc(1996, 3, 4, 10),
        source: 'ocr',
        tags: const ['science', 'doubt'],
        kindFields: const KindFields(
          kind: 'essay',
          locator: 'p. 26',
          occasionDate: '1995-03',
          occasionCirca: true,
          recipient: 'Ann',
          region: 'New York',
          workTitle: 'the demon-haunted world',
          sourceAuthor: 'Carl Sagan',
        ),
      ),
      haunted,
    );
    expect(q.workId, haunted.id);
    expect(q.text, 'Science is more than a body of knowledge.');
    expect(q.translation, 'A translation');
    expect(q.language, 'English');
    expect(q.color, 'blue');
    expect(q.favorite, isTrue);
    expect(q.notedAt.toUtc(), DateTime.utc(1996, 3, 4, 10));
    expect(q.source, 'ocr');
    expect(q.tags, ['doubt', 'science']);
    expect(q.location, 'p. 26');
    // the author speaks for the book, and the typed title and author only repeat the work's
    expect(q.speaker, '');
    expect(q.chapter, '');
    expect(
      q.note,
      'Read this aloud. Preface c. 1995-03 Ithaca Ann New York essay',
    );
    expect(q.kindFields.isEmpty, isTrue);
    expect(await lib.quotes(standalone: true), isEmpty);
  });

  test('a book keeps a speaker it names as a character, and notes a stranger and a typed title', () async {
    final emma = await book(
      'Emma',
      'Jane Austen',
      cast: const [CastMember(character: 'Mr Knightley')],
    );
    final known = await moved(
      const QuoteDraft(text: 'Badly done, Emma!', speaker: 'mr knightley'),
      emma,
    );
    expect(known.speaker, 'Mr Knightley');
    expect(known.note, '');

    final stranger = await moved(
      const QuoteDraft(
        text: 'A truth universally acknowledged.',
        speaker: 'A reviewer',
        kindFields: KindFields(workTitle: 'Persuasion', sourceAuthor: 'R. W.'),
      ),
      emma,
    );
    expect(stranger.speaker, '');
    expect(stranger.note, 'A reviewer Persuasion R. W.');
  });

  group(
    'a film takes a speaker from its cast, and a time as its timestamp',
    () {
      late Work sholay;
      setUp(() async {
        sholay = await screen(
          'Sholay',
          WorkKind.film,
          cast: const [
            CastMember(character: 'Gabbar', actor: 'Amjad Khan'),
            CastMember(character: 'Veeru', actor: 'Dharmendra'),
            CastMember(character: 'Jai', actor: 'Amitabh Bachchan'),
            CastMember(character: 'Narrator', actor: 'Amitabh Bachchan'),
          ],
        );
      });

      test('a character, and a time', () async {
        final q = await moved(
          const QuoteDraft(
            text: 'Kitne aadmi the?',
            speaker: 'Gabbar',
            kindFields: KindFields(locator: '1:02:33'),
          ),
          sholay,
        );
        expect(q.speaker, 'Gabbar');
        expect(q.location, '1:02:33');
        expect(q.note, '');
      });

      test(
        'a performer who plays one part, and a place that is no time',
        () async {
          final q = await moved(
            const QuoteDraft(
              text: 'Basanti, in kutton ke saamne mat nachna.',
              speaker: 'Dharmendra',
              kindFields: KindFields(locator: 'the water tank'),
            ),
            sholay,
          );
          expect(q.speaker, 'Veeru');
          expect(q.location, '');
          expect(q.note, 'the water tank');
        },
      );

      test('a performer who plays two parts, and a pair the cast does not hold, stay in the note', () async {
        // the server keeps such a performer as the line's actor, a field the phone does not have
        final two = await moved(
          const QuoteDraft(text: 'Ye dosti.', speaker: 'Amitabh Bachchan'),
          sholay,
        );
        expect(two.speaker, '');
        expect(two.note, 'Amitabh Bachchan');

        final pair = await moved(
          const QuoteDraft(text: 'Arre o Sambha.', speaker: 'Gabbar & Sambha'),
          sholay,
        );
        expect(pair.speaker, '');
        expect(pair.note, 'Gabbar & Sambha');
      });
    },
  );

  test(
    'a game has no timestamp, and a date before the common era is written so',
    () async {
      final portal = await screen('Portal', WorkKind.game, director: 'Valve');
      final q = await moved(
        const QuoteDraft(
          text: 'The cake is a lie.',
          kindFields: KindFields(
            locator: '12:00',
            occasionDate: '-0399',
            occasionCirca: true,
            workTitle: 'Portal',
            sourceAuthor: 'Valve',
          ),
        ),
        portal,
      );
      expect(q.location, '');
      expect(q.note, '12:00 c. 399 BCE');
    },
  );

  test('the board the reader filed it on is kept in the note; the kind "other" is not', () async {
    final emma = await book('Emma', 'Jane Austen');
    final toasts = await lib.addBoard('Toasts');
    final q = await moved(
      QuoteDraft(
        text: 'To absent friends.',
        note: 'at dinner',
        boardId: toasts.id,
        kindFields: const KindFields(kind: 'other'),
      ),
      emma,
    );
    expect(q.note, 'at dinner Toasts');
    expect(q.boardId, isNull);
  });

  test('with nothing to add, the note is left exactly as it was', () async {
    final emma = await book('Emma', 'Jane Austen');
    final q = await moved(
      const QuoteDraft(text: 'Perfect happiness.', note: 'mine,  spaced'),
      emma,
    );
    expect(q.note, 'mine,  spaced');
  });

  test(
    'a work that already holds the same words changes nothing and is named',
    () async {
      final emma = await book('Emma', 'Jane Austen');
      await lib.addQuote(
        QuoteDraft(text: 'Badly done, Emma!', workId: emma.id),
      );
      final loose = await lib.addQuote(
        const QuoteDraft(text: 'badly   done, emma!', note: 'mine'),
      );

      final said = await attach.attach(loose, emma);

      expect(
        said,
        isA<AlreadyOnWork>().having((a) => a.work.title, 'work', 'Emma'),
      );
      final still = (await lib.quote(loose.id))!;
      expect(still.workId, isNull);
      expect(still.note, 'mine');
      expect(await lib.quotes(workId: emma.id), hasLength(1));
      expect(await lib.pendingDeletions(), isEmpty);
    },
  );
}
