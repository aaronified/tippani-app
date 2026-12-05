import 'dart:typed_data';

import '../../library/library_store.dart';
import '../../library/models.dart';
import '../abs/abs_client.dart';
import '../abs/abs_models.dart';
import 'edition_store.dart';
import 'match.dart';

/// What one run of the mirror did.
class MirrorReport {
  const MirrorReport({
    required this.batchId,
    this.created = 0,
    this.linked = 0,
    this.alreadyThere = 0,
    this.missing = 0,
    this.possibleDuplicates = const [],
  });

  final int batchId;

  /// Works made for books the phone had no work for.
  final int created, linked, alreadyThere, missing;

  /// Titles that were made into new works although a work of the same title with no author to compare existed.
  final List<String> possibleDuplicates;
}

/// Makes every book of the chosen Audiobookshelf libraries a work on the phone, as an `audio` edition.
///
/// A book joins an existing work when the title and the first author match; with no author on one side the
/// match is weak, and the book still becomes its own work (a duplicate is easier to undo than a book that
/// is missing) and is named in the report. Only a title, an author, a language and a year are kept on the
/// work: nothing here asks the server to look anything up. The works are ordinary local works, so the
/// ordinary push sync sends them.
class AbsMirror {
  AbsMirror({
    required this.library,
    required this.editions,
    this.sourceId = 'abs',
    DateTime Function()? clock,
    this.pageSize = 100,
  }) : _clock = clock ?? DateTime.now;

  final LibraryStore library;
  final EditionStore editions;
  final String sourceId;
  final int pageSize;
  final DateTime Function() _clock;

  /// How many books [libraryIds] hold, for the preview ("Mirror 1,240 items").
  Future<int> count(AbsClient client, List<String> libraryIds) async {
    var n = 0;
    for (final id in libraryIds) {
      n += (await client.books(id, limit: 1)).total;
    }
    return n;
  }

  /// Runs once over [libraryIds]. [onProgress] hears how many books were seen.
  Future<MirrorReport> run(
    AbsClient client,
    List<String> libraryIds, {
    void Function(int seen)? onProgress,
  }) async {
    final batch = await editions.startBatch(sourceId, _clock());
    final known = {
      for (final e in await editions.forSource(sourceId)) e.remoteId: e,
    };
    final seen = <String>{};

    // the phone's works, indexed by normalised title, built once
    final byTitle = <String, List<Work>>{};
    for (final w in await library.works(kind: WorkKind.book)) {
      byTitle.putIfAbsent(normalise(w.title), () => []).add(w);
    }

    var created = 0, linked = 0, already = 0, count = 0;
    final dupes = <String>[];

    for (final libId in libraryIds) {
      var page = 0;
      while (true) {
        final p = await client.books(libId, page: page, limit: pageSize);
        for (final b in p.books) {
          // a book listed twice in one run (a library changing under the run) is one book
          if (!seen.add(b.id)) continue;
          count++;
          final have = known[b.id];
          if (have != null) {
            already++;
            if (have.state == EditionState.missing) {
              await editions.put(have.copyWith(state: EditionState.linked));
            }
            continue;
          }
          final candidates = byTitle[normalise(b.title)] ?? const [];
          Work? strong;
          Work? weak;
          for (final w in candidates) {
            switch (matchOf(
              title: b.title,
              creator: b.author,
              otherTitle: w.title,
              otherCreator: w.creator,
            )) {
              case MatchStrength.strong:
                strong ??= w;
              case MatchStrength.weak:
                weak ??= w;
              case MatchStrength.none:
                break;
            }
          }
          if (strong != null) {
            await editions.put(
              Edition(
                workId: strong.id,
                type: EditionType.audio,
                sourceId: sourceId,
                remoteId: b.id,
                matchedBy: 'title_creator',
                batchId: batch,
              ),
            );
            linked++;
          } else {
            final w = await library.addWork(
              WorkDraft(
                title: b.title,
                kind: WorkKind.book,
                creator: b.author,
                year: int.tryParse(b.year),
                language: b.language,
              ),
            );
            byTitle.putIfAbsent(normalise(w.title), () => []).add(w);
            await editions.put(
              Edition(
                workId: w.id,
                type: EditionType.audio,
                sourceId: sourceId,
                remoteId: b.id,
                batchId: batch,
              ),
            );
            created++;
            if (weak != null) dupes.add(b.title);
          }
        }
        onProgress?.call(count);
        if ((page + 1) * pageSize >= p.total || p.books.isEmpty) break;
        page++;
      }
    }

    // an item the source no longer lists is marked missing; the work and its quotes stay
    var missing = 0;
    for (final e in known.values) {
      if (!seen.contains(e.remoteId) && e.state != EditionState.missing) {
        await editions.put(e.copyWith(state: EditionState.missing));
        missing++;
      }
    }

    await editions.finishBatch(
      batch,
      now: _clock(),
      created: created,
      linked: linked,
    );
    return MirrorReport(
      batchId: batch,
      created: created,
      linked: linked,
      alreadyThere: already,
      missing: missing,
      possibleDuplicates: dupes,
    );
  }

  /// What Audiobookshelf knows about the books this mirror added, put on their works: the cover (kept on the phone
  /// through [keepPicture]) and the details (description, genres, publisher, ISBN, subtitle, series and narrator).
  /// Only what the work has not got: a cover or details that came from the Tippani server are never replaced.
  ///
  /// At most [limit] books a call, so opening the app does not spend minutes on a large library; each call takes
  /// the next ones, and [onProgress] hears how many are done. Returns how many books still need a look.
  Future<int> fillMetadata(
    AbsClient client, {
    required Future<String> Function(Uint8List bytes, String fileName)
    keepPicture,
    int limit = 40,
    void Function(int done)? onProgress,
  }) async {
    var done = 0;
    var left = 0;
    for (final e in await editions.forSource(sourceId)) {
      if (e.state == EditionState.missing) continue;
      final w = await library.work(e.workId);
      if (w == null) continue;
      final needsCover = w.cover.isEmpty;
      final needsDetails = w.details.isEmpty;
      if (!needsCover && !needsDetails) continue;
      // asked once a session: a book with no cover there would take a place in every call otherwise
      if (_tried.contains(e.remoteId)) continue;
      if (done >= limit) {
        left++;
        continue;
      }
      done++;
      _tried.add(e.remoteId);
      // One book that fails (a reply the app does not read, a full disk) must not stop the others; the failures are
      // counted and the last one kept, so the Server tab can say what went wrong.
      if (needsDetails) {
        try {
          final d = await client.book(e.remoteId);
          await library.setWorkDetails(w.id, _detailsOf(d));
        } on Object catch (x) {
          failed++;
          lastFailure = '$x';
        }
      }
      if (needsCover) {
        try {
          final bytes = await client.coverBytes(e.remoteId);
          if (bytes == null) {
            failed++;
            lastFailure = 'no cover came back for ${e.remoteId}';
          } else {
            await library.setWorkCover(
              w.id,
              await keepPicture(bytes, 'cover.webp'),
            );
          }
        } on Object catch (x) {
          failed++;
          lastFailure = '$x';
        }
      }
      onProgress?.call(done);
    }
    return left;
  }

  final _tried = <String>{};

  /// How many cover or detail fetches failed since [forgetTried], and what the last failure said.
  int failed = 0;
  String lastFailure = '';

  /// Lets every book be looked at again, and clears the failure count: the Fetch button's start.
  void forgetTried() {
    _tried.clear();
    failed = 0;
    lastFailure = '';
  }

  static WorkDetails _detailsOf(AbsBookDetail d) {
    final b = d.book;
    final series = b.series.isEmpty
        ? ''
        : b.seriesSequence.isEmpty
        ? b.series
        : '${b.series} #${b.seriesSequence}';
    return WorkDetails(
      description: d.description,
      genres: d.genres,
      publisher: d.publisher,
      isbn: b.isbn,
      subtitle: b.subtitle,
      series: series,
      cast: [
        if (b.narrator.isNotEmpty)
          CastMember(character: 'Narrator', actor: b.narrator),
      ],
    );
  }

  /// Separates the book [b] from the work it was linked to: the work keeps its quotes and loses the audiobook, and
  /// the book becomes a work of its own, so a later run finds it known and does not link it again. Returns the new
  /// work, or null when the book is not linked to a work it shares (it is not known, or the mirror made its work).
  Future<Work?> unlink(AbsBook b) async {
    final e = await editions.byRemote(sourceId, b.id);
    if (e == null || e.matchedBy == 'created') return null;
    final w = await library.addWork(
      WorkDraft(
        title: b.title,
        kind: WorkKind.book,
        creator: b.author,
        year: int.tryParse(b.year),
        language: b.language,
      ),
    );
    await editions.put(e.copyWith(workId: w.id, matchedBy: 'created'));
    return w;
  }

  /// Takes back a run: works it made that have no quote and have not been edited since are deleted, and so are
  /// the editions it linked. Returns the titles it left because the reader had touched them.
  Future<List<String>> undo(int batchId) async {
    final left = <String>[];
    for (final e in await editions.inBatch(batchId)) {
      if (e.matchedBy != 'created') {
        await editions.remove(e.sourceId, e.remoteId);
        continue;
      }
      final w = await library.work(e.workId);
      if (w == null) {
        await editions.remove(e.sourceId, e.remoteId);
        continue;
      }
      final quotes = await library.quotes(workId: w.id, limit: 1);
      final edited = w.updatedAt.isAfter(w.createdAt);
      if (quotes.isNotEmpty || edited) {
        left.add(w.title);
        continue;
      }
      await library.deleteWork(w.id);
      await editions.remove(e.sourceId, e.remoteId);
    }
    await editions.markUndone(batchId);
    return left;
  }
}
