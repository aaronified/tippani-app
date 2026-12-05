import '../library/library_store.dart';
import '../library/models.dart';
import '../library/quote_chips.dart' show ChipKind, QuoteChip, creditNames;
import '../library/search_match.dart' show quoteScore, workScore;
import 'search_models.dart';
import 'search_terms.dart';
import 'typo_correct.dart';

/// The search page's search, on the phone's own library. It reads what the server's search reads: every typed word
/// must match (the start of a word, or inside one) in some field of the same work or quote, a quoted run is one
/// exact phrase, facets narrow to one field, results come best match first, and when nothing is found the words
/// are corrected against the library's own words and tried once more (see typo_correct.dart).
class LocalSearch {
  LocalSearch(this.store);
  final LibraryStore store;

  bool _hasFacet(List<SearchFacet> fs, String f) => fs.any((x) => x.field == f);

  bool _same(String a, String b) => a.toLowerCase() == b.toLowerCase();

  bool _credited(String credit, String name) =>
      creditNames(credit).any((n) => _same(n, name)) || _same(credit, name);

  static bool _screen(Work w) =>
      w.kind == WorkKind.film ||
      w.kind == WorkKind.show ||
      w.kind == WorkKind.game;

  Future<SearchResults> search(
    String words, {
    SearchScope scope = SearchScope.all,
    List<SearchFacet> facets = const [],
    bool correct = true,
  }) async {
    final first = await _find(words, scope, facets);
    if (!first.isEmpty || !correct) return first;
    final fixed = await correctedWords(words);
    if (fixed == null) return first;
    final second = await _find(fixed, scope, facets);
    return second.isEmpty ? first : second.withCorrected(fixed);
  }

  /// [words] with the typos in them corrected against the words of the library (the server's rules: a word of 3 to
  /// 5 letters may be 1 edit off, a longer one 2; a word that is, starts or sits inside a library word is left
  /// alone). Null when there is nothing to correct.
  ///
  /// [includeQuotes] false reads only the works' words, for a screen that is searching works: a word found only in a
  /// quote would win the correction and then find no work.
  Future<String?> correctedWords(
    String words, {
    bool includeQuotes = true,
  }) async {
    final terms = searchTerms(words);
    if (terms.isEmpty) return null;
    final index = SearchVocabularyIndex.fromLibrary(
      await store.works(),
      includeQuotes ? await store.quotes(limit: 1 << 30) : const <Quote>[],
    );
    final fixed = index.correct(terms);
    return fixed == null ? null : termsText(fixed);
  }

  Future<SearchResults> _find(
    String words,
    SearchScope scope,
    List<SearchFacet> facets,
  ) async {
    final all = await store.works();
    final byId = {for (final w in all) w.id: w};
    final q = words.trim();
    final terms = searchTerms(q);

    bool workOk(Work w) {
      for (final f in facets) {
        switch (f.field) {
          case 'author' || 'director':
            if (!_credited(w.creator, f.value)) return false;
          case 'language':
            if (!_same(w.language, f.value)) return false;
          case 'genre':
            if (!w.details.genres.any((g) => _same(g, f.value))) return false;
          case 'series':
            if (!_same(w.details.series, f.value)) return false;
        }
      }
      return true;
    }

    bool quoteOk(Quote qu) {
      final w = byId[qu.workId];
      for (final f in facets) {
        switch (f.field) {
          case 'author' || 'director':
            if (w == null || !_credited(w.creator, f.value)) return false;
          case 'tag':
            if (!qu.tags.any((t) => _same(t, f.value))) return false;
          case 'colour':
            if (!_same(qu.color, f.value)) return false;
          case 'speaker' || 'character' || 'actor':
            if (!creditNames(qu.speaker).any((n) => _same(n, f.value))) {
              return false;
            }
          case 'language':
            if (!_same(qu.language, f.value)) return false;
          case 'genre':
            if (w == null || !w.details.genres.any((g) => _same(g, f.value))) {
              return false;
            }
          case 'series':
            if (w == null || !_same(w.details.series, f.value)) return false;
        }
      }
      return true;
    }

    final worksOut = <WorkHit>[];
    if ((scope.inBooks || scope.inMovies) && !_hasFacet(facets, 'tag')) {
      final found = <(int, Work)>[];
      for (final w in await store.works(query: q)) {
        if (_screen(w) ? !scope.inMovies : !scope.inBooks) continue;
        if (!workOk(w)) continue;
        found.add((workScore(w, terms) ?? 0, w));
      }
      // best match first; the title order the store gave is kept between equals
      final order = [for (var i = 0; i < found.length; i++) i]
        ..sort((a, b) {
          final c = found[a].$1.compareTo(found[b].$1);
          return c != 0 ? c : a.compareTo(b);
        });
      for (final i in order) {
        final w = found[i].$2;
        worksOut.add(
          WorkHit(
            localId: w.id,
            title: w.title,
            creator: w.creator,
            year: w.year,
            cover: w.cover,
            screen: _screen(w),
            mediaType: w.kind.name,
            genres: w.details.genres,
          ),
        );
      }
    }

    final quotesOut = <(int, QuoteHit)>[];
    final notesOut = <(int, QuoteHit)>[];
    if (scope.inHighlights || scope.inLines || scope.inStandalone) {
      for (final qu in await store.quotes(query: q, limit: 1 << 30)) {
        final w = byId[qu.workId];
        final screen = w != null && _screen(w);
        final kind = w == null
            ? QuoteHitKind.standalone
            : screen
            ? QuoteHitKind.line
            : QuoteHitKind.highlight;
        final inScope = switch (kind) {
          QuoteHitKind.highlight => scope.inHighlights,
          QuoteHitKind.line => scope.inLines,
          QuoteHitKind.standalone => scope.inStandalone,
        };
        if (!inScope || !quoteOk(qu)) continue;
        final hit = QuoteHit(
          localId: qu.id,
          text: qu.text,
          translation: qu.translation,
          note: qu.note,
          color: qu.color,
          speaker: qu.speaker,
          workTitle: w?.title ?? '',
          credit: w?.creator ?? '',
          place: qu.chapter.isNotEmpty ? qu.chapter : qu.location,
          kind: kind,
        );
        final score = quoteScore(qu, w, terms) ?? 0;
        // a note match is shown under Notes when that is all that matched
        final inWords = allTermsIn([qu.text, qu.translation], terms);
        if (!inWords && terms.any((t) => termIn(qu.note, t))) {
          notesOut.add((score, hit));
        } else {
          quotesOut.add((score, hit));
        }
      }
    }

    final people = <PersonGroup>[];
    final tags = <TagGroup>[];
    final genres = <GenreGroup>[];
    if (q.length >= 2 && terms.isNotEmpty && facets.isEmpty) {
      // authors and directors whose name matches
      final seen = <String>{};
      for (final w in all) {
        for (final n in creditNames(w.creator)) {
          if (!allTermsIn([n], terms) || !seen.add(n.toLowerCase())) continue;
          people.add(
            PersonGroup(
              name: n,
              role: _screen(w) ? 'director' : 'author',
              works: [
                for (final x in all)
                  if (creditNames(x.creator).any((c) => _same(c, n)))
                    WorkHit(
                      localId: x.id,
                      title: x.title,
                      creator: x.creator,
                      year: x.year,
                      cover: x.cover,
                      screen: _screen(x),
                    ),
              ],
            ),
          );
        }
      }
      for (final t in await store.tags()) {
        if (!allTermsIn([t], terms)) continue;
        final withTag = await store.quotes(tag: t, limit: 1 << 30);
        tags.add(
          TagGroup(
            name: t,
            count: withTag.length,
            quotes: [
              for (final qu in withTag.take(5))
                QuoteHit(
                  localId: qu.id,
                  text: qu.text,
                  color: qu.color,
                  speaker: qu.speaker,
                  workTitle: byId[qu.workId]?.title ?? '',
                  kind: qu.workId == null
                      ? QuoteHitKind.standalone
                      : QuoteHitKind.highlight,
                ),
            ],
          ),
        );
      }
      final genreNames = <String, String>{};
      for (final w in all) {
        for (final g in w.details.genres) {
          if (allTermsIn([g], terms)) {
            genreNames.putIfAbsent(g.toLowerCase(), () => g);
          }
        }
      }
      for (final g in genreNames.values) {
        genres.add(
          GenreGroup(
            name: g,
            works: [
              for (final x in all)
                if (x.details.genres.any((y) => _same(y, g)))
                  WorkHit(
                    localId: x.id,
                    title: x.title,
                    creator: x.creator,
                    year: x.year,
                    cover: x.cover,
                    screen: _screen(x),
                  ),
            ],
          ),
        );
      }
    }
    List<QuoteHit> best(List<(int, QuoteHit)> v) {
      final order = [for (var i = 0; i < v.length; i++) i]
        ..sort((a, b) {
          final c = v[a].$1.compareTo(v[b].$1);
          return c != 0 ? c : a.compareTo(b);
        });
      return [for (final i in order) v[i].$2];
    }

    return SearchResults(
      works: worksOut,
      people: people,
      tags: tags,
      genres: genres,
      notes: best(notesOut),
      quotes: best(quotesOut),
    );
  }

  /// The people (by the credit on a work) and the tags whose names the words match, for the Library box to offer
  /// beside the works and quotes it lists: one box finds a person or a tag as well as a title or a line. Few of each,
  /// since they are a row of buttons and not a result list.
  Future<({List<QuoteChip> people, List<String> tags})> lookups(
    String words,
  ) async {
    final terms = searchTerms(words);
    if (words.trim().length < 2 || terms.isEmpty) {
      return (people: const <QuoteChip>[], tags: const <String>[]);
    }
    final seen = <String>{};
    final people = <QuoteChip>[];
    for (final w in await store.works()) {
      for (final n in creditNames(w.creator)) {
        if (allTermsIn([n], terms) && seen.add(n.toLowerCase())) {
          people.add(QuoteChip(ChipKind.author, n));
        }
      }
    }
    final tags = [
      for (final t in await store.tags())
        if (allTermsIn([t], terms)) t,
    ];
    return (people: people.take(8).toList(), tags: tags.take(8).toList());
  }

  /// What the facets can be, from what is on the phone.
  Future<SearchVocabulary> vocabulary() async {
    final works = await store.works();
    final quotes = await store.quotes(limit: 1 << 30);
    List<String> sorted(Iterable<String> v) {
      final seen = <String>{};
      final out = [
        for (final s in v)
          if (s.trim().isNotEmpty && seen.add(s.toLowerCase())) s.trim(),
      ]..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
      return out;
    }

    return SearchVocabulary({
      'tag': await store.tags(),
      'genre': sorted([for (final w in works) ...w.details.genres]),
      'series': sorted([for (final w in works) w.details.series]),
      'author': sorted([
        for (final w in works)
          if (!_screen(w)) ...creditNames(w.creator),
      ]),
      'director': sorted([
        for (final w in works)
          if (_screen(w)) ...creditNames(w.creator),
      ]),
      'speaker': sorted([for (final q in quotes) ...creditNames(q.speaker)]),
      'language': sorted([
        for (final q in quotes) q.language,
        for (final w in works) w.language,
      ]),
      'colour': const ['yellow', 'green', 'blue', 'pink', 'orange', 'purple'],
    });
  }
}
