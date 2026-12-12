import 'dart:convert';
import 'dart:io' show File;

import 'package:crypto/crypto.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../api/server_call.dart';
import '../imports/import_service.dart';
import '../imports/quote_markdown.dart';
import '../library/book_files.dart';
import '../library/library_store.dart';
import '../library/models.dart';
import '../reader/kosync.dart' show partialMd5;
import '../reader/reader_controller.dart' show ReaderMemory;
import '../reader/reader_style.dart' show ReaderPlace;
import 'koreader_folder.dart';
import 'koreader_sidecar.dart';

/// What one "Import from KOReader" did, in counts only: no title and no word of a quote is kept in it (the logs record
/// counts, never what was read).
class KoreaderImportReport {
  const KoreaderImportReport({
    this.files = 0,
    this.unreadable = 0,
    this.matched = 0,
    this.placesApplied = 0,
    this.staged = 0,
    this.alreadyImported = 0,
    this.failed = 0,
    this.needsServer = false,
  });

  /// Sidecars read in the folder.
  final int files;

  /// Files that are not a sidecar this app reads, or name no book to put quotes under.
  final int unreadable;

  /// Sidecars matched to a book in the library.
  final int matched;

  /// Books whose place was moved to where the KOReader had left off.
  final int placesApplied;

  /// Highlights put in the queue of waiting imports.
  final int staged;

  /// Highlights passed over because an earlier import had them.
  final int alreadyImported;

  /// Books whose highlights the server did not take; they are sent again next time.
  final int failed;

  /// There were highlights to send and the phone has no server to send them to; they wait for the next import.
  final bool needsServer;
}

/// Reads the sidecars the KOReader plugin leaves in a local folder (ADR-0099): moves each matched book's place to where
/// the e-reader has it, when that is newer, and puts each book's new highlights in the import queue to be approved like
/// any import. It writes nothing to the library, and runs only when [run] is called: a press.
class KoreaderFolderSync {
  KoreaderFolderSync({
    required this.folder,
    required this.prefs,
    required this.files,
    this.library,
    this.imports,
  });

  final KoreaderFolder folder;
  final Future<SharedPreferences> Function() prefs;

  /// The book files on the phone (BookFiles.listAll), which are what a partial MD5 can be taken of.
  final Future<List<BookFileEntry>> Function() files;
  final LibraryStore? library;

  /// The server's import queue; null, or unavailable, and the highlights wait.
  final ImportService? imports;

  static const _seenKey = 'koreader.imported';

  /// Hashes of the highlights already put in the queue, kept so pressing the button twice sends nothing twice. A highlight
  /// the reader then discarded from the queue is not sent again either: that was their answer.
  static String hashOf(String md5, String text) => sha1
      .convert(
        utf8.encode(
          '$md5\n${text.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).join(' ')}',
        ),
      )
      .toString()
      .substring(0, 20);

  /// Lower case, letters and digits only, so "The Hobbit." and "the hobbit" are one title.
  static String _plain(String s) => s
      .toLowerCase()
      .replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), ' ')
      .trim();

  Future<KoreaderImportReport> run() async {
    final read = await folder.read();
    final p = await prefs();
    final seen = {...?p.getStringList(_seenKey)};
    final memory = ReaderMemory(p);

    final sidecars = <KoSidecar>[];
    var unreadable = 0;
    for (final f in read) {
      final s = KoSidecar.parse(f.bytes);
      if (s == null) {
        unreadable++;
      } else {
        sidecars.add(s);
      }
    }

    final entries = await files();
    final byMd5 = <String, BookFileEntry>{};
    for (final e in entries) {
      final h = await partialMd5(File(e.path));
      if (h != null) byMd5.putIfAbsent(h, () => e);
    }
    List<Work>? shelf;
    Future<List<Work>> works() async => shelf ??= [
      for (final w in await library?.works() ?? const <Work>[])
        if (w.kind == WorkKind.book || w.kind == WorkKind.other) w,
    ];

    final service = imports;
    final canStage = service != null && service.available;
    var matched = 0, placed = 0, staged = 0, known = 0, failed = 0;
    var needsServer = false;

    for (final s in sidecars) {
      Work? work;
      List<BookFileEntry> mine = const [];
      final hit = byMd5[s.md5];
      if (hit != null) {
        mine = [hit];
        work = hit.work ?? await library?.work(hit.workId);
      } else {
        work = _byName(await works(), s);
        if (work != null) {
          mine = [
            for (final e in entries)
              if (e.workId == work.id) e,
          ];
        }
      }
      if (work != null) matched++;

      for (final e in mine) {
        final key = '${e.workId}/${e.format.toUpperCase()}';
        final at = s.updatedAt;
        final kept = memory.positionAt(key);
        final newer = at != null && (kept == null || at.isAfter(kept));
        final neverKept = at == null && kept == null && s.percentage > 0;
        final now = memory.position(key)?.fraction;
        if ((newer || neverKept) &&
            s.percentage > 0 &&
            (now == null || (now - s.percentage).abs() >= 0.001)) {
          await memory.savePosition(
            key,
            ReaderPlace(fraction: s.percentage, cfi: ''),
            at: at,
          );
          placed++;
        }
      }

      final title = work?.title ?? s.title;
      if (s.annotations.isEmpty) continue;
      if (title.trim().isEmpty) {
        unreadable++;
        continue;
      }
      final fresh = [
        for (final a in s.annotations)
          if (!seen.contains(hashOf(s.md5, a.text))) a,
      ];
      known += s.annotations.length - fresh.length;
      if (fresh.isEmpty) continue;
      if (!canStage) {
        needsServer = true;
        continue;
      }
      final hashes = [for (final a in fresh) hashOf(s.md5, a.text)];
      final md = bookQuotesMarkdown(
        title: title,
        author: work?.creator ?? s.authors,
        language: work?.language ?? '',
        isbn: work?.details.isbn ?? '',
        quotes: [
          for (final a in fresh)
            BookQuoteEntry(
              text: a.text,
              chapter: a.chapter,
              note: a.note,
              notedAt: a.at,
            ),
        ],
      );
      final name =
          'koreader-${s.md5.replaceAll(RegExp(r'[^0-9a-z]'), '')}-${hashes.first.substring(0, 8)}.md';
      try {
        await service.queueOnce(name, md);
      } on ServerException {
        failed++;
        continue;
      }
      staged += fresh.length;
      seen.addAll(hashes);
      await p.setStringList(_seenKey, seen.toList());
    }

    return KoreaderImportReport(
      files: sidecars.length,
      unreadable: unreadable,
      matched: matched,
      placesApplied: placed,
      staged: staged,
      alreadyImported: known,
      failed: failed,
      needsServer: needsServer,
    );
  }

  /// The one book in the library with this sidecar's title (and an author in common, where both have one); null when
  /// none or several do: a guess at which of two is worse than naming the book as the e-reader did.
  Work? _byName(List<Work> all, KoSidecar s) {
    final title = _plain(s.title);
    if (title.isEmpty) return null;
    final theirs = _plain(s.authors);
    final hits = [
      for (final w in all)
        if (_plain(w.title) == title && _sameAuthor(_plain(w.creator), theirs))
          w,
    ];
    return hits.length == 1 ? hits.single : null;
  }

  static bool _sameAuthor(String a, String b) {
    if (a.isEmpty || b.isEmpty) return true;
    return a.contains(b) || b.contains(a);
  }
}
