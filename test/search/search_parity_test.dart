// Knows: that the phone's search answers the queries the server's search is known to answer (internal/search in the
// server repo: word-by-word prefix AND, quoted phrases, facets, typo correction on a zero-hit query), over one
// fixture library kept in real SQLite. Each row is one query and what a reader would see; it fails when the phone
// stops finding that, or starts finding what the server would not.
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tippani/library/library_store.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/search/search_models.dart';
import 'package:tippani/search/search_service.dart';

class _Row {
  const _Row(
    this.name,
    this.words, {
    this.facets = const [],
    this.works = const [],
    this.quotes = const [],
    this.corrected = '',
  });

  final String name;
  final String words;
  final List<SearchFacet> facets;

  /// The titles found, in order.
  final List<String> works;

  /// The quotes found (their words), in any order.
  final List<String> quotes;

  /// The corrected words the page says it searched for, or '' when the words as typed were used.
  final String corrected;
}

const _walden1 = 'The mass of men lead lives of quiet desperation.';
const _walden2 = 'Simplify, simplify.';
const _rick = 'Here is looking at you, kid.';
const _hamlet = 'To be, or not to be, that is the question.';
const _dune = 'Fear is the mind-killer.';

final _table = <_Row>[
  const _Row(
    'every word is a prefix',
    'shaw red',
    works: ['The Shawshank Redemption'],
  ),
  const _Row(
    'the words may come in any order',
    'redemption shaw',
    works: ['The Shawshank Redemption'],
  ),
  const _Row(
    'a word that is in no work together with the other finds nothing',
    'shaw walden',
  ),
  const _Row(
    'the words of a quote, as prefixes',
    'qui desp',
    quotes: [_walden1],
  ),
  const _Row('every word must be in the same quote', 'quiet simplify'),
  const _Row(
    'a word of the work and a word of its quote',
    'walden simpl',
    quotes: [_walden2],
  ),
  const _Row(
    'a word inside a word still matches',
    'hank',
    works: ['The Shawshank Redemption'],
  ),
  const _Row(
    'a quoted run is one exact phrase',
    '"not to be"',
    quotes: [_hamlet],
  ),
  const _Row('a phrase is not its words in another order', '"be not to"'),
  const _Row(
    'the same words, unquoted, in any order',
    'be not to',
    quotes: [_hamlet],
  ),
  const _Row(
    'a phrase and a loose word together',
    '"to be" question',
    quotes: [_hamlet],
  ),
  const _Row(
    'an unclosed quote is read as plain words',
    '"kid looking',
    quotes: [_rick],
  ),
  const _Row(
    'a misspelt title word is corrected',
    'shawshnk',
    works: ['The Shawshank Redemption'],
    corrected: 'shawshank',
  ),
  const _Row(
    'a misspelt long word is corrected (two edits)',
    'dispossesed',
    works: ['The Dispossessed'],
    corrected: 'dispossessed',
  ),
  const _Row(
    'a misspelt word of a quote is corrected',
    'desparation',
    quotes: [_walden1],
    corrected: 'desperation',
  ),
  const _Row(
    'only the wrong word is corrected',
    'quiet desperaton',
    quotes: [_walden1],
    corrected: 'quiet desperation',
  ),
  const _Row('a word that is too far from any word is left alone', 'zzzzzz'),
  const _Row('a word under three letters is never corrected', 'wx'),
  const _Row(
    'an author facet',
    '',
    facets: [SearchFacet('author', 'Frank Herbert')],
    works: ['Arrakis', 'Dune', 'Dune Messiah'],
    quotes: [_dune],
  ),
  const _Row(
    'a genre facet',
    '',
    facets: [SearchFacet('genre', 'Science fiction')],
    works: ['Arrakis', 'Dune', 'Dune Messiah', 'The Dispossessed'],
    quotes: [_dune],
  ),
  const _Row(
    'a series facet',
    '',
    facets: [SearchFacet('series', 'Hainish Cycle')],
    works: ['The Dispossessed'],
  ),
  const _Row(
    'a series facet with words',
    'messiah',
    facets: [SearchFacet('series', 'Dune Chronicles')],
    works: ['Dune Messiah'],
  ),
  const _Row(
    'words and a genre facet that exclude each other',
    'walden',
    facets: [SearchFacet('genre', 'Science fiction')],
  ),
  const _Row(
    'a tag facet keeps the tagged quotes',
    'desperation',
    facets: [SearchFacet('tag', 'life')],
    quotes: [_walden1],
  ),
  const _Row(
    'a tag facet drops the untagged ones',
    'simplify',
    facets: [SearchFacet('tag', 'life')],
  ),
  const _Row(
    'a genre named in the words',
    'drama',
    works: ['The Shawshank Redemption'],
  ),
  const _Row(
    'a series named in the words',
    'hainish',
    works: ['The Dispossessed'],
  ),
  const _Row(
    'an actor and a character named in the words',
    'robbins dufresne',
    works: ['The Shawshank Redemption'],
  ),
  const _Row('a publisher named in the words', 'ticknor', works: ['Walden']),
  const _Row(
    'a work found by the title that is best first',
    'dune',
    works: ['Dune', 'Dune Messiah', 'Arrakis'],
    quotes: [_dune],
  ),
];

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  late SqliteLibraryStore store;
  late LocalSearch search;

  setUp(() async {
    var tick = 0;
    store = await SqliteLibraryStore.open(
      inMemoryDatabasePath,
      clock: () => DateTime.utc(2026, 11, 6, 8, 0, tick++),
      singleInstance: false,
    );
    search = LocalSearch(store);

    Future<Work> work(
      String title,
      String creator, {
      WorkKind kind = WorkKind.book,
      WorkDetails? details,
    }) async {
      final w = await store.addWork(
        WorkDraft(title: title, creator: creator, kind: kind),
      );
      if (details != null) await store.setWorkDetails(w.id, details);
      return w;
    }

    final shawshank = await work(
      'The Shawshank Redemption',
      'Frank Darabont',
      kind: WorkKind.film,
      details: const WorkDetails(
        genres: ['Drama'],
        cast: [CastMember(character: 'Andy Dufresne', actor: 'Tim Robbins')],
      ),
    );
    final walden = await work(
      'Walden',
      'Henry David Thoreau',
      details: const WorkDetails(publisher: 'Ticknor and Fields'),
    );
    final casablanca = await work(
      'Casablanca',
      'Michael Curtiz',
      kind: WorkKind.film,
    );
    const dune = WorkDetails(
      genres: ['Science fiction'],
      series: 'Dune Chronicles',
    );
    final duneBook = await work('Dune', 'Frank Herbert', details: dune);
    await work('Dune Messiah', 'Frank Herbert', details: dune);
    await work(
      'The Dispossessed',
      'Ursula Le Guin',
      details: const WorkDetails(
        genres: ['Science fiction'],
        series: 'Hainish Cycle',
      ),
    );
    // found by "dune" only through its series, so it comes after the two with Dune in the title
    await work(
      'Arrakis',
      'Frank Herbert',
      details: const WorkDetails(
        genres: ['Science fiction'],
        series: 'Dune Chronicles',
      ),
    );
    await store.addQuote(
      QuoteDraft(text: _walden1, workId: walden.id, tags: const ['life']),
    );
    await store.addQuote(QuoteDraft(text: _walden2, workId: walden.id));
    await store.addQuote(
      QuoteDraft(text: _rick, workId: casablanca.id, speaker: 'Rick'),
    );
    await store.addQuote(const QuoteDraft(text: _hamlet, speaker: 'Hamlet'));
    await store.addQuote(QuoteDraft(text: _dune, workId: duneBook.id));
    expect(shawshank.id, isPositive);
  });

  tearDown(() => store.close());

  for (final row in _table) {
    test(row.name, () async {
      final r = await search.search(row.words, facets: row.facets);
      expect(r.works.map((w) => w.title).toList(), row.works);
      expect(
        [...r.quotes, ...r.notes].map((q) => q.text).toList()..sort(),
        [...row.quotes]..sort(),
      );
      expect(r.corrected, row.corrected);
    });
  }

  test('the Library box and the search page agree on the words', () async {
    for (final words in ['shaw red', 'redemption shaw', 'shaw walden']) {
      final box = (await store.works(query: words)).map((w) => w.title);
      final page = (await search.search(words)).works.map((w) => w.title);
      // the page may add a corrected pass; these three need none
      expect(page.toList(), box.toList(), reason: words);
    }
    final box = await store.quotes(query: 'qui desp');
    final page = await search.search('qui desp');
    expect(page.quotes.map((q) => q.text), box.map((q) => q.text));
  });

  group('ranking', () {
    test('a whole word, then the start of a word, then the inside', () async {
      for (final t in ['Forest', 'Restoration', 'The Rest']) {
        await store.addWork(WorkDraft(title: t));
      }
      final r = await search.search('rest');
      expect(r.works.map((w) => w.title), [
        'The Rest',
        'Restoration',
        'Forest',
      ]);
    });

    test('equal matches keep the title order', () async {
      for (final t in ['Beta Moon', 'Alpha Moon']) {
        await store.addWork(WorkDraft(title: t));
      }
      final r = await search.search('moon');
      expect(r.works.map((w) => w.title), ['Alpha Moon', 'Beta Moon']);
    });

    test(
      'a quote whose words match comes before one matched by its work',
      () async {
        await store.addQuote(const QuoteDraft(text: 'A pearl of wisdom'));
        final w = await store.addWork(const WorkDraft(title: 'Pearl Harbor'));
        // newer than the first, so the store lists it first
        await store.addQuote(
          QuoteDraft(text: 'Nothing about it here', workId: w.id),
        );
        final r = await search.search('pearl');
        expect(r.quotes.map((q) => q.text), [
          'A pearl of wisdom',
          'Nothing about it here',
        ]);
      },
    );
  });
}
