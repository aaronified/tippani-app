/// The phone's own lookups: which suppliers are asked for each kind of work, with which keys, and what is said when
/// they cannot be (ADR-0156). It does what the server's lookup handlers do; the suppliers are in the files beside it.
library;

import 'dart:async';

import 'package:http/http.dart' as http;

import '../api/api_client.dart' show ApiFailure;
import '../api/server_call.dart';
import '../app_controller.dart';
import '../l10n/l10n.dart';
import '../l10n/server_words.dart';
import '../metadata/supplier_keys.dart';
import 'books.dart';
import 'casts.dart';
import 'films.dart';
import 'games.dart';
import 'isbn.dart';
import 'lookup_http.dart';

/// What the phone could not look up, in words for the reader.
class LookupProblem extends ServerException {
  const LookupProblem(super.message, {this.needsKey = false});

  /// A key typed on the keys screen would let the source answer.
  final bool needsKey;
}

/// Every source answered and none had anything: not a failure, so a screen says nothing new was found.
class NothingFound extends LookupProblem {
  const NothingFound(super.message);
}

/// A door to the sources that can answer from this phone, and says when it did.
abstract interface class PhoneLooks {
  /// Whether the last answer was looked up by this phone rather than the server.
  bool get foundByPhone;

  /// What to say over that answer when a source could not be asked; '' for nothing.
  String get warning;
}

/// Whether the phone should look for itself after the server threw [e]: it could not be reached, or it failed. A
/// refusal of the request itself (a 400, a 404, a credential it will not take) is the server's answer.
bool phoneShouldTry(ServerException e) => switch (e.failure) {
  ApiFailure.network ||
  ApiFailure.timeout ||
  ApiFailure.rateLimited ||
  ApiFailure.badResponse => true,
  ApiFailure.server => (e.status ?? 500) >= 500,
  _ => false,
};

/// [e] as the reader is told it: offline where no source was reached.
LookupProblem _problem(Iterable<LookupError?> errors, String otherwise) {
  final met = errors.nonNulls.toList();
  return LookupProblem(
    met.isNotEmpty && met.every((e) => e.unreached)
        ? tx('app.lookup.offline')
        : otherwise,
  );
}

LookupProblem _rejected(String source) => LookupProblem(
  tx('app.lookup.key_rejected', {'source': source}),
  needsKey: true,
);

/// Film and show hits, and a sentence to show over them when one supplier could not be asked.
typedef FilmSearch = ({List<FilmHit> hits, String warning});

class PhoneLookups {
  PhoneLookups(
    this.keys, {
    http.Client? client,
    this.controller,
    Duration? timeout,
  }) : web = LookupHttp(
         client ?? http.Client(),
         timeout: timeout ?? const Duration(seconds: 10),
       );

  /// The keys typed on this phone or kept for its admin, and the server's built-in ones (ADR-0155).
  final SupplierKeyValues keys;

  /// Waited for before a key is read: until the pairing is read, an admin's keys are not this phone's.
  final AppController? controller;

  final LookupHttp web;

  Future<void> ready() async {
    final c = controller;
    if (c != null && !c.loaded) {
      final done = Completer<void>();
      void look() {
        if (c.loaded && !done.isCompleted) done.complete();
      }

      c.addListener(look);
      await done.future.timeout(const Duration(seconds: 5), onTimeout: () {});
      c.removeListener(look);
    }
    await keys.ready;
  }

  String key(String field) => keys.value(field).trim();

  Tvdb? _tvdb;
  Igdb? _igdb;

  /// The clients for the keys in effect; null without one. TheTVDB's and IGDB's keep the token they signed in for.
  Tmdb? get tmdb => key(SupplierField.tmdbKey).isEmpty
      ? null
      : Tmdb(web, key(SupplierField.tmdbKey));

  Tvdb? get tvdb {
    final k = key(SupplierField.tvdbKey), pin = key(SupplierField.tvdbPin);
    if (k.isEmpty) return null;
    final have = _tvdb;
    return have != null && have.key == k && have.pin == pin
        ? have
        : _tvdb = Tvdb(web, k, pin: pin);
  }

  Igdb? get igdb {
    final id = key(SupplierField.igdbClientId),
        secret = key(SupplierField.igdbSecret);
    if (id.isEmpty || secret.isEmpty) return null;
    final have = _igdb;
    return have != null && have.clientId == id && have.secret == secret
        ? have
        : _igdb = Igdb(web, id, secret);
  }

  /// Google Books and Open Library, by ISBN or by title and author.
  Future<List<BookHit>> books({
    String title = '',
    String author = '',
    String isbn = '',
  }) async {
    await ready();
    final problem = isbnProblem(isbn);
    if (problem.isNotEmpty) throw LookupProblem(serverWords(problem));
    final googleKey = key(SupplierField.googleBooksKey);
    final found = await searchBooks(
      web,
      isbn: normalizeIsbn(isbn),
      title: title.trim(),
      author: author.trim(),
      googleKey: googleKey,
    );
    if (found.failed) {
      if (found.google?.failure == LookupFailure.quota) {
        throw LookupProblem(
          tx(
            googleKey.isEmpty
                ? 'app.lookup.books_quota'
                : 'app.lookup.books_key',
          ),
          needsKey: true,
        );
      }
      throw _problem([
        found.google,
        found.openLibrary,
      ], tx('error.lookup.book'));
    }
    return found.hits;
  }

  /// TheTVDB, then TMDB.
  Future<FilmSearch> films(
    String title, {
    int year = 0,
    bool show = false,
  }) async {
    await ready();
    final a = tvdb, b = tmdb;
    if (a == null && b == null) {
      throw LookupProblem(tx('app.lookup.no_movie_key'), needsKey: true);
    }
    final hits = <FilmHit>[];
    final seen = <String>{};
    LookupError? fromTvdb, fromTmdb;
    Future<LookupError?> ask(Future<List<FilmHit>> Function() search) async {
      try {
        for (final c in await search()) {
          if (seen.add('${c.source}#${c.sourceId}')) hits.add(c);
        }
        return null;
      } on LookupError catch (e) {
        return e;
      }
    }

    if (a != null) {
      fromTvdb = await ask(() => a.search(title, year, show: show));
    }
    if (b != null) {
      fromTmdb = await ask(() => b.search(title, year, show: show));
    }
    final first = fromTvdb ?? fromTmdb;
    if (hits.isEmpty && first != null) {
      if (first.failure == LookupFailure.auth) {
        throw _rejected(first == fromTvdb ? 'TheTVDB' : 'TMDB');
      }
      throw _problem([
        fromTvdb,
        fromTmdb,
      ], tx(show ? 'error.lookup.show' : 'error.lookup.movie'));
    }
    return (
      hits: hits,
      warning: fromTvdb?.failure == LookupFailure.auth
          ? tx('app.lookup.tvdb_rejected_warning')
          : '',
    );
  }

  /// IGDB, and Wikidata when IGDB has nothing (or has no key).
  Future<List<FilmHit>> games(String title, {int year = 0}) async {
    await ready();
    final a = igdb;
    var hits = <FilmHit>[];
    LookupError? fromIgdb, fromWikidata;
    if (a != null) {
      try {
        hits = await a.search(title, year);
      } on LookupError catch (e) {
        fromIgdb = e;
      }
    }
    if (hits.isEmpty) {
      try {
        hits = await WikidataGames(web).search(title, year);
      } on LookupError catch (e) {
        fromWikidata = e;
      }
    }
    if (hits.isNotEmpty) return hits;
    if (fromIgdb?.failure == LookupFailure.auth) throw _rejected('IGDB');
    if (fromIgdb != null) {
      throw _problem([fromIgdb, fromWikidata], tx('error.lookup.game'));
    }
    if (a == null) {
      if (fromWikidata?.unreached ?? false) {
        throw LookupProblem(tx('app.lookup.offline'));
      }
      throw LookupProblem(tx('app.lookup.no_game_key'), needsKey: true);
    }
    return const [];
  }

  /// A game's cast is Wikidata's: a second ask, which may fail without failing the record.
  Future<void> _voices(FilmRecord r) async {
    try {
      r.cast = await gameVoiceCast(web, r.slug);
    } on LookupError {
      // no cast is an ordinary answer for a game
    }
  }

  /// One supplier's full record of [sourceId], as linking a work pulls it.
  Future<FilmRecord> record(
    String source,
    String sourceId, {
    bool show = false,
  }) async {
    await ready();
    LookupProblem noKey(String name) => LookupProblem(
      tx('app.lookup.needs_key', {'source': name}),
      needsKey: true,
    );
    final name = switch (source) {
      'igdb' => 'IGDB',
      'tvdb' => 'TheTVDB',
      'wikidata' => tx('vocab.source.wikidata.label'),
      _ => 'TMDB',
    };
    try {
      switch (source) {
        case 'igdb':
          final c = igdb ?? (throw noKey(name));
          final r = await c.details(sourceId);
          await _voices(r);
          return r;
        case 'wikidata':
          final r =
              await WikidataGames(web).details(sourceId) ??
              (throw LookupProblem(tx('error.lookup.wikidata-record')));
          await _voices(r);
          return r;
        case 'tvdb':
          final c = tvdb ?? (throw noKey(name));
          return await c.details(sourceId, show: show);
        default:
          final c = tmdb ?? (throw noKey(name));
          return await c.details(int.tryParse(sourceId) ?? 0, show: show);
      }
    } on LookupError catch (e) {
      if (e.failure == LookupFailure.auth) throw _rejected(name);
      throw _problem([e], tx('app.lookup.source_failed', {'source': name}));
    }
  }
}
