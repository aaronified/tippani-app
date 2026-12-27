import 'package:flutter/widgets.dart';

import '../text/human_date.dart';
import '../api/offline_writes.dart';
import '../api/server_call.dart';
import '../api/api_client.dart' show ApiException;
import '../app_controller.dart';
import '../l10n/l10n.dart';
import '../library/models.dart';
import '../sync/fingerprint.dart';

/// What a reader changes about a work on the server from the phone: its cast rows now, and (as the work page
/// gains them) its details and its cover. Every write goes THROUGH to the server, which owns these, so the web and
/// the phone agree; a refusal throws a [ServerException] carrying the server's own words. An interface so a test
/// can stand in for the server.
/// The server cannot pull a cast from TheTVDB because the title has no TheTVDB id: a retry with one can.
class NeedsTvdbId extends ServerException {
  const NeedsTvdbId(super.message);
}

abstract class WorkEditService {
  /// Whether the server can be asked right now (the phone is paired).
  bool get available;

  /// Pulls the cast from TheTVDB for a film or show. [tvdbId] names the record when the work has none yet.
  Future<void> fetchCastFromTvdb(Work work, {int? tvdbId});

  /// Pulls the cast from IMDb; [imdb] is a title link or a `tt…` id.
  Future<void> fetchCastFromImdb(Work work, String imdb);

  /// Adds one row to the work's cast. A book has characters and no [actor].
  Future<void> addCast(
    Work work, {
    required String character,
    String actor = '',
  });

  /// Corrects one row: both names are sent, as the server reads an edit without them as no edit.
  Future<void> editCast(int castId, {required String character, String actor});

  /// Takes the row off the list.
  Future<void> removeCast(int castId);

  /// The server's whole record for [work], as the edit form shows it (including what the page does not: its
  /// links and series number).
  Future<Map<String, Object?>> record(Work work);

  /// Has the server fetch [url] as the work's cover (its poster, for a film) and returns the name of the file it
  /// now holds. A link that is not a picture is refused in the server's words.
  Future<String> setCoverFromLink(Work work, String url);

  /// Takes the work's cover off on the server.
  Future<void> clearCover(Work work);

  /// Marks the work a favourite, or not, on the server, which owns the heart.
  Future<void> setFavorite(Work work, bool on);

  /// Sends the reader's rating of the book and/or the audiobook (half stars, 0 clears; null leaves it) to a server that
  /// has the `ratings` feature, which keeps them and passes each to its own source (Grimmory, Audiobookshelf). Waits
  /// for the server when there is none, never blocking the screen (ADR-0022). Returns false when the server does not
  /// hold ratings (nothing is sent; the phone's own copy is all there is). A refusal throws a [ServerException].
  Future<bool> setRatings(Work work, {int? book, int? audio});

  /// Records a read that already happened ([outcome] is 'finished' or 'abandoned'; the dates may be a year, a
  /// month or a day). The reads of the work in progress are the shelf status's, not these.
  Future<void> addRead(
    Work work, {
    required String startedAt,
    required String finishedAt,
    required String outcome,
    String format = 'text',
  });

  /// Changes one past read, by the id the server gave it.
  Future<void> updateRead(
    int readId, {
    required String startedAt,
    required String finishedAt,
    required String outcome,
  });

  /// Takes one past read out of the log.
  Future<void> deleteRead(int readId);

  /// What the server's catalogues (Google Books and Open Library, or TMDB, TheTVDB and IGDB) say [work] might be,
  /// found by its title, creator, year and ISBN.
  Future<List<SourceCandidate>> findSources(Work work);

  /// Links [work] to the catalogue entry [c] on the server, so its metadata can be fetched from there. A book only
  /// has its source ids pinned (its own fields stay as they are); a film or show is re-pulled from the source, as
  /// the web does.
  Future<void> linkSource(Work work, SourceCandidate c);

  /// Saves the details the form edits. The server REPLACES the whole record on a save, so this reads it fresh,
  /// puts the edited fields over it and sends it all back: nothing the phone does not show is lost.
  Future<void> saveDetails(Work work, WorkDetailsEdit edit);

  /// Puts the work in the series [name] at [index] on the server and leaves everything else it holds as it is (ADR-0091).
  Future<void> setSeries(Work work, String name, double index);

  /// Keeps the character and takes the performer off it.
  Future<void> removeCastActor(int castId);
}

/// One catalogue entry a work might be, as the server's lookup offers it.
class SourceCandidate {
  const SourceCandidate({
    required this.source,
    required this.sourceId,
    required this.title,
    this.creator = '',
    this.year,
    this.cover = '',
    this.mediaType = '',
    this.tmdbId = 0,
    this.googleId = '',
    this.openLibraryId = '',
  });

  /// The catalogue ('google', 'openlibrary', 'tmdb', 'tvdb', 'igdb') and the work's id within it.
  final String source, sourceId;
  final String title;

  /// The author (books) where the catalogue gives one.
  final String creator;
  final int? year;

  /// A picture to show beside it, as an address ('' for none).
  final String cover;
  final String mediaType;
  final int tmdbId;
  final String googleId, openLibraryId;

  String get summary => [
    if (creator.isNotEmpty) creator,
    if (year != null) yearText(year!),
  ].join(' · ');

  static SourceCandidate? fromJson(Object? j, {required bool book}) {
    if (j is! Map) return null;
    String s(String k) => j[k] is String ? (j[k] as String).trim() : '';
    final title = s('title');
    final source = s('source');
    final id = j['source_id'];
    final sourceId = id is String
        ? id.trim()
        : (id is num ? '${id.toInt()}' : '');
    if (title.isEmpty || source.isEmpty || sourceId.isEmpty) return null;
    final y = j[book ? 'published_year' : 'release_year'];
    final t = j['tmdb_id'];
    return SourceCandidate(
      source: source,
      sourceId: sourceId,
      title: title,
      creator: s('author'),
      year: y is int && y > 0 ? y : null,
      cover: s(book ? 'cover_url' : 'poster_url'),
      mediaType: s('media_type'),
      tmdbId: t is int ? t : 0,
      googleId: s('google_id'),
      openLibraryId: s('openlibrary_id'),
    );
  }
}

/// The details of a work a reader edits from the phone. A null field is one this kind of work does not have
/// (pages and ISBN on a film), and is left out of what is sent.
class WorkDetailsEdit {
  const WorkDetailsEdit({
    required this.description,
    required this.genres,
    required this.series,
    required this.seriesIndex,
    required this.links,
    this.publisher,
    this.subtitle,
    this.pages,
    this.isbn,
  });

  final String description;
  final List<String> genres;
  final String series;
  final double seriesIndex;
  final String links;
  final String? publisher, subtitle, isbn;
  final int? pages;
}

class PairedWorkEdit implements WorkEditService {
  PairedWorkEdit(this._controller, {this.writes});

  final AppController _controller;

  /// Where a change made with no server waits (ADR-0022); null sends only at once.
  final OfflineWrites? writes;

  @override
  bool get available => _controller.paired;

  String _route(Work w) => workRoute(realmOfKind(w.kind));

  int _id(Work w) => w.serverId ?? (throw const ServerException('not synced'));

  @override
  Future<void> fetchCastFromTvdb(Work work, {int? tvdbId}) =>
      serverCall<void>(_controller, (c) async {
        try {
          await c.postJson('/movies/${_id(work)}/cast/tvdb', {
            'tvdb_id': ?tvdbId,
          });
        } on ApiException catch (e) {
          // 409: the title has no TheTVDB id of its own, so the reader is asked for one
          if (e.status == 409 && tvdbId == null) throw NeedsTvdbId(e.detail);
          rethrow;
        }
      });

  @override
  Future<void> fetchCastFromImdb(Work work, String imdb) =>
      serverCall<void>(_controller, (c) async {
        await c.postJson('/movies/${_id(work)}/cast/imdb', {'imdb': imdb});
      });

  @override
  Future<void> addCast(
    Work work, {
    required String character,
    String actor = '',
  }) => serverCall<void>(_controller, (c) async {
    await c.postJson('${_route(work)}/${_id(work)}/cast', {
      'character': character,
      if (actor.isNotEmpty) 'actor': actor,
    });
  });

  @override
  Future<void> editCast(
    int castId, {
    required String character,
    String actor = '',
  }) => serverCall<void>(_controller, (c) async {
    await c.putJson('/cast/$castId', {'character': character, 'actor': actor});
  });

  @override
  Future<void> removeCast(int castId) =>
      serverCall<void>(_controller, (c) async {
        await c.delete('/cast/$castId');
      });

  @override
  Future<Map<String, Object?>> record(Work work) =>
      serverCall<Map<String, Object?>>(_controller, (c) async {
        return asMap(await c.getJsonLive('${_route(work)}/${_id(work)}'));
      });

  /// The whole record with [over] written on it, sent back (the server replaces the record on a save), and the
  /// record the server answers with.
  Future<Map<String, Object?>> _overlay(Work work, Map<String, Object?> over) =>
      serverCall<Map<String, Object?>>(_controller, (c) async {
        final path = '${_route(work)}/${_id(work)}';
        final cur = asMap(await c.getJsonLive(path));
        // `ratings` and `formats` are the server's to keep and tell (a rating goes by its own route, setRatings), not
        // part of a save: the record is sent back without them.
        final body = {...cur, ...over}
          ..remove('ratings')
          ..remove('formats');
        // a month and day belong to their year: a new year sent without its own does not take the old one's along
        for (final (year, md) in const [
          ('published_year', 'published_md'),
          ('release_year', 'release_md'),
        ]) {
          if (over.containsKey(year) &&
              over[year] != cur[year] &&
              !over.containsKey(md)) {
            body.remove(md);
          }
        }
        final answer = await c.putJson(path, body);
        return answer is Map ? Map<String, Object?>.from(answer) : {};
      });

  /// Writes [over] onto the server's record of [work] and leaves the rest as it is.
  Future<void> setRecord(Work work, Map<String, Object?> over) =>
      _overlay(work, over);

  @override
  Future<void> setFavorite(Work work, bool on) =>
      _overlay(work, {'favorite': on});

  @override
  Future<bool> setRatings(Work work, {int? book, int? audio}) async {
    final id = work.serverId;
    if (id == null || !_controller.paired || work.kind != WorkKind.book) {
      return false;
    }
    if (!(_controller.check?.capabilities?.hasRatings ?? false)) return false;
    final body = <String, Object?>{
      if (book != null) 'book': book == 0 ? null : book,
      if (audio != null) 'audio': audio == 0 ? null : audio,
    };
    if (body.isEmpty) return true;
    final path = '${_route(work)}/$id/ratings';
    final w = writes;
    try {
      if (w != null) {
        await w.write('PUT', path, body, local: () async {});
      } else {
        await serverCall<void>(_controller, (c) async {
          await c.putJson(path, body);
        });
      }
    } on ApiException catch (e) {
      throw ServerException(
        e.detail.isNotEmpty
            ? e.detail
            : tx('app.admin_service.the_server_could_not_do_that'),
      );
    }
    return true;
  }

  @override
  Future<void> addRead(
    Work work, {
    required String startedAt,
    required String finishedAt,
    required String outcome,
    String format = 'text',
  }) => serverCall<void>(_controller, (c) async {
    await c.postJson('${_route(work)}/${_id(work)}/reads', {
      'started_at': startedAt,
      'finished_at': finishedAt,
      'outcome': outcome,
      if (format == 'audio') 'format': 'audio',
    });
  });

  @override
  Future<void> updateRead(
    int readId, {
    required String startedAt,
    required String finishedAt,
    required String outcome,
  }) => serverCall<void>(_controller, (c) async {
    await c.putJson('/reads/$readId', {
      'started_at': startedAt,
      'finished_at': finishedAt,
      'outcome': outcome,
    });
  });

  @override
  Future<void> deleteRead(int readId) =>
      serverCall<void>(_controller, (c) async {
        await c.delete('/reads/$readId');
      });

  @override
  Future<void> saveDetails(Work work, WorkDetailsEdit edit) => _overlay(work, {
    'description': edit.description,
    'genres': edit.genres,
    'series': edit.series,
    'series_index': edit.seriesIndex,
    'links': edit.links,
    'publisher': ?edit.publisher,
    'subtitle': ?edit.subtitle,
    'pages': ?edit.pages,
    'isbn': ?edit.isbn,
  });

  @override
  Future<void> setSeries(Work work, String name, double index) =>
      _overlay(work, {'series': name, 'series_index': index});

  String _coverName(Work work, Map<String, Object?> record) {
    final v = record[_route(work) == '/books' ? 'cover_path' : 'poster_path'];
    return v is String ? v : '';
  }

  @override
  Future<String> setCoverFromLink(Work work, String url) async => _coverName(
    work,
    await _overlay(work, {
      _route(work) == '/books' ? 'cover_url' : 'poster_url': url,
    }),
  );

  @override
  Future<void> clearCover(Work work) => _overlay(work, {'clear_cover': true});

  @override
  Future<List<SourceCandidate>> findSources(Work work) =>
      serverCall<List<SourceCandidate>>(_controller, (c) async {
        final book = _route(work) == '/books';
        final isbn = work.details.isbn;
        final body = asMap(
          book
              ? await c.postJson('/books/lookup', {
                  'title': work.title,
                  if (work.creator.trim().isNotEmpty)
                    'author': work.creator.trim(),
                  if (isbn.isNotEmpty) 'isbn': isbn,
                })
              : await c.postJson('/movies/lookup', {
                  'title': work.title,
                  if (work.year != null) 'year': work.year,
                  'media_type': switch (work.kind) {
                    WorkKind.show => 'show',
                    WorkKind.game => 'game',
                    _ => 'movie',
                  },
                }),
        );
        final all = body['candidates'];
        return [
          if (all is List)
            for (final x in all)
              if (SourceCandidate.fromJson(x, book: book) != null)
                SourceCandidate.fromJson(x, book: book)!,
        ];
      });

  @override
  Future<void> linkSource(Work work, SourceCandidate c) {
    if (_route(work) == '/books') {
      return _overlay(work, {
        'source': c.source,
        'source_id': c.sourceId,
        if (c.googleId.isNotEmpty) 'google_id': c.googleId,
        if (c.openLibraryId.isNotEmpty) 'openlibrary_id': c.openLibraryId,
      });
    }
    return serverCall<void>(_controller, (client) async {
      await client.putJson('/movies/${_id(work)}', {
        'source': c.source,
        // TheTVDB's id is its own; TMDB's is the number, where the candidate says it
        'source_id': c.source != 'tvdb' && c.tmdbId > 0
            ? '${c.tmdbId}'
            : c.sourceId,
        'media_type': c.mediaType.isNotEmpty
            ? c.mediaType
            : switch (work.kind) {
                WorkKind.show => 'show',
                WorkKind.game => 'game',
                _ => 'movie',
              },
      });
    });
  }

  @override
  Future<void> removeCastActor(int castId) =>
      serverCall<void>(_controller, (c) async {
        await c.delete('/cast/$castId/actor');
      });
}

/// Gives the work page the [WorkEditService] without every screen taking one.
class WorkEditScope extends InheritedWidget {
  const WorkEditScope({super.key, required this.service, required super.child});

  final WorkEditService? service;

  static WorkEditService? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<WorkEditScope>()?.service;

  @override
  bool updateShouldNotify(WorkEditScope old) => old.service != service;
}
