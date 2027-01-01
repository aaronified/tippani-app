import 'dart:async';
import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../listen/portion/quote_audio.dart';
import 'kind_fields.dart';
import '../search/search_terms.dart';
import '../sync/fingerprint.dart';
import 'bulk_ops.dart' show QuoteAsDraft;
import '../text/partial_date.dart';
import 'models.dart';
import 'search_match.dart' show workMatches;
import 'work_order.dart' show naturalCompare;
import 'works_index.dart';
import '../search/typo_correct.dart';

/// The app's own library of works and quotes, kept on the phone. It is what lets the app work with no
/// server: capture, browse, search, edit, tag and the quiz all read and write this and nothing else.
/// Pairing adds a push and a pull on top; it never replaces this.
abstract interface class LibraryStore {
  Future<Work> addWork(WorkDraft draft);
  Future<Work?> work(int id);
  Future<Work> updateWork(int id, WorkDraft draft);

  /// Deletes a work and every quote that came from it.
  Future<void> deleteWork(int id);

  /// Works, by title, optionally of one kind and matching a query word by word (see workMatches). Every one: there
  /// is no cap. A fresh list each call, which the caller may sort.
  Future<List<Work>> works({WorkKind? kind, String query = ''});

  /// Every work, with the lookups the screens and the search make in them (by id, by credited name). Shared: the
  /// same index comes back until a work is written, so the screens that each need the whole shelf read it once.
  Future<WorksIndex> worksIndex();

  /// How many works of each kind there are, and how many quotes are from works of that kind (a kind with neither
  /// is not in the map). For Home's tiles, which count the library without reading it.
  Future<Map<WorkKind, ({int works, int quotes})>> kindCounts();

  Future<Quote> addQuote(QuoteDraft draft);
  Future<Quote?> quote(int id);
  Future<Quote> updateQuote(int id, QuoteDraft draft);
  Future<void> deleteQuote(int id);

  /// Takes back a [deleteQuote] (the Undo of a delete). When the server has not been told of the delete yet, the
  /// quote returns as itself, with the server's row it was linked to; true. When it has been told, the server's
  /// bin holds the original and what comes back here is a new quote, with no anthology and no link; false. A quote
  /// that was never on the server has nothing to lose and is always true.
  Future<bool> undeleteQuote(Quote gone);
  Future<void> setFavorite(int id, bool favorite);

  /// Quotes, newest met first. [query] is read word by word: every word, or quoted phrase, must be in the words,
  /// the translation, the note, who said it, the work's title or creator, or a tag of the quote (each word in any
  /// one of these). [tag] keeps only quotes with that tag.
  ///
  /// [standalone] keeps only quotes with no work behind them (a line from a speech, a proverb, something a
  /// friend said): the quote board. [onThisDay] keeps the quotes noted on that date's month and day (in the phone's
  /// time zone) in an earlier year: Home's "On this day".
  ///
  /// EVERY MATCHING QUOTE unless [limit] is given: there is no default cap. A screen that shows a long list asks for
  /// a page at a time ([limit] and [offset], in the same order) and says how many there are with [countQuotes]; a
  /// list that has to be whole (one work's quotes, an export) leaves [limit] out.
  Future<List<Quote>> quotes({
    int? workId,
    String query = '',
    bool favouritesOnly = false,
    String? tag,
    int? boardId,
    bool unfiled = false,
    bool standalone = false,
    DateTime? onThisDay,
    int? limit,
    int offset = 0,
  });

  /// How many quotes [quotes] gives with the same narrowing: the whole count, however many a screen has loaded.
  Future<int> countQuotes({
    int? workId,
    String query = '',
    bool favouritesOnly = false,
    String? tag,
    int? boardId,
    bool unfiled = false,
    bool standalone = false,
    DateTime? onThisDay,
  });

  /// The quotes linked to the server's row [serverId]. The server numbers each table on its own, so a highlight and
  /// a line can share one: the caller tells them apart by their works.
  Future<List<Quote>> quotesByServerId(int serverId);

  /// Who said the quotes of [workId] (of every quote, when null): each "who said it" field as typed, once, the most
  /// recently noted first. For a form to suggest.
  Future<List<String>> speakers({int? workId});

  /// The languages the quotes are marked with, each once.
  Future<List<String>> quoteLanguages();

  /// How many quotes wear each tag, by the tag's name.
  Future<Map<String, int>> tagCounts();

  /// The library's own words that could stand for [terms] in a typo correction ([SearchVocabularyIndex.correct]),
  /// with how many works and quotes each is in: the result of correcting [terms] against it is the same as against
  /// every word of the library, but only the words that could matter are read. [includeQuotes] false reads only the
  /// works' words.
  Future<SearchVocabularyIndex> typoVocabulary(
    List<SearchTerm> terms, {
    bool includeQuotes = true,
  });

  Future<List<String>> tags();
  Future<LibraryCounts> counts();

  /// How many quotes each work has, by work id (a work with none is not in the map).
  Future<Map<int, int>> quoteCounts();

  /// The works that have no cover or no details yet, by id, with which of the two each lacks (a work with both is
  /// not in the map). One read, for a metadata fill (the Audiobookshelf mirror's) to find what it has to fetch
  /// without asking for each work in turn.
  Future<Map<int, ({bool cover, bool details})>> worksLackingMetadata();

  /// What the paired server has never been given: works and quotes whose `server_id` is empty, oldest first.
  Future<List<Work>> unsyncedWorks();
  Future<List<Quote>> unsyncedQuotes();

  /// Records the server's id for a work or quote it now holds. Changes nothing else, not even `updated_at`:
  /// being on the server is not an edit.
  Future<void> setWorkServerId(int id, int serverId);
  Future<void> setQuoteServerId(int id, int serverId);

  /// Records what the phone and the server last agreed a work or quote said. Like the server id, it is not
  /// an edit and leaves `updated_at` alone.
  Future<void> markWorkSynced(int id, String hash);
  Future<void> markQuoteSynced(int id, String hash);

  /// Sets where in the audiobook a quote was said (ADR-0057). Not an edit: `updated_at` and the sync agreement are
  /// left alone, because the audio time is not part of what the two sides compare.
  Future<void> setQuoteAudio(int id, QuoteAudio audio);

  /// Adds a work or quote that came from the server, already linked to it and already agreed. One write,
  /// so a crash cannot leave it without its server id (which would send it back up as a duplicate).
  Future<Work> adoptWork(WorkDraft draft, int serverId, String hash);
  Future<Quote> adoptQuote(QuoteDraft draft, int serverId, String hash);

  /// Everything, as JSON-encodable data, for a backup or an export.
  Future<Map<String, Object?>> exportAll();

  /// What the reader deleted here that the server still holds, to be deleted there too (its bin keeps it for
  /// a while). Written when a linked work or quote is deleted; cleared once the server has been told.
  Future<List<PendingDeletion>> pendingDeletions();
  Future<void> clearDeletion(int id);

  /// Where the incremental sync stopped in [owner]'s change log on the server (the `next` it was last given), or null
  /// when none is kept for [owner] ([AppController.owner]: that server and that account). A place kept for another
  /// owner is never answered, so it cannot be replayed against another library (ADR-0073).
  Future<String?> syncCursor(String owner);

  /// Keeps [cursor] as [owner]'s place, replacing whatever was kept (for any owner).
  Future<void> setSyncCursor(String owner, String cursor);

  /// Forgets the kept place, so the next sync reads the whole library again: the pairing ended, or the library was
  /// replaced from a backup. [replaceAll] does it itself.
  Future<void> forgetSyncCursor();

  /// Whether the server is known to hold an audio time for quote [id] (ADR-0057): set by the sync from each row it reads
  /// and after it sends one. The change feed sends a row only when the server changed it, so a time the phone holds and
  /// the server lacks is found from this, not from a row (ADR-0073). Not an edit; nothing is announced.
  Future<void> setQuoteAudioOnServer(int id, bool held);

  /// The linked quotes holding an audio time the server is not known to hold.
  Future<Set<int>> quotesAudioNotOnServer();

  /// Forgets that a work or quote is on the server, so the next push sends it as new.
  Future<void> unlinkWork(int id);
  Future<void> unlinkQuote(int id);

  /// Removes a work or quote because the server no longer has it. Unlike [deleteWork] and [deleteQuote] it
  /// leaves no pending deletion behind, which would only tell the server what it already knows.
  Future<void> dropWork(int id);
  Future<void> dropQuote(int id);

  /// Records which cover file the server holds for a work ('' for none). Changes nothing else, not even
  /// `updated_at`: a cover is metadata, not an edit.
  Future<void> setWorkCover(int id, String name);

  /// Keeps what the server knows about a work (see [WorkDetails]). Changes nothing else, not even `updated_at`.
  Future<void> setWorkDetails(int id, WorkDetails details);

  /// Sets the rating of a work's BOOK in half stars (0 to 10; 0 clears it). The reader's own. A server with the
  /// `ratings` feature is told ([WorkEditService.setRatings]); for one without, a fetch of the work's record leaves
  /// it as it is.
  Future<void> setWorkRating(int id, int halves);

  /// Sets the rating of a work's AUDIOBOOK in half stars, the same way.
  Future<void> setWorkAudioRating(int id, int halves);

  /// The boards, by name, each with how many quotes are on it.
  Future<List<Board>> boards();

  /// Makes a board. A name already in use (any letter case) is an error.
  Future<Board> addBoard(String name, {String color = ''});
  Future<void> renameBoard(int id, String name);
  Future<void> recolourBoard(int id, String color);

  /// Deletes a board. Its quotes are kept, and are no longer on any board.
  Future<void> deleteBoard(int id);

  /// Board sync. [linkBoard] records the server's id, the agreed fingerprint and the server's row;
  /// [adoptBoard] makes a board that came from the server; [applyBoard] writes the server's name and colour
  /// over a board; [dropBoard] removes a board the server no longer has (no pending deletion is left).
  /// None of them fires [changes]: that is for what the reader does.
  Future<void> linkBoard(int id, int serverId, String hash, Map row);
  Future<Board> adoptBoard(
    String name,
    String color,
    int serverId,
    String hash,
    Map row,
  );
  Future<void> applyBoard(
    int id,
    String name,
    String color,
    String hash,
    Map row,
  );
  Future<void> dropBoard(int id);

  /// Forgets that a board is on the server, so the next sync sends it as new.
  Future<void> unlinkBoard(int id);

  /// Where the standalone quotes that are on the server are filed, here and there, and where they were filed
  /// when the two last agreed.
  Future<List<Filing>> filings();

  /// Files a quote on a board here ([boardId] null: on none). No `updated_at`, no [changes].
  Future<void> setQuoteBoard(int quoteId, int? boardId);

  /// Records the server's board the quote was filed on at the last agreement.
  Future<void> markQuoteFiled(int quoteId, int? serverBoard);

  /// Fires after the reader changes the library (add, edit, delete, favourite). Not for what a sync writes: a
  /// sync, a mirror or a fill writes inside [bulk], which never fires this. The automatic sync counts these as the
  /// reader's edits, to send.
  Stream<void> get changes;

  /// Fires whenever what a screen shows may have changed: after each of [changes], once at the end of a [bulk] that
  /// wrote anything, and shortly after a run of covers arrives. THE ONE A SCREEN LISTENS TO; a screen that listens to
  /// [changes] misses what a sync brings down.
  Stream<void> get updates;

  /// Runs [body] as ONE write: every read and write it makes through this store is in one transaction, which is
  /// committed when [body] completes and rolled back, with nothing written, if it throws (the error is rethrown).
  ///
  /// ```dart
  /// Future<T> bulk<T>(Future<T> Function() body, {bool edit = false});
  /// ```
  ///
  /// * NO [changes] FIRES FOR ANY ROW IT WRITES, and none at the end unless [edit] is true. A sync, the
  ///   Audiobookshelf mirror and a metadata fill call it with [edit] false: what they write is not the reader's edit,
  ///   so the automatic sync does not count it and start a second run.
  /// * [updates] fires ONCE at the end, after the commit, if [body] wrote anything; never per row. The screens reload
  ///   once.
  /// * [edit] true is for the reader's own changes made many at a time (a bulk delete, a merge, a retag): one
  ///   [changes] and one [updates] at the end, instead of one of each per row.
  /// * A [bulk] inside a [bulk] joins the outer one (and its [edit] makes the outer one an edit).
  /// * Calls made from outside [body] while it runs (another screen reading) wait for it to finish, so keep a bulk
  ///   to writing: do the network fetching first and write a page of rows (hundreds to a few thousand) per bulk, not
  ///   one bulk around a whole download. [body] must not wait on anything that itself waits on this store from
  ///   outside [body] (a screen's reload): that would wait forever.
  /// * The other stores (editions, settings) are not part of the transaction.
  Future<T> bulk<T>(Future<T> Function() body, {bool edit = false});

  /// Replaces everything with what [exportAll] gave. Validated first and written in one transaction, so a
  /// damaged file changes nothing.
  Future<void> replaceAll(Map<String, Object?> data);
}

/// One standalone quote that is on the server: which board it is on here ([boardServerId] is that board's id
/// on the server), and the server's board at the last agreement ([agreed]).
class Filing {
  const Filing({
    required this.quoteId,
    required this.quoteServerId,
    required this.boardId,
    required this.boardServerId,
    required this.agreed,
  });
  final int quoteId;
  final int quoteServerId;
  final int? boardId;
  final int? boardServerId;
  final int? agreed;
}

/// A delete the server has yet to hear of: [route] is the server's collection (`/books`, `/annotations`...).
class PendingDeletion {
  const PendingDeletion(this.id, this.route, this.serverId);
  final int id;
  final String route;
  final int serverId;
}

class LibraryException implements Exception {
  const LibraryException(this.message);
  final String message;

  @override
  String toString() => 'LibraryException($message)';
}

/// SQLite on the phone (or in memory, in a test).
class SqliteLibraryStore implements LibraryStore {
  SqliteLibraryStore(
    this._db, {
    DateTime Function()? clock,
    this._indexed = false,
    this._worded = false,
  }) : _clock = clock ?? DateTime.now;

  /// Whether the word index and its vocabulary exist ([_createWordIndex]).
  final bool _worded;

  final Database _db;

  /// Whether the FTS5 search index exists (ADR-0061). With it a word of three letters or more is found through the
  /// index; without it, or for a shorter word, the search reads the rows with `LIKE`, as before.
  final bool _indexed;
  final DateTime Function() _clock;

  static const schemaVersion = 15;

  /// The longest a quote's text or a title may be. A pasted book is not a quote.
  static const maxText = 20000;
  static const maxTitle = 500;

  /// Opens (and creates, or upgrades) the library at [path]. Use `inMemoryDatabasePath` for a test.
  ///
  /// [singleInstance] is sqflite's: true (the default) shares one connection per path, which is right for
  /// the app and wrong for two independent in-memory libraries in one test.
  static Future<SqliteLibraryStore> open(
    String path, {
    DateTime Function()? clock,
    bool singleInstance = true,
  }) async {
    final db = await openDatabase(
      path,
      version: schemaVersion,
      singleInstance: singleInstance,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
        // WAL: a write appends to the log instead of rewriting pages, and synchronous=NORMAL syncs at checkpoints, not
        // at each commit; safe against a crash of the app (only a power cut can lose the last commits, never corrupt).
        // Nothing copies the database file: the app's backup is exportAll's JSON. Android's own backup copies the
        // folder with the log beside it, and checkpoint() folds the log in after every bulk write and a restore.
        // An in-memory database answers 'memory' and stays as it is.
        await db.rawQuery('PRAGMA journal_mode = WAL');
        await db.execute('PRAGMA synchronous = NORMAL');
      },
      onCreate: (db, v) async => _create(db),
      onUpgrade: (db, from, to) async {
        if (from < 2) {
          await db.execute('ALTER TABLE works ADD COLUMN synced_hash TEXT');
          await db.execute('ALTER TABLE quotes ADD COLUMN synced_hash TEXT');
        }
        if (from < 3) await _createDeletions(db);
        if (from < 8) {
          // Where in the audiobook a quote was said (ADR-0057). Empty for every quote already here.
          await db.execute(
            "ALTER TABLE quotes ADD COLUMN audio TEXT NOT NULL DEFAULT ''",
          );
        }
        if (from < 10) {
          // A standalone quote's kind and the fields only some kinds show, as one JSON column (empty for every quote
          // already here).
          await db.execute(
            "ALTER TABLE quotes ADD COLUMN kind_fields TEXT NOT NULL DEFAULT ''",
          );
        }
        if (from < 9) await _createSearchIndex(db);
        if (from < 7) {
          if (from >= 6) {
            await db.execute('ALTER TABLE boards ADD COLUMN server_id INTEGER');
            await db.execute('ALTER TABLE boards ADD COLUMN synced_hash TEXT');
            await db.execute(
              "ALTER TABLE boards ADD COLUMN server_row TEXT NOT NULL DEFAULT ''",
            );
          }
          await db.execute(
            'ALTER TABLE quotes ADD COLUMN board_synced INTEGER',
          );
        }
        if (from < 6) {
          await _createBoards(db);
          await db.execute(
            'ALTER TABLE quotes ADD COLUMN board_id INTEGER REFERENCES boards(id) ON DELETE SET NULL',
          );
        }
        if (from < 5) {
          await db.execute(
            "ALTER TABLE works ADD COLUMN details TEXT NOT NULL DEFAULT ''",
          );
        }
        if (from < 4) {
          await db.execute(
            "ALTER TABLE works ADD COLUMN cover TEXT NOT NULL DEFAULT ''",
          );
        }
        // last: it indexes columns some of the steps above add
        if (from < 11) await _createScale(db);
        if (from < 12) {
          await _createSyncCursor(db);
          // whether the server holds a quote's audio time (ADR-0073): unknown, so 0, for every quote already here; the
          // first sync after this reads the whole library and learns it
          await db.execute(
            'ALTER TABLE quotes ADD COLUMN audio_on_server INTEGER NOT NULL DEFAULT 0',
          );
        }
        if (from < 13) {
          // The series and ISBN of a book now come with every sync (ADR-0085), but the change feed sends only what changed
          // after its place: forget the place, so the first sync after this reads the whole library once and every work
          // takes its series.
          await db.execute('DELETE FROM sync_cursor');
        }
        if (from < 14) {
          // Whether a work's year is a guess ("c. 300 BCE"): no for every work already here
          // (read first: a step that runs twice, as when a version is set back by hand, must not stop the library opening)
          final cols = await db.rawQuery('PRAGMA table_info(works)');
          if (!cols.any((c) => c['name'] == 'year_circa')) {
            await db.execute(
              'ALTER TABLE works ADD COLUMN year_circa INTEGER NOT NULL DEFAULT 0',
            );
          }
          // and the server holds the flag too, which the first sync after this should read off every work
          await db.execute('DELETE FROM sync_cursor');
        }
        if (from < 15) {
          // A work's month and day beside its year (ADR-0158): none yet for any work here
          final cols = await db.rawQuery('PRAGMA table_info(works)');
          if (!cols.any((c) => c['name'] == 'month_day')) {
            await db.execute(
              "ALTER TABLE works ADD COLUMN month_day TEXT NOT NULL DEFAULT ''",
            );
            await db.execute(
              'ALTER TABLE works ADD COLUMN month_day_mine INTEGER NOT NULL DEFAULT 0',
            );
          }
          // the server may hold them already: the first sync after this reads them off every work
          await db.execute('DELETE FROM sync_cursor');
        }
      },
    );
    Future<bool> has(String name) async => (await db.rawQuery(
      'SELECT 1 FROM sqlite_master WHERE name = ?',
      [name],
    )).isNotEmpty;
    return SqliteLibraryStore(
      db,
      clock: clock,
      indexed: await has('quotes_fts'),
      worded: await has('quote_vocab') && await has('work_vocab'),
    );
  }

  /// Version 11, for a library of ten thousand works: the indexes a board's count and a tag's clean-up look up by,
  /// the search index's update triggers narrowed to the columns it holds (a sync marking a row synced no longer
  /// rewrites its index entry), and the library's own words ([_createWordIndex]).
  static Future<void> _createScale(Database db) async {
    await db.execute(
      'CREATE INDEX IF NOT EXISTS quotes_board ON quotes(board_id)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS quote_tags_tag ON quote_tags(tag_id)',
    );
    final fts = (await db.rawQuery(
      "SELECT 1 FROM sqlite_master WHERE name = 'quotes_fts'",
    )).isNotEmpty;
    if (fts) {
      await db.execute('DROP TRIGGER IF EXISTS quotes_fts_au');
      await db.execute('''
        CREATE TRIGGER quotes_fts_au AFTER UPDATE OF text, translation, note, speaker ON quotes BEGIN
          INSERT INTO quotes_fts(quotes_fts, rowid, text, translation, note, speaker)
          VALUES ('delete', old.id, old.text, old.translation, old.note, old.speaker);
          INSERT INTO quotes_fts(rowid, text, translation, note, speaker)
          VALUES (new.id, new.text, new.translation, new.note, new.speaker);
        END''');
      await db.execute('DROP TRIGGER IF EXISTS works_fts_au');
      await db.execute('''
        CREATE TRIGGER works_fts_au AFTER UPDATE OF title, creator ON works BEGIN
          INSERT INTO works_fts(works_fts, rowid, title, creator)
          VALUES ('delete', old.id, old.title, old.creator);
          INSERT INTO works_fts(rowid, title, creator) VALUES (new.id, new.title, new.creator);
        END''');
    }
    await _createWordIndex(db);
  }

  /// The words of a work that typo correction reads ([SearchVocabularyIndex.fromLibrary]): its title and creator,
  /// and from its details the subtitle, series, publisher, genres and cast. [r] is the row (`new`, `old`, `w`).
  static String _workWords(String r) =>
      "$r.title || ' ' || $r.creator || ' ' || (CASE WHEN json_valid($r.details) THEN "
      "coalesce(json_extract($r.details, '\$.subtitle'), '') || ' ' || "
      "coalesce(json_extract($r.details, '\$.series'), '') || ' ' || "
      "coalesce(json_extract($r.details, '\$.publisher'), '') || ' ' || "
      "coalesce((SELECT group_concat(g.value, ' ') FROM json_each($r.details, '\$.genres') g), '') || ' ' || "
      "coalesce((SELECT group_concat(coalesce(json_extract(c.value, '\$.character'), '') || ' ' || "
      "coalesce(json_extract(c.value, '\$.actor'), ''), ' ') FROM json_each($r.details, '\$.cast') c), '') "
      "ELSE '' END)";

  /// THE LIBRARY'S OWN WORDS, kept by SQLite as the rows change, for typo correction: a word index (unicode61, one
  /// token per word, case folded, accents kept) over the quotes' text, translation, note and speaker and over the
  /// works' words ([_workWords]), and a vocabulary table over each that lists every word with how many rows hold it.
  /// A search that finds nothing reads the few words near what was typed from these instead of loading the whole
  /// library and splitting it into words (seconds, at fifty thousand quotes). Without FTS5 nothing is made and the
  /// correction reads the rows, as before.
  static Future<void> _createWordIndex(Database db) async {
    const tokenizer = "tokenize='unicode61 remove_diacritics 0'";
    try {
      await db.execute(
        "CREATE VIRTUAL TABLE quote_words USING fts5(text, translation, note, speaker, content='quotes', content_rowid='id', $tokenizer)",
      );
      await db.execute(
        "CREATE VIRTUAL TABLE work_words USING fts5(words, content='', $tokenizer)",
      );
      await db.execute(
        "CREATE VIRTUAL TABLE quote_vocab USING fts5vocab(quote_words, 'row')",
      );
      await db.execute(
        "CREATE VIRTUAL TABLE work_vocab USING fts5vocab(work_words, 'row')",
      );
      await db.execute('''
        CREATE TRIGGER quote_words_ai AFTER INSERT ON quotes BEGIN
          INSERT INTO quote_words(rowid, text, translation, note, speaker)
          VALUES (new.id, new.text, new.translation, new.note, new.speaker);
        END''');
      await db.execute('''
        CREATE TRIGGER quote_words_ad AFTER DELETE ON quotes BEGIN
          INSERT INTO quote_words(quote_words, rowid, text, translation, note, speaker)
          VALUES ('delete', old.id, old.text, old.translation, old.note, old.speaker);
        END''');
      await db.execute('''
        CREATE TRIGGER quote_words_au AFTER UPDATE OF text, translation, note, speaker ON quotes BEGIN
          INSERT INTO quote_words(quote_words, rowid, text, translation, note, speaker)
          VALUES ('delete', old.id, old.text, old.translation, old.note, old.speaker);
          INSERT INTO quote_words(rowid, text, translation, note, speaker)
          VALUES (new.id, new.text, new.translation, new.note, new.speaker);
        END''');
      await db.execute('''
        CREATE TRIGGER work_words_ai AFTER INSERT ON works BEGIN
          INSERT INTO work_words(rowid, words) VALUES (new.id, ${_workWords('new')});
        END''');
      await db.execute('''
        CREATE TRIGGER work_words_ad AFTER DELETE ON works BEGIN
          INSERT INTO work_words(work_words, rowid, words) VALUES ('delete', old.id, ${_workWords('old')});
        END''');
      await db.execute('''
        CREATE TRIGGER work_words_au AFTER UPDATE OF title, creator, details ON works BEGIN
          INSERT INTO work_words(work_words, rowid, words) VALUES ('delete', old.id, ${_workWords('old')});
          INSERT INTO work_words(rowid, words) VALUES (new.id, ${_workWords('new')});
        END''');
      await db.execute(
        "INSERT INTO quote_words(quote_words) VALUES ('rebuild')",
      );
      await db.execute(
        'INSERT INTO work_words(rowid, words) SELECT w.id, ${_workWords('w')} FROM works w',
      );
    } on DatabaseException {
      for (final t in [
        'quote_words_ai',
        'quote_words_ad',
        'quote_words_au',
        'work_words_ai',
        'work_words_ad',
        'work_words_au',
      ]) {
        await db.execute('DROP TRIGGER IF EXISTS $t');
      }
      for (final t in [
        'quote_vocab',
        'work_vocab',
        'quote_words',
        'work_words',
      ]) {
        try {
          await db.execute('DROP TABLE IF EXISTS $t');
        } on DatabaseException {
          // never made: nothing to drop
        }
      }
    }
  }

  /// The FTS5 index over quotes (text, translation, note, speaker) and works (title, creator). The trigram tokenizer
  /// finds a piece of a word, as the box always did, but from an index; the triggers keep it in step with the rows.
  /// If this SQLite has no FTS5 nothing is left half made and the search reads the rows instead.
  static Future<void> _createSearchIndex(Database db) async {
    const tokenizer = "tokenize='trigram remove_diacritics 1'";
    try {
      await db.execute(
        "CREATE VIRTUAL TABLE quotes_fts USING fts5(text, translation, note, speaker, content='quotes', content_rowid='id', $tokenizer)",
      );
      await db.execute(
        "CREATE VIRTUAL TABLE works_fts USING fts5(title, creator, content='works', content_rowid='id', $tokenizer)",
      );
      await db.execute('''
        CREATE TRIGGER quotes_fts_ai AFTER INSERT ON quotes BEGIN
          INSERT INTO quotes_fts(rowid, text, translation, note, speaker)
          VALUES (new.id, new.text, new.translation, new.note, new.speaker);
        END''');
      await db.execute('''
        CREATE TRIGGER quotes_fts_ad AFTER DELETE ON quotes BEGIN
          INSERT INTO quotes_fts(quotes_fts, rowid, text, translation, note, speaker)
          VALUES ('delete', old.id, old.text, old.translation, old.note, old.speaker);
        END''');
      await db.execute('''
        CREATE TRIGGER quotes_fts_au AFTER UPDATE ON quotes BEGIN
          INSERT INTO quotes_fts(quotes_fts, rowid, text, translation, note, speaker)
          VALUES ('delete', old.id, old.text, old.translation, old.note, old.speaker);
          INSERT INTO quotes_fts(rowid, text, translation, note, speaker)
          VALUES (new.id, new.text, new.translation, new.note, new.speaker);
        END''');
      await db.execute('''
        CREATE TRIGGER works_fts_ai AFTER INSERT ON works BEGIN
          INSERT INTO works_fts(rowid, title, creator) VALUES (new.id, new.title, new.creator);
        END''');
      await db.execute('''
        CREATE TRIGGER works_fts_ad AFTER DELETE ON works BEGIN
          INSERT INTO works_fts(works_fts, rowid, title, creator)
          VALUES ('delete', old.id, old.title, old.creator);
        END''');
      await db.execute('''
        CREATE TRIGGER works_fts_au AFTER UPDATE ON works BEGIN
          INSERT INTO works_fts(works_fts, rowid, title, creator)
          VALUES ('delete', old.id, old.title, old.creator);
          INSERT INTO works_fts(rowid, title, creator) VALUES (new.id, new.title, new.creator);
        END''');
      await db.execute("INSERT INTO quotes_fts(quotes_fts) VALUES ('rebuild')");
      await db.execute("INSERT INTO works_fts(works_fts) VALUES ('rebuild')");
    } on DatabaseException {
      for (final t in [
        'quotes_fts_ai',
        'quotes_fts_ad',
        'quotes_fts_au',
        'works_fts_ai',
        'works_fts_ad',
        'works_fts_au',
      ]) {
        await db.execute('DROP TRIGGER IF EXISTS $t');
      }
      for (final t in ['quotes_fts', 'works_fts']) {
        try {
          await db.execute('DROP TABLE IF EXISTS $t');
        } on DatabaseException {
          // never made: nothing to drop
        }
      }
    }
  }

  final _changes = StreamController<void>.broadcast(sync: true);
  final _updates = StreamController<void>.broadcast(sync: true);

  @override
  Stream<void> get changes => _changes.stream;

  @override
  Stream<void> get updates => _updates.stream;

  // ---- one write at a time, and who is told -----------------------------------------------------------

  /// The [bulk] the current code runs inside, found through its zone: only the calls made from [bulk]'s body (and
  /// what they await) are in it, so a screen reading at the same time is not.
  final _bulkKey = Object();

  _Bulk? get _bulk {
    final b = Zone.current[_bulkKey];
    return b is _Bulk ? b : null;
  }

  /// Where a read or a write goes: the bulk's transaction inside a [bulk], else the database.
  DatabaseExecutor get _ex => _bulk?.tx ?? _db;

  /// [f] in a transaction of its own, or in the bulk's when inside one (sqflite has no nested transactions).
  Future<T> _txn<T>(Future<T> Function(DatabaseExecutor tx) f) {
    final b = _bulk;
    return b != null ? f(b.tx) : _db.transaction(f);
  }

  /// The reader changed something: [changes] and [updates] fire now, or inside a [bulk] it is noted for its end.
  /// [works]: a work was written, so the shared works index is read again.
  void _edited({bool works = false}) {
    if (works) _worksGen++;
    final b = _bulk;
    if (b != null) {
      b.wrote = true;
      return;
    }
    _changes.add(null);
    _updates.add(null);
  }

  /// Something that is not the reader's edit was written (a server id, a sync's agreement, details): no one is told
  /// now; inside a [bulk], [updates] fires at its end.
  void _quiet({bool works = false}) {
    if (works) _worksGen++;
    final b = _bulk;
    if (b != null) b.wrote = true;
  }

  @override
  Future<T> bulk<T>(Future<T> Function() body, {bool edit = false}) async {
    final outer = _bulk;
    if (outer != null) {
      if (edit) outer.edit = true;
      return body();
    }
    final b = _Bulk(edit);
    final T result;
    try {
      result = await _db.transaction((tx) {
        b.tx = tx;
        return runZoned(body, zoneValues: {_bulkKey: b});
      });
    } catch (_) {
      // rolled back: what the body read or wrote of the works is gone with it
      _worksGen++;
      rethrow;
    }
    if (b.wrote) {
      _worksGen++;
      await checkpoint();
      if (b.edit) _changes.add(null);
      _updates.add(null);
    }
    return result;
  }

  /// The journal mode SQLite is in: 'wal' for a library on disk, 'memory' for one in memory.
  Future<String> journalMode() async =>
      '${(await _db.rawQuery('PRAGMA journal_mode')).single.values.first}';

  /// Folds the write-ahead log into the database file, so the file alone is the whole library (for anything that
  /// copies it: Android's own backup). Done after every [bulk] that wrote and after a restore; cheap when the log
  /// is short, a no-op for a database in memory.
  Future<void> checkpoint() async {
    try {
      await _db.rawQuery('PRAGMA wal_checkpoint(TRUNCATE)');
    } on DatabaseException {
      // busy: SQLite checkpoints by itself as the log grows
    }
  }

  // ---- the works, read once and shared -------------------------------------------------------------------

  /// Bumped by every write to the works table: the shared [WorksIndex] is kept only while it has not moved.
  int _worksGen = 0;
  Future<WorksIndex>? _index;
  int _indexGen = -1;

  @override
  Future<WorksIndex> worksIndex() {
    // inside a bulk the rows may yet be rolled back, so nothing read there is kept for anyone else
    if (_bulk != null) return _readIndex();
    final kept = _index;
    if (kept != null && _indexGen == _worksGen) return kept;
    final gen = _worksGen;
    final reading = _readIndex();
    _index = reading;
    _indexGen = gen;
    reading.then<void>(
      (_) {},
      onError: (Object _) {
        if (identical(_index, reading)) _index = null;
      },
    );
    return reading;
  }

  Future<WorksIndex> _readIndex() async {
    final rows = await _ex.query('works', orderBy: 'title COLLATE NOCASE, id');
    return WorksIndex([for (final r in rows) _work(r)]);
  }

  static Future<void> _createBoards(Database db) => db.execute('''
      CREATE TABLE boards (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL UNIQUE COLLATE NOCASE,
        color TEXT NOT NULL DEFAULT '',
        created_at TEXT NOT NULL,
        server_id INTEGER,
        synced_hash TEXT,
        server_row TEXT NOT NULL DEFAULT ''
      )''');

  /// Version 12: the incremental sync's place in the server's change log (ADR-0073). One row at most, with the owner
  /// it belongs to; kept in the library's own file so the place and the rows it describes are copied, restored and lost
  /// together.
  static Future<void> _createSyncCursor(Database db) => db.execute('''
      CREATE TABLE IF NOT EXISTS sync_cursor (
        owner TEXT NOT NULL,
        cursor TEXT NOT NULL
      )''');

  static Future<void> _createDeletions(Database db) => db.execute('''
      CREATE TABLE deletions (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        route TEXT NOT NULL,
        server_id INTEGER NOT NULL,
        deleted_at TEXT NOT NULL
      )''');

  static Future<void> _create(Database db) async {
    await db.execute('''
      CREATE TABLE works (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        kind TEXT NOT NULL,
        title TEXT NOT NULL,
        creator TEXT NOT NULL DEFAULT '',
        year INTEGER,
        year_circa INTEGER NOT NULL DEFAULT 0,
        language TEXT NOT NULL DEFAULT '',
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        server_id INTEGER,
        synced_hash TEXT,
        cover TEXT NOT NULL DEFAULT '',
        details TEXT NOT NULL DEFAULT '',
        month_day TEXT NOT NULL DEFAULT '',
        month_day_mine INTEGER NOT NULL DEFAULT 0
      )''');
    await db.execute('''
      CREATE TABLE quotes (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        work_id INTEGER REFERENCES works(id) ON DELETE CASCADE,
        text TEXT NOT NULL,
        translation TEXT NOT NULL DEFAULT '',
        language TEXT NOT NULL DEFAULT '',
        speaker TEXT NOT NULL DEFAULT '',
        chapter TEXT NOT NULL DEFAULT '',
        location TEXT NOT NULL DEFAULT '',
        note TEXT NOT NULL DEFAULT '',
        color TEXT NOT NULL DEFAULT 'yellow',
        favorite INTEGER NOT NULL DEFAULT 0,
        noted_at TEXT NOT NULL,
        source TEXT NOT NULL DEFAULT 'manual',
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        server_id INTEGER,
        synced_hash TEXT,
        board_id INTEGER REFERENCES boards(id) ON DELETE SET NULL,
        board_synced INTEGER,
        audio TEXT NOT NULL DEFAULT '',
        kind_fields TEXT NOT NULL DEFAULT '',
        audio_on_server INTEGER NOT NULL DEFAULT 0
      )''');
    await db.execute('CREATE INDEX quotes_work ON quotes(work_id)');
    await db.execute('CREATE INDEX quotes_noted ON quotes(noted_at)');
    await _createDeletions(db);
    await _createBoards(db);
    await db.execute(
      'CREATE TABLE tags (id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL UNIQUE COLLATE NOCASE)',
    );
    await db.execute('''
      CREATE TABLE quote_tags (
        quote_id INTEGER NOT NULL REFERENCES quotes(id) ON DELETE CASCADE,
        tag_id INTEGER NOT NULL REFERENCES tags(id) ON DELETE CASCADE,
        PRIMARY KEY (quote_id, tag_id)
      )''');
    await _createSearchIndex(db);
    await _createScale(db);
    await _createSyncCursor(db);
  }

  String _now() => _clock().toUtc().toIso8601String();

  // ---- works --------------------------------------------------------------------------------------

  Work _work(Map<String, Object?> r) => Work(
    id: r['id']! as int,
    kind: workKindOf(r['kind']),
    title: r['title']! as String,
    creator: r['creator']! as String,
    year: r['year'] as int?,
    yearCirca: r['year_circa'] == 1,
    monthDay: (r['month_day'] as String?) ?? '',
    monthDayMine: r['month_day_mine'] == 1,
    language: r['language']! as String,
    createdAt: DateTime.parse(r['created_at']! as String),
    updatedAt: DateTime.parse(r['updated_at']! as String),
    serverId: r['server_id'] as int?,
    syncedHash: r['synced_hash'] as String?,
    cover: (r['cover'] as String?) ?? '',
    details: _details(r['details']),
  );

  static WorkDetails _details(Object? raw) {
    if (raw is! String || raw.isEmpty) return const WorkDetails();
    try {
      return WorkDetails.fromJson(jsonDecode(raw));
    } on FormatException {
      return const WorkDetails();
    }
  }

  static Map<String, Object?> _dateRow(WorkDraft d, Work? was) {
    final at = d.dated(was);
    return {'month_day': at.monthDay, 'month_day_mine': at.mine ? 1 : 0};
  }

  String _title(String raw) {
    final t = raw.trim();
    if (t.isEmpty) throw const LibraryException('a work needs a title');
    if (t.length > maxTitle) {
      throw const LibraryException('that title is too long');
    }
    return t;
  }

  @override
  Future<Work> addWork(WorkDraft d) async {
    final now = _now();
    final id = await _ex.insert('works', {
      ..._dateRow(d, null),
      'kind': d.kind.name,
      'title': _title(d.title),
      'creator': d.creator.trim(),
      'year': d.year,
      'year_circa': d.year != null && d.yearCirca ? 1 : 0,
      'language': d.language.trim(),
      'created_at': now,
      'updated_at': now,
    });
    _edited(works: true);
    return (await work(id))!;
  }

  @override
  Future<Work?> work(int id) async {
    final rows = await _ex.query('works', where: 'id = ?', whereArgs: [id]);
    return rows.isEmpty ? null : _work(rows.single);
  }

  @override
  Future<Work> updateWork(int id, WorkDraft d) async {
    final was = await work(id);
    final n = await _ex.update(
      'works',
      {
        ..._dateRow(d, was),
        'kind': d.kind.name,
        'title': _title(d.title),
        'creator': d.creator.trim(),
        'year': d.year,
        'year_circa': d.year != null && d.yearCirca ? 1 : 0,
        'language': d.language.trim(),
        'updated_at': _now(),
      },
      where: 'id = ?',
      whereArgs: [id],
    );
    if (n == 0) throw const LibraryException('no such work');
    _edited(works: true);
    return (await work(id))!;
  }

  @override
  Future<void> deleteWork(int id) async {
    await _txn((tx) async {
      final rows = await tx.query('works', where: 'id = ?', whereArgs: [id]);
      if (rows.isNotEmpty) {
        final w = _work(rows.single);
        final realm = realmOfKind(w.kind);
        if (w.serverId != null) {
          await _note(tx, workRoute(realm), w.serverId!);
        }
        for (final q in await tx.query(
          'quotes',
          columns: ['server_id'],
          where: 'work_id = ? AND server_id IS NOT NULL',
          whereArgs: [id],
        )) {
          await _note(tx, quoteRoute(realm), q['server_id']! as int);
        }
      }
      final tags = await _tagsOf(tx, 'work_id = ?', [id]);
      await tx.delete('works', where: 'id = ?', whereArgs: [id]);
      await _dropUnusedTags(tx, tags);
    });
    _edited(works: true);
  }

  Future<void> _note(DatabaseExecutor tx, String route, int serverId) =>
      tx.insert('deletions', {
        'route': route,
        'server_id': serverId,
        'deleted_at': _now(),
      });

  @override
  Future<void> dropWork(int id) async {
    await _txn((tx) async {
      final tags = await _tagsOf(tx, 'work_id = ?', [id]);
      await tx.delete('works', where: 'id = ?', whereArgs: [id]);
      await _dropUnusedTags(tx, tags);
    });
    _quiet(works: true);
  }

  @override
  Future<void> dropQuote(int id) async {
    await _txn((tx) async {
      final tags = await _tagsOf(tx, 'id = ?', [id]);
      await tx.delete('quotes', where: 'id = ?', whereArgs: [id]);
      await _dropUnusedTags(tx, tags);
    });
    _quiet();
  }

  @override
  Future<List<PendingDeletion>> pendingDeletions() async => [
    for (final r in await _ex.query('deletions', orderBy: 'id'))
      PendingDeletion(
        r['id']! as int,
        r['route']! as String,
        r['server_id']! as int,
      ),
  ];

  @override
  Future<void> clearDeletion(int id) async {
    await _ex.delete('deletions', where: 'id = ?', whereArgs: [id]);
    _quiet();
  }

  @override
  Future<String?> syncCursor(String owner) async {
    final rows = await _ex.query(
      'sync_cursor',
      where: 'owner = ?',
      whereArgs: [owner],
      limit: 1,
    );
    return rows.isEmpty ? null : rows.single['cursor'] as String?;
  }

  @override
  Future<void> setSyncCursor(String owner, String cursor) => _txn((tx) async {
    await tx.delete('sync_cursor');
    await tx.insert('sync_cursor', {'owner': owner, 'cursor': cursor});
  });

  @override
  Future<void> forgetSyncCursor() async {
    await _ex.delete('sync_cursor');
  }

  @override
  Future<void> setQuoteAudioOnServer(int id, bool held) async {
    // only a row whose flag differs is written: the sync calls this for every row it reads that carries a time
    await _ex.rawUpdate(
      'UPDATE quotes SET audio_on_server = ? WHERE id = ? AND audio_on_server != ?',
      [held ? 1 : 0, id, held ? 1 : 0],
    );
  }

  @override
  Future<Set<int>> quotesAudioNotOnServer() async => {
    for (final r in await _ex.rawQuery(
      "SELECT id FROM quotes WHERE server_id IS NOT NULL AND audio != '' AND audio_on_server = 0",
    ))
      r['id']! as int,
  };

  @override
  Future<void> unlinkWork(int id) async {
    await _ex.update(
      'works',
      {'server_id': null, 'synced_hash': null},
      where: 'id = ?',
      whereArgs: [id],
    );
    _quiet(works: true);
  }

  @override
  Future<void> unlinkQuote(int id) async {
    await _ex.update(
      'quotes',
      {'server_id': null, 'synced_hash': null, 'audio_on_server': 0},
      where: 'id = ?',
      whereArgs: [id],
    );
    _quiet();
  }

  /// A LIKE pattern that matches [raw] literally: a `%` or `_` the reader types is the character they mean.
  static String like(String raw) =>
      '%${raw.trim().replaceAll(r'\', r'\\').replaceAll('%', r'\%').replaceAll('_', r'\_')}%';

  @override
  Future<List<Work>> works({WorkKind? kind, String query = ''}) async {
    // from the shared index: the shelf is read once until a work is written, not once per screen and per keystroke
    final all = (await worksIndex()).works;
    final q = query.trim();
    return [
      for (final w in all)
        // the query is read in Dart, not SQL: the series, cast, genres and the rest sit in the work's details
        if ((kind == null || w.kind == kind) &&
            (q.isEmpty || workMatches(w, query)))
          w,
    ];
  }

  @override
  Future<Map<WorkKind, ({int works, int quotes})>> kindCounts() async {
    final works = <WorkKind, int>{};
    final quotes = <WorkKind, int>{};
    for (final r in await _ex.rawQuery(
      'SELECT kind, COUNT(*) AS n FROM works GROUP BY kind',
    )) {
      final k = workKindOf(r['kind']);
      works[k] = (works[k] ?? 0) + (r['n']! as int);
    }
    for (final r in await _ex.rawQuery(
      'SELECT w.kind AS kind, COUNT(*) AS n FROM quotes q JOIN works w ON w.id = q.work_id GROUP BY w.kind',
    )) {
      final k = workKindOf(r['kind']);
      quotes[k] = (quotes[k] ?? 0) + (r['n']! as int);
    }
    return {
      for (final k in {...works.keys, ...quotes.keys})
        k: (works: works[k] ?? 0, quotes: quotes[k] ?? 0),
    };
  }

  // ---- quotes -------------------------------------------------------------------------------------

  static const _quoteSelect = '''
    SELECT q.*, COALESCE((SELECT group_concat(t.name, char(31)) FROM quote_tags qt JOIN tags t ON t.id = qt.tag_id WHERE qt.quote_id = q.id), '') AS tag_list
    FROM quotes q
  ''';

  Quote _quote(Map<String, Object?> r) {
    final tagList = r['tag_list']! as String;
    final tags = tagList.isEmpty
        ? <String>[]
        : (tagList.split('\x1f')..sort(naturalCompare));
    return Quote(
      id: r['id']! as int,
      workId: r['work_id'] as int?,
      text: r['text']! as String,
      translation: r['translation']! as String,
      language: r['language']! as String,
      speaker: r['speaker']! as String,
      chapter: r['chapter']! as String,
      location: r['location']! as String,
      note: r['note']! as String,
      color: r['color']! as String,
      favorite: (r['favorite']! as int) != 0,
      notedAt: DateTime.parse(r['noted_at']! as String),
      source: r['source']! as String,
      createdAt: DateTime.parse(r['created_at']! as String),
      updatedAt: DateTime.parse(r['updated_at']! as String),
      tags: tags,
      serverId: r['server_id'] as int?,
      syncedHash: r['synced_hash'] as String?,
      boardId: r['board_id'] as int?,
      audio: QuoteAudio.decode(r['audio']),
      kindFields: KindFields.decode(r['kind_fields']),
    );
  }

  String _text(String raw) {
    final t = raw.trim();
    if (t.isEmpty) throw const LibraryException('a quote needs its words');
    if (t.length > maxText) {
      throw const LibraryException('that is too long to be a quote');
    }
    return t;
  }

  List<String> _cleanTags(List<String> raw) {
    final seen = <String>{};
    final out = <String>[];
    for (final t in raw) {
      final name = t.trim();
      if (name.isEmpty || name.length > 80) continue;
      if (seen.add(name.toLowerCase())) out.add(name);
    }
    return out;
  }

  Map<String, Object?> _quoteRow(QuoteDraft d) => {
    'work_id': d.workId,
    'text': _text(d.text),
    'translation': d.translation.trim(),
    'language': d.language.trim(),
    'speaker': d.speaker.trim(),
    'chapter': d.chapter.trim(),
    'location': d.location.trim(),
    'note': d.note.trim(),
    'color': quoteColors.contains(d.color) ? d.color : 'yellow',
    'favorite': d.favorite ? 1 : 0,
    'noted_at': (d.notedAt ?? _clock()).toUtc().toIso8601String(),
    'source': d.source.trim().isEmpty ? 'manual' : d.source.trim(),
    // a quote from a work is never on a board
    'board_id': d.workId == null ? d.boardId : null,
    // A draft with no audio leaves the column as it is (ADR-0057): a screen that does not know about audio time
    // must not clear it.
    if (d.audio != null) 'audio': QuoteAudio.encode(d.audio),
    // the same rule for the kind fields: a draft that does not carry them leaves them
    if (d.kindFields != null) 'kind_fields': KindFields.encode(d.kindFields),
  };

  Future<void> _writeTags(
    DatabaseExecutor tx,
    int quoteId,
    List<String> tags,
  ) async {
    await tx.delete('quote_tags', where: 'quote_id = ?', whereArgs: [quoteId]);
    for (final name in _cleanTags(tags)) {
      await tx.rawInsert('INSERT OR IGNORE INTO tags (name) VALUES (?)', [
        name,
      ]);
      final id = Sqflite.firstIntValue(
        await tx.rawQuery('SELECT id FROM tags WHERE name = ? COLLATE NOCASE', [
          name,
        ]),
      )!;
      await tx.insert('quote_tags', {'quote_id': quoteId, 'tag_id': id});
    }
  }

  /// The tags the quotes matching [where] wear, read before they change: the only tags a change to them can leave
  /// unused.
  Future<List<int>> _tagsOf(
    DatabaseExecutor tx,
    String where,
    List<Object?> args,
  ) async => [
    for (final r in await tx.rawQuery(
      'SELECT DISTINCT tag_id FROM quote_tags WHERE quote_id IN (SELECT id FROM quotes WHERE $where)',
      args,
    ))
      r['tag_id']! as int,
  ];

  /// Drops those of [ids] that no quote wears any more: a tag nothing uses is gone. Only these are looked at, by the
  /// index on quote_tags(tag_id), instead of every tag against every quote on each delete.
  Future<void> _dropUnusedTags(DatabaseExecutor tx, List<int> ids) async {
    for (var i = 0; i < ids.length; i += 500) {
      final some = ids.sublist(i, i + 500 > ids.length ? ids.length : i + 500);
      await tx.rawDelete(
        'DELETE FROM tags WHERE id IN (${List.filled(some.length, '?').join(',')}) '
        'AND NOT EXISTS (SELECT 1 FROM quote_tags qt WHERE qt.tag_id = tags.id)',
        some,
      );
    }
  }

  Future<void> _checkWork(DatabaseExecutor tx, int? workId) async {
    if (workId == null) return;
    final n = Sqflite.firstIntValue(
      await tx.rawQuery('SELECT COUNT(*) FROM works WHERE id = ?', [workId]),
    );
    if (n == 0) throw const LibraryException('no such work');
  }

  @override
  Future<Quote> addQuote(QuoteDraft d) async {
    final now = _now();
    final row = _quoteRow(d);
    final id = await _txn((tx) async {
      await _checkWork(tx, d.workId);
      final id = await tx.insert('quotes', {
        ...row,
        'created_at': now,
        'updated_at': now,
      });
      await _writeTags(tx, id, d.tags);
      return id;
    });
    _edited();
    return (await quote(id))!;
  }

  @override
  Future<Quote?> quote(int id) async {
    final rows = await _ex.rawQuery('$_quoteSelect WHERE q.id = ?', [id]);
    return rows.isEmpty ? null : _quote(rows.single);
  }

  @override
  Future<Quote> updateQuote(int id, QuoteDraft d) async {
    final row = _quoteRow(d);
    await _txn((tx) async {
      await _checkWork(tx, d.workId);
      final n = await tx.update(
        'quotes',
        {...row, 'updated_at': _now()},
        where: 'id = ?',
        whereArgs: [id],
      );
      if (n == 0) throw const LibraryException('no such quote');
      final before = await _tagsOf(tx, 'id = ?', [id]);
      await _writeTags(tx, id, d.tags);
      await _dropUnusedTags(tx, before);
    });
    _edited();
    return (await quote(id))!;
  }

  @override
  Future<void> deleteQuote(int id) async {
    await _txn((tx) async {
      final rows = await tx.rawQuery(
        'SELECT q.server_id AS sid, w.kind AS kind FROM quotes q LEFT JOIN works w ON w.id = q.work_id WHERE q.id = ?',
        [id],
      );
      if (rows.isNotEmpty && rows.single['sid'] != null) {
        final kind = rows.single['kind'];
        final realm = kind == null
            ? Realm.loose
            : realmOfKind(workKindOf(kind));
        await _note(tx, quoteRoute(realm), rows.single['sid']! as int);
      }
      final tags = await _tagsOf(tx, 'id = ?', [id]);
      await tx.delete('quotes', where: 'id = ?', whereArgs: [id]);
      await _dropUnusedTags(tx, tags);
    });
    _edited();
  }

  @override
  Future<bool> undeleteQuote(Quote gone) async {
    final sid = gone.serverId;
    if (sid == null) {
      // it comes back under its own id: a move still waiting for the server names it by that (ADR-0165)
      if (await quote(gone.id) != null) {
        await addQuote(gone.toDraft());
        return true;
      }
      await _txn((tx) => _reinstate(tx, gone));
      _edited();
      return true;
    }
    final w = gone.workId == null ? null : await work(gone.workId!);
    final route = quoteRoute(w == null ? Realm.loose : realmOfKind(w.kind));
    final pending = await _ex.query(
      'deletions',
      where: 'route = ? AND server_id = ?',
      whereArgs: [route, sid],
    );
    if (pending.isEmpty) {
      await addQuote(gone.toDraft());
      return false;
    }
    await _txn((tx) async {
      await tx.delete(
        'deletions',
        where: 'route = ? AND server_id = ?',
        whereArgs: [route, sid],
      );
      await _reinstate(tx, gone, serverId: sid, syncedHash: gone.syncedHash);
    });
    _edited();
    return true;
  }

  /// Puts a deleted quote back as it was, under the id it had.
  Future<void> _reinstate(
    DatabaseExecutor tx,
    Quote gone, {
    int? serverId,
    String? syncedHash,
  }) async {
    await _checkWork(tx, gone.workId);
    await tx.insert('quotes', {
      ..._quoteRow(gone.toDraft()),
      'id': gone.id,
      'server_id': serverId,
      'synced_hash': syncedHash,
      'created_at': gone.createdAt.toUtc().toIso8601String(),
      'updated_at': _now(),
    });
    await _writeTags(tx, gone.id, gone.tags);
  }

  @override
  Future<void> setFavorite(int id, bool favorite) async {
    await _ex.update(
      'quotes',
      {'favorite': favorite ? 1 : 0, 'updated_at': _now()},
      where: 'id = ?',
      whereArgs: [id],
    );
    _edited();
  }

  /// The WHERE of [quotes] and [countQuotes], its arguments, and the index matches to rank by.
  ({List<String> where, List<Object?> args, List<String> ranked}) _narrow({
    int? workId,
    String query = '',
    bool favouritesOnly = false,
    String? tag,
    int? boardId,
    bool unfiled = false,
    bool standalone = false,
    DateTime? onThisDay,
  }) {
    final where = <String>[];
    final args = <Object?>[];
    if (workId != null) {
      where.add('q.work_id = ?');
      args.add(workId);
    }
    if (standalone) where.add('q.work_id IS NULL');
    if (favouritesOnly) where.add('q.favorite = 1');
    if (boardId != null) {
      where.add('q.board_id = ?');
      args.add(boardId);
    }
    if (unfiled) where.add('q.board_id IS NULL');
    if (onThisDay != null) {
      // noted on this month and day, in an earlier year, both read in the phone's own time zone (as toLocal is)
      final d = onThisDay.toLocal();
      String two(int n) => n.toString().padLeft(2, '0');
      where.add(
        "strftime('%m-%d', q.noted_at, 'localtime') = ? AND CAST(strftime('%Y', q.noted_at, 'localtime') AS INTEGER) <> ?",
      );
      args.addAll(['${two(d.month)}-${two(d.day)}', d.year]);
    }
    if (tag != null && tag.trim().isNotEmpty) {
      where.add(
        'q.id IN (SELECT qt.quote_id FROM quote_tags qt JOIN tags t ON t.id = qt.tag_id WHERE t.name = ? COLLATE NOCASE)',
      );
      args.add(tag.trim());
    }
    // every word (or quoted phrase) must be found, each in any one of the quote's fields
    final ranked = <String>[];
    for (final term in searchTerms(query)) {
      final p = like(term.text);
      if (_indexed && term.text.runes.length >= 3) {
        // from the index: a piece of a word, in the quote's own words, or in its work's title or maker
        final m = '"${term.text.replaceAll('"', '""')}"';
        where.add(
          r"""(q.id IN (SELECT rowid FROM quotes_fts WHERE quotes_fts MATCH ?)
            OR q.work_id IN (SELECT rowid FROM works_fts WHERE works_fts MATCH ?)
            OR q.id IN (SELECT qt.quote_id FROM quote_tags qt JOIN tags t ON t.id = qt.tag_id WHERE t.name LIKE ? ESCAPE '\'))""",
        );
        args.addAll([m, m, p]);
        ranked.add(m);
        continue;
      }
      where.add(
        r"""(q.text LIKE ? ESCAPE '\' OR q.translation LIKE ? ESCAPE '\' OR q.note LIKE ? ESCAPE '\' OR q.speaker LIKE ? ESCAPE '\'
          OR q.work_id IN (SELECT w.id FROM works w WHERE w.title LIKE ? ESCAPE '\' OR w.creator LIKE ? ESCAPE '\')
          OR q.id IN (SELECT qt.quote_id FROM quote_tags qt JOIN tags t ON t.id = qt.tag_id WHERE t.name LIKE ? ESCAPE '\'))""",
      );
      args.addAll([p, p, p, p, p, p, p]);
    }
    return (where: where, args: args, ranked: ranked);
  }

  @override
  Future<List<Quote>> quotes({
    int? workId,
    String query = '',
    bool favouritesOnly = false,
    String? tag,
    int? boardId,
    bool unfiled = false,
    bool standalone = false,
    DateTime? onThisDay,
    int? limit,
    int offset = 0,
  }) async {
    final n = _narrow(
      workId: workId,
      query: query,
      favouritesOnly: favouritesOnly,
      tag: tag,
      boardId: boardId,
      unfiled: unfiled,
      standalone: standalone,
      onThisDay: onThisDay,
    );
    final ranked = n.ranked;
    // best match first when the words came from the index: bm25 over the quote's own words (lower is better), the
    // quotes found only through their work or tag after those, and date order within a tie. No words, date order.
    const rank =
        '(SELECT bm25(quotes_fts) FROM quotes_fts WHERE quotes_fts MATCH ? AND rowid = q.id)';
    final order = ranked.isEmpty
        ? 'q.noted_at DESC, q.id DESC'
        : '($rank IS NULL), $rank, q.noted_at DESC, q.id DESC';
    final match = ranked.join(' ');
    final rows = await _ex.rawQuery(
      // LIMIT -1 is SQLite's "no limit": with none given, every matching quote comes back
      '$_quoteSelect ${n.where.isEmpty ? '' : 'WHERE ${n.where.join(' AND ')}'} ORDER BY $order LIMIT ? OFFSET ?',
      [
        ...n.args,
        if (ranked.isNotEmpty) ...[match, match],
        limit ?? -1,
        offset,
      ],
    );
    return [for (final r in rows) _quote(r)];
  }

  @override
  Future<int> countQuotes({
    int? workId,
    String query = '',
    bool favouritesOnly = false,
    String? tag,
    int? boardId,
    bool unfiled = false,
    bool standalone = false,
    DateTime? onThisDay,
  }) async {
    final n = _narrow(
      workId: workId,
      query: query,
      favouritesOnly: favouritesOnly,
      tag: tag,
      boardId: boardId,
      unfiled: unfiled,
      standalone: standalone,
      onThisDay: onThisDay,
    );
    return Sqflite.firstIntValue(
          await _ex.rawQuery(
            'SELECT COUNT(*) FROM quotes q ${n.where.isEmpty ? '' : 'WHERE ${n.where.join(' AND ')}'}',
            n.args,
          ),
        ) ??
        0;
  }

  @override
  Future<List<Quote>> quotesByServerId(int serverId) async => [
    for (final r in await _ex.rawQuery(
      '$_quoteSelect WHERE q.server_id = ? ORDER BY q.id',
      [serverId],
    ))
      _quote(r),
  ];

  @override
  Future<List<String>> speakers({int? workId}) async => [
    for (final r in await _ex.rawQuery(
      "SELECT speaker FROM quotes WHERE speaker <> ''${workId == null ? '' : ' AND work_id = ?'} "
      'GROUP BY speaker ORDER BY MAX(noted_at) DESC, MAX(id) DESC',
      [?workId],
    ))
      r['speaker']! as String,
  ];

  @override
  Future<List<String>> quoteLanguages() async => [
    for (final r in await _ex.rawQuery(
      "SELECT DISTINCT language FROM quotes WHERE language <> '' ORDER BY language",
    ))
      r['language']! as String,
  ];

  @override
  Future<Map<String, int>> tagCounts() async => {
    for (final r in await _ex.rawQuery(
      'SELECT t.name AS name, COUNT(*) AS n FROM quote_tags qt JOIN tags t ON t.id = qt.tag_id GROUP BY t.id ORDER BY t.name COLLATE NOCASE',
    ))
      r['name']! as String: r['n']! as int,
  };

  @override
  Future<SearchVocabularyIndex> typoVocabulary(
    List<SearchTerm> terms, {
    bool includeQuotes = true,
  }) async {
    if (!_worded) {
      // no word index on this SQLite: every word, from the rows (slow on a big library, and the old way)
      return SearchVocabularyIndex.fromLibrary(
        (await worksIndex()).works,
        includeQuotes ? await quotes() : const <Quote>[],
      );
    }
    // Only the words that could matter: a word that holds what was typed (which leaves it alone), or one near
    // enough in length that holds a piece of it. A word within k edits keeps at least one of k + 1 pieces whole
    // (each edit can break only one), so this loses no word the correction could choose.
    final any = <String>[];
    final args = <Object?>[];
    for (var i = 0; i < terms.length; i++) {
      final t = terms[i];
      if (t.phrase) continue;
      final runes = t.text.runes.toList();
      final k = editBudget(runes.length);
      if (k == 0) continue;
      final pieces = <String>[];
      for (var p = 0; p <= k; p++) {
        final from = runes.length * p ~/ (k + 1);
        final to = runes.length * (p + 1) ~/ (k + 1);
        if (to > from) {
          pieces.add(String.fromCharCodes(runes.sublist(from, to)));
        }
      }
      // the last word may be half typed: measured against the start of a longer word, so no upper bound
      final last = i == terms.length - 1;
      any.add(
        '(instr(term, ?) > 0 OR (length(term) >= ?${last ? '' : ' AND length(term) <= ?'} '
        'AND (${[for (final _ in pieces) 'instr(term, ?) > 0'].join(' OR ')})))',
      );
      args.addAll([
        t.text,
        runes.length - k,
        if (!last) runes.length + k,
        ...pieces,
      ]);
    }
    final df = <String, int>{};
    if (any.isEmpty) return SearchVocabularyIndex(df);
    final near = any.join(' OR ');
    final rows = await _ex.rawQuery(
      'SELECT term, SUM(doc) AS doc FROM ('
      'SELECT term, doc FROM work_vocab WHERE $near'
      '${includeQuotes ? ' UNION ALL SELECT term, doc FROM quote_vocab WHERE $near' : ''}'
      ') GROUP BY term',
      [...args, if (includeQuotes) ...args],
    );
    for (final r in rows) {
      df[r['term']! as String] = (r['doc']! as num).toInt();
    }
    if (includeQuotes) {
      // a quote's tags are its words too; the tags table is small, so it is read whole
      for (final MapEntry(key: name, value: n) in (await tagCounts()).entries) {
        for (final w in vocabularyWords(name)) {
          df[w] = (df[w] ?? 0) + n;
        }
      }
    }
    return SearchVocabularyIndex(df);
  }

  @override
  Future<List<String>> tags() async {
    final rows = await _ex.rawQuery('SELECT name FROM tags');
    // in the order a reader counts, "tag 2" before "tag 10": SQLite's own order is letter by letter
    return [for (final r in rows) r['name']! as String]..sort(naturalCompare);
  }

  @override
  Future<Map<int, int>> quoteCounts() async => {
    for (final r in await _ex.rawQuery(
      'SELECT work_id, COUNT(*) AS n FROM quotes WHERE work_id IS NOT NULL GROUP BY work_id',
    ))
      r['work_id'] as int: r['n'] as int,
  };

  @override
  Future<Map<int, ({bool cover, bool details})>> worksLackingMetadata() async {
    // Details are only ever stored as '' or as a whole record's JSON (setWorkDetails, setWorkRating, a restore), and
    // a record with nothing in it holds no text and no list: its JSON is a few hundred characters of keys. So only a
    // short one can be empty, and only those are read; a long one has something in it.
    final rows = await _ex.rawQuery(
      "SELECT id, cover, CASE WHEN length(details) < $_emptyDetailsLength THEN details END AS details "
      "FROM works WHERE cover = '' OR length(details) < $_emptyDetailsLength",
    );
    final out = <int, ({bool cover, bool details})>{};
    for (final r in rows) {
      final raw = r['details'];
      final cover = (r['cover'] as String? ?? '').isEmpty;
      final details = raw is String && _details(raw).hasNoRecord;
      if (cover || details) {
        out[r['id']! as int] = (cover: cover, details: details);
      }
    }
    return out;
  }

  /// Longer than any details record with nothing in it can be written (see [worksLackingMetadata]).
  static const _emptyDetailsLength = 600;

  @override
  Future<LibraryCounts> counts() async {
    // one trip to the database, not four
    final r = (await _ex.rawQuery(
      'SELECT (SELECT COUNT(*) FROM works) AS works, (SELECT COUNT(*) FROM quotes) AS quotes, '
      '(SELECT COUNT(*) FROM quotes WHERE favorite = 1) AS favourites, (SELECT COUNT(*) FROM tags) AS tags',
    )).single;
    return LibraryCounts(
      works: r['works']! as int,
      quotes: r['quotes']! as int,
      favourites: r['favourites']! as int,
      tags: r['tags']! as int,
    );
  }

  @override
  Future<List<Work>> unsyncedWorks() async {
    final rows = await _ex.query(
      'works',
      where: 'server_id IS NULL',
      orderBy: 'id',
    );
    return [for (final r in rows) _work(r)];
  }

  @override
  Future<List<Quote>> unsyncedQuotes() async {
    final rows = await _ex.rawQuery(
      '$_quoteSelect WHERE q.server_id IS NULL ORDER BY q.id',
    );
    return [for (final r in rows) _quote(r)];
  }

  @override
  Future<void> setWorkServerId(int id, int serverId) async {
    await _ex.update(
      'works',
      {'server_id': serverId},
      where: 'id = ?',
      whereArgs: [id],
    );
    _quiet(works: true);
  }

  @override
  Future<void> setQuoteServerId(int id, int serverId) async {
    await _ex.update(
      'quotes',
      {'server_id': serverId},
      where: 'id = ?',
      whereArgs: [id],
    );
    _quiet();
  }

  @override
  Future<List<Board>> boards() async => [
    for (final r in await _ex.rawQuery(
      // one pass over the board index for every board's count, not a count run once per board
      'SELECT b.id, b.name, b.color, b.server_id, b.synced_hash, b.server_row, COALESCE(c.n, 0) AS n FROM boards b '
      'LEFT JOIN (SELECT board_id, COUNT(*) AS n FROM quotes WHERE board_id IS NOT NULL GROUP BY board_id) c '
      'ON c.board_id = b.id ORDER BY b.name COLLATE NOCASE',
    ))
      Board(
        id: r['id']! as int,
        name: r['name']! as String,
        color: r['color']! as String,
        quotes: r['n']! as int,
        serverId: r['server_id'] as int?,
        syncedHash: r['synced_hash'] as String?,
        serverRow: _row(r['server_row']),
      ),
  ];

  static Map<String, Object?> _row(Object? raw) {
    if (raw is String && raw.isNotEmpty) {
      try {
        final d = jsonDecode(raw);
        if (d is Map) return Map<String, Object?>.from(d);
      } on FormatException {
        // an unreadable row is the same as none: the next sync writes it again
      }
    }
    return const {};
  }

  @override
  Future<void> linkBoard(int id, int serverId, String hash, Map row) async {
    await _ex.update(
      'boards',
      {
        'server_id': serverId,
        'synced_hash': hash,
        'server_row': jsonEncode(row),
      },
      where: 'id = ?',
      whereArgs: [id],
    );
    _quiet();
  }

  @override
  Future<Board> adoptBoard(
    String name,
    String color,
    int serverId,
    String hash,
    Map row,
  ) async {
    final c = quoteColors.contains(color) ? color : '';
    final id = await _ex.insert('boards', {
      'name': name,
      'color': c,
      'created_at': _now(),
      'server_id': serverId,
      'synced_hash': hash,
      'server_row': jsonEncode(row),
    });
    _quiet();
    return Board(
      id: id,
      name: name,
      color: c,
      serverId: serverId,
      syncedHash: hash,
      serverRow: Map<String, Object?>.from(row),
    );
  }

  @override
  Future<void> applyBoard(
    int id,
    String name,
    String color,
    String hash,
    Map row,
  ) async {
    await _ex.update(
      'boards',
      {
        'name': name,
        'color': quoteColors.contains(color) ? color : '',
        'synced_hash': hash,
        'server_row': jsonEncode(row),
      },
      where: 'id = ?',
      whereArgs: [id],
    );
    _quiet();
  }

  @override
  Future<void> dropBoard(int id) async {
    await _ex.delete('boards', where: 'id = ?', whereArgs: [id]);
    _quiet();
  }

  @override
  Future<void> unlinkBoard(int id) async {
    await _ex.update(
      'boards',
      {'server_id': null, 'synced_hash': null, 'server_row': ''},
      where: 'id = ?',
      whereArgs: [id],
    );
    _quiet();
  }

  @override
  Future<List<Filing>> filings() async => [
    for (final r in await _ex.rawQuery(
      'SELECT q.id, q.server_id, q.board_id, q.board_synced, b.server_id AS bsid '
      'FROM quotes q LEFT JOIN boards b ON b.id = q.board_id '
      'WHERE q.work_id IS NULL AND q.server_id IS NOT NULL',
    ))
      Filing(
        quoteId: r['id']! as int,
        quoteServerId: r['server_id']! as int,
        boardId: r['board_id'] as int?,
        boardServerId: r['bsid'] as int?,
        agreed: r['board_synced'] as int?,
      ),
  ];

  @override
  Future<void> setQuoteBoard(int quoteId, int? boardId) async {
    await _ex.update(
      'quotes',
      {'board_id': boardId},
      where: 'id = ?',
      whereArgs: [quoteId],
    );
    _quiet();
  }

  @override
  Future<void> markQuoteFiled(int quoteId, int? serverBoard) async {
    await _ex.update(
      'quotes',
      {'board_synced': serverBoard},
      where: 'id = ?',
      whereArgs: [quoteId],
    );
    _quiet();
  }

  String _boardName(String raw) {
    final n = raw.trim();
    if (n.isEmpty) throw const LibraryException('a board needs a name');
    if (n.length > 80) throw const LibraryException('that name is too long');
    return n;
  }

  @override
  Future<Board> addBoard(String name, {String color = ''}) async {
    final n = _boardName(name);
    try {
      final id = await _ex.insert('boards', {
        'name': n,
        'color': quoteColors.contains(color) ? color : '',
        'created_at': _now(),
      });
      _edited();
      return Board(
        id: id,
        name: n,
        color: quoteColors.contains(color) ? color : '',
      );
    } on DatabaseException {
      throw const LibraryException('a board with that name already exists');
    }
  }

  @override
  Future<void> renameBoard(int id, String name) async {
    try {
      final n = await _ex.update(
        'boards',
        {'name': _boardName(name)},
        where: 'id = ?',
        whereArgs: [id],
      );
      if (n == 0) throw const LibraryException('no such board');
      _edited();
    } on DatabaseException {
      throw const LibraryException('a board with that name already exists');
    }
  }

  @override
  Future<void> recolourBoard(int id, String color) async {
    await _ex.update(
      'boards',
      {'color': quoteColors.contains(color) ? color : ''},
      where: 'id = ?',
      whereArgs: [id],
    );
    _edited();
  }

  @override
  Future<void> deleteBoard(int id) async {
    await _txn((tx) async {
      final r = await tx.query(
        'boards',
        columns: ['server_id'],
        where: 'id = ?',
        whereArgs: [id],
      );
      final sid = r.isEmpty ? null : r.first['server_id'] as int?;
      if (sid != null) await _note(tx, '/boards', sid);
      await tx.delete('boards', where: 'id = ?', whereArgs: [id]);
    });
    _edited();
  }

  @override
  Future<void> setWorkDetails(int id, WorkDetails details) async {
    // a server without ratings never carries the phone's own, so the ones kept stay (see WorkDetails.mergedOver)
    final next = details.mergedOver(await _storedDetails(id));
    await _ex.update(
      'works',
      {'details': next.isEmpty ? '' : jsonEncode(next.toJson())},
      where: 'id = ?',
      whereArgs: [id],
    );
    _quiet(works: true);
  }

  Future<WorkDetails> _storedDetails(int id) async {
    final rows = await _ex.query(
      'works',
      columns: ['details'],
      where: 'id = ?',
      whereArgs: [id],
    );
    return rows.isEmpty ? const WorkDetails() : _details(rows.first['details']);
  }

  @override
  Future<void> setWorkRating(int id, int halves) =>
      _setRating(id, book: halves.clamp(0, 10));

  @override
  Future<void> setWorkAudioRating(int id, int halves) =>
      _setRating(id, audio: halves.clamp(0, 10));

  Future<void> _setRating(int id, {int? book, int? audio}) async {
    final rows = await _ex.query(
      'works',
      columns: ['details'],
      where: 'id = ?',
      whereArgs: [id],
    );
    if (rows.isEmpty) return;
    final next = _details(rows.first['details'])
        .copyWith(rating: book, audioRating: audio);
    await _ex.update(
      'works',
      {'details': next.isEmpty ? '' : jsonEncode(next.toJson())},
      where: 'id = ?',
      whereArgs: [id],
    );
    _edited(works: true);
  }

  @override
  Future<void> setWorkCover(int id, String name) async {
    await _ex.update(
      'works',
      {'cover': name},
      where: 'id = ?',
      whereArgs: [id],
    );
    _worksGen++;
    // inside a bulk the screens are told once at its end
    final b = _bulk;
    if (b != null) {
      b.wrote = true;
      return;
    }
    // Many covers can arrive in a row (a mirror fetching a library's): the screens are told once, shortly after the
    // last. A debounce, not a retry. A cover is not the reader's edit, so only [updates] fires: the automatic sync
    // has nothing to send for it.
    _coverChanged?.cancel();
    _coverChanged = Timer(const Duration(milliseconds: 400), () {
      _coverChanged = null;
      if (!_updates.isClosed) _updates.add(null);
    });
  }

  Timer? _coverChanged;

  @override
  Future<void> markWorkSynced(int id, String hash) async {
    await _ex.update(
      'works',
      {'synced_hash': hash},
      where: 'id = ?',
      whereArgs: [id],
    );
    _quiet(works: true);
  }

  @override
  Future<void> setQuoteAudio(int id, QuoteAudio audio) async {
    await _ex.update(
      'quotes',
      {'audio': QuoteAudio.encode(audio)},
      where: 'id = ?',
      whereArgs: [id],
    );
    // no change announced: the sync calls this, and an announcement would start another run
    _quiet();
  }

  @override
  Future<void> markQuoteSynced(int id, String hash) async {
    await _ex.update(
      'quotes',
      {'synced_hash': hash},
      where: 'id = ?',
      whereArgs: [id],
    );
    _quiet();
  }

  @override
  Future<Work> adoptWork(WorkDraft d, int serverId, String hash) async {
    final now = _now();
    final id = await _ex.insert('works', {
      ..._dateRow(d, null),
      'kind': d.kind.name,
      'title': _title(d.title),
      'creator': d.creator.trim(),
      'year': d.year,
      'year_circa': d.year != null && d.yearCirca ? 1 : 0,
      'language': d.language.trim(),
      'created_at': now,
      'updated_at': now,
      'server_id': serverId,
      'synced_hash': hash,
    });
    _quiet(works: true);
    return (await work(id))!;
  }

  @override
  Future<Quote> adoptQuote(QuoteDraft d, int serverId, String hash) async {
    final now = _now();
    final row = _quoteRow(d);
    final id = await _txn((tx) async {
      await _checkWork(tx, d.workId);
      final id = await tx.insert('quotes', {
        ...row,
        'created_at': now,
        'updated_at': now,
        'server_id': serverId,
        'synced_hash': hash,
      });
      await _writeTags(tx, id, d.tags);
      return id;
    });
    _quiet();
    return (await quote(id))!;
  }

  // ---- everything, for backup and export -------------------------------------------------------------

  @override
  Future<Map<String, Object?>> exportAll() async {
    final ws = await works();
    final qs = await quotes();
    return {
      'version': schemaVersion,
      'works': [for (final w in ws) w.toJson()],
      'boards': [for (final b in await boards()) b.toJson()],
      'quotes': [for (final q in qs.reversed) q.toJson()],
    };
  }

  /// Throws [LibraryException] unless [data] is a library [replaceAll] could write. Nothing is changed.
  static void validate(Map<String, Object?> data) {
    final works = data['works'];
    final quotes = data['quotes'];
    if (works is! List || quotes is! List) {
      throw const LibraryException('not a library');
    }
    final version = data['version'];
    if (version is! int || version > schemaVersion) {
      throw const LibraryException('a library from a newer version of the app');
    }
    final workIds = <int>{};
    for (final w in works) {
      if (w is! Map ||
          w['id'] is! int ||
          w['title'] is! String ||
          (w['title'] as String).trim().isEmpty) {
        throw const LibraryException('a work in the file is damaged');
      }
      workIds.add(w['id'] as int);
    }
    for (final q in quotes) {
      if (q is! Map ||
          q['id'] is! int ||
          q['text'] is! String ||
          (q['text'] as String).trim().isEmpty) {
        throw const LibraryException('a quote in the file is damaged');
      }
      final wid = q['work_id'];
      if (wid != null && (wid is! int || !workIds.contains(wid))) {
        throw const LibraryException(
          'a quote points at a work that is not in the file',
        );
      }
    }
  }

  @override
  Future<void> replaceAll(Map<String, Object?> data) async {
    // Validate every row before anything is cleared, so a damaged file changes nothing.
    validate(data);
    final works = data['works']! as List;
    final quotes = data['quotes']! as List;
    await _txn((tx) async {
      // the server's rows in the file are the file's, not where the sync stopped: the next sync reads them all again
      await tx.delete('sync_cursor');
      await tx.delete('quote_tags');
      await tx.delete('quotes');
      await tx.delete('works');
      await tx.delete('boards');
      await tx.delete('tags');
      final boardIds = <int>{};
      for (final b
          in data['boards'] is List ? data['boards']! as List : const []) {
        if (b is! Map || b['id'] is! int || b['name'] is! String) continue;
        if ((b['name'] as String).trim().isEmpty) continue;
        try {
          await tx.insert('boards', {
            'id': b['id'],
            'name': (b['name'] as String).trim(),
            'color': quoteColors.contains(b['color']) ? b['color'] : '',
            'created_at': _now(),
          });
          boardIds.add(b['id'] as int);
        } on DatabaseException {
          // a second board of the same name in the file is left out
        }
      }
      // The rows go in as one batch: one trip to the database for the lot instead of one per row, which at fifty
      // thousand quotes is the difference between a restore of seconds and one of minutes.
      final rows = tx.batch();
      for (final w in works) {
        final m = w as Map;
        rows.insert('works', {
          'id': m['id'],
          'kind': workKindOf(m['kind']).name,
          'title': (m['title'] as String).trim(),
          'creator': _str(m['creator']),
          'year': m['year'] is int ? m['year'] : null,
          'year_circa': m['year'] is int && m['year_circa'] == true ? 1 : 0,
          'month_day':
              m['year'] is int &&
                  PartialDate.isMonthDay(_str(m['month_day']), m['year'] as int)
              ? _str(m['month_day'])
              : '',
          'month_day_mine': m['month_day_mine'] == true ? 1 : 0,
          'language': _str(m['language']),
          'created_at': _time(m['created_at']),
          'updated_at': _time(m['updated_at']),
          'server_id': m['server_id'] is int ? m['server_id'] : null,
          'synced_hash': m['synced_hash'] is String ? m['synced_hash'] : null,
          'cover': m['cover'] is String ? m['cover'] : '',
          'details': m['details'] is Map
              ? jsonEncode(WorkDetails.fromJson(m['details']).toJson())
              : '',
        });
      }
      final tagged = <(int, List<String>)>[];
      for (final q in quotes) {
        final m = q as Map;
        rows.insert('quotes', {
          'id': m['id'],
          'work_id': m['work_id'],
          'text': (m['text'] as String).trim(),
          'translation': _str(m['translation']),
          'language': _str(m['language']),
          'speaker': _str(m['speaker']),
          'chapter': _str(m['chapter']),
          'location': _str(m['location']),
          'note': _str(m['note']),
          'color': quoteColors.contains(m['color']) ? m['color'] : 'yellow',
          'favorite': m['favorite'] == true ? 1 : 0,
          'noted_at': _time(m['noted_at']),
          'source': _str(m['source']).isEmpty ? 'manual' : _str(m['source']),
          'created_at': _time(m['created_at']),
          'updated_at': _time(m['updated_at']),
          'server_id': m['server_id'] is int ? m['server_id'] : null,
          'synced_hash': m['synced_hash'] is String ? m['synced_hash'] : null,
          'board_id': m['work_id'] == null && boardIds.contains(m['board_id'])
              ? m['board_id']
              : null,
          'audio': QuoteAudio.encode(QuoteAudio.fromJson(m['audio'])),
          'kind_fields': m['kind_fields'] is Map
              ? KindFields.encode(
                  KindFields.fromServer(m['kind_fields'] as Map),
                )
              : '',
        });
        final tags = m['tags'];
        final clean = _cleanTags(
          tags is List
              ? [
                  for (final t in tags)
                    if (t is String) t,
                ]
              : const [],
        );
        if (clean.isNotEmpty) tagged.add((m['id'] as int, clean));
        // the same tag names, made once each
        for (final t in clean) {
          rows.rawInsert('INSERT OR IGNORE INTO tags (name) VALUES (?)', [t]);
        }
      }
      await rows.commit(noResult: true);
      if (tagged.isEmpty) return;
      // tag names are unique in SQLite's NOCASE, which folds A-Z only: the ids are looked up the same way
      final ids = <String, int>{
        for (final r in await tx.rawQuery('SELECT id, name FROM tags'))
          _nocase(r['name']! as String): r['id']! as int,
      };
      final links = tx.batch();
      for (final (quote, tags) in tagged) {
        for (final t in tags) {
          links.rawInsert(
            'INSERT OR IGNORE INTO quote_tags (quote_id, tag_id) VALUES (?, ?)',
            [quote, ids[_nocase(t)]],
          );
        }
      }
      await links.commit(noResult: true);
    });
    _quiet(works: true);
    if (_bulk == null) await checkpoint();
  }

  /// [s] as SQLite's NOCASE compares it: A to Z folded, nothing else.
  static String _nocase(String s) => String.fromCharCodes([
    for (final c in s.codeUnits) c >= 65 && c <= 90 ? c + 32 : c,
  ]);

  String _str(Object? v) => v is String ? v.trim() : '';

  String _time(Object? v) =>
      (v is String ? DateTime.tryParse(v) : null)?.toUtc().toIso8601String() ??
      _now();

  Future<void> close() async {
    _coverChanged?.cancel();
    await checkpoint();
    await _changes.close();
    await _updates.close();
    await _db.close();
  }
}

/// A [SqliteLibraryStore.bulk] in progress.
class _Bulk {
  _Bulk(this.edit);

  late final DatabaseExecutor tx;

  /// Whether it ends with [LibraryStore.changes] (the reader's own changes, many at once).
  bool edit;

  /// Whether anything was written, so [LibraryStore.updates] fires at the end.
  bool wrote = false;
}
