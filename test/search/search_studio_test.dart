// A game's maker is a studio to the phone's search, not a director (issue #393).
import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/search/search_models.dart';
import 'package:tippani/search/search_service.dart';

import '../support/memory_library.dart';

void main() {
  late LocalSearch search;

  setUp(() async {
    final lib = MemoryLibrary();
    final game = await lib.addWork(
      const WorkDraft(
        kind: WorkKind.game,
        title: 'Disco Elysium',
        creator: 'Robert Kurvitz',
      ),
    );
    final film = await lib.addWork(
      const WorkDraft(
        kind: WorkKind.film,
        title: 'Casablanca',
        creator: 'Michael Curtiz',
      ),
    );
    // one name on a game and a film: a studio for the one, a director for the other
    await lib.addWork(
      const WorkDraft(
        kind: WorkKind.film,
        title: 'A short about Elsinore',
        creator: 'Robert Kurvitz',
      ),
    );
    await lib.addWork(
      const WorkDraft(
        kind: WorkKind.game,
        title: 'Braid',
        creator: 'Number None',
      ),
    );
    await lib.addQuote(QuoteDraft(text: 'Disco inferno.', workId: game.id));
    await lib.addQuote(QuoteDraft(text: 'Play it, Sam.', workId: film.id));
    search = LocalSearch(lib);
  });

  test('the offline filters offer a game\'s maker as a studio', () async {
    final v = await search.vocabulary();
    expect(v.of('studio'), ['Number None', 'Robert Kurvitz']);
    // a name is a director for its films only
    expect(v.of('director'), ['Michael Curtiz', 'Robert Kurvitz']);
  });

  test(
    'a name found is a studio on its games and a director on its films',
    () async {
      final found = await search.search('Kurvitz');
      expect(
        [
          for (final p in found.people)
            '${p.role}: ${p.works.map((w) => w.title).join(', ')}',
        ],
        ['director: A short about Elsinore', 'studio: Disco Elysium'],
      );
    },
  );

  test('studio: finds games only, and director: still finds them', () async {
    final asked = parseQuery('studio:"Robert Kurvitz"');
    expect(asked.facets, const [SearchFacet('studio', 'Robert Kurvitz')]);
    final found = await search.search('', facets: asked.facets);
    expect([for (final w in found.works) w.title], ['Disco Elysium']);
    expect([for (final q in found.quotes) q.text], ['Disco inferno.']);
    final old = await search.search(
      '',
      facets: const [SearchFacet('director', 'Robert Kurvitz')],
    );
    expect(old.works, hasLength(2));
  });
}
