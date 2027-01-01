/// A book's files on the phone: the EPUB, PDF, MOBI and so on the server's Grimmory holds (Tippani ADR-0968).
///
/// The server says where a file is and gives a short-lived token ([GrimmoryFileTicket]); the bytes come from Grimmory
/// straight to the phone, never through the server. A file is kept under the app's own folder, one per book and type, so
/// "downloaded" is simply "the file is there". The app has no reader (ADR-0010): [open] hands the file to the phone's own
/// share sheet, which lists the readers it has.
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:share_plus/share_plus.dart';

import '../api/capabilities.dart';
import '../api/server_standing.dart';
import '../harness/transfers.dart';
import 'models.dart' show Work;

/// What `GET /books/{id}/grimmory-file?format=` answers.
class GrimmoryFileTicket {
  const GrimmoryFileTicket({
    required this.url,
    required this.token,
    required this.format,
    required this.extension,
    required this.sizeKb,
  });

  final Uri url;
  final String token;
  final String format;
  final String extension;
  final int sizeKb;

  static GrimmoryFileTicket? fromJson(Object? j) {
    if (j is! Map) return null;
    final u = j['url'];
    final t = j['access_token'];
    final f = j['format'];
    if (u is! String || t is! String || t.isEmpty || f is! String) return null;
    final uri = Uri.tryParse(u);
    if (uri == null || !uri.hasScheme) return null;
    final e = j['extension'];
    final s = j['size_kb'];
    return GrimmoryFileTicket(
      url: uri,
      token: t,
      format: f.toUpperCase(),
      extension: e is String && e.isNotEmpty
          ? e.toLowerCase()
          : f.toLowerCase(),
      sizeKb: s is num ? s.round() : 0,
    );
  }
}

/// Where one file stands.
enum BookFileStage { none, downloading, done, failed }

class BookFileState {
  const BookFileState(this.stage, {this.fraction = 0, this.path, this.error});

  final BookFileStage stage;

  /// 0 to 1 while downloading; 0 when the size is not known.
  final double fraction;
  final String? path;
  final String? error;

  static const none = BookFileState(BookFileStage.none);
}

/// A file kept on the phone, for the Downloads screen.
class BookFileEntry {
  const BookFileEntry({
    required this.workId,
    required this.format,
    required this.path,
    required this.bytes,
    this.work,
  });

  final int workId;
  final String format;
  final String path;
  final int bytes;

  /// The work it belongs to, when the phone still holds it.
  final Work? work;
}

/// What happened to a download, for the screen that started it to say so: it finished, or it failed with [error]
/// (empty when the server had no file to hand out).
class BookFileEvent {
  const BookFileEvent(this.workId, this.format, this.stage, {this.error});

  final int workId;
  final String format;
  final BookFileStage stage;
  final String? error;
}

/// Asks the server where a book's file is, for the book with this server id; null when the phone is not paired or the
/// server cannot say. Throws when the server refuses (the message is shown).
typedef FileTicketCall = Future<GrimmoryFileTicket?> Function(
  int serverId,
  String format,
);

/// The files of books on this phone and the downloads running, as one object the work page listens to.
class BookFiles extends ChangeNotifier {
  BookFiles({
    required this.ticket,
    required this.folder,
    http.Client Function()? client,
    Future<void> Function(String path)? opener,
    this.workOf,
    this.capabilities,
    this.respite = const Respite(),
  }) : _client = client ?? http.Client.new,
       _opener = opener ?? _share;

  final FileTicketCall ticket;

  /// How long a lost connection is waited out before the download fails.
  final Respite respite;

  /// What the server last said it can do, or null when it has not said.
  final Capabilities? Function()? capabilities;

  /// The release to name when the server hands out no file: the one the greyed rows name where the server lacks
  /// book files (ADR-0138), else the first that has them.
  String get versionNeeded {
    final server = capabilities?.call();
    return ServerFeature.grimmoryFiles.lackedBy(server)
        ? versionToUpdateTo(ServerFeature.grimmoryFiles, server)
        : ServerFeature.grimmoryFiles.since;
  }

  /// The work with this id, to name a file on the Downloads screen; null leaves them unnamed.
  final Future<Work?> Function(int workId)? workOf;

  final _events = StreamController<BookFileEvent>.broadcast(sync: true);

  /// Each download's end, finished or failed.
  Stream<BookFileEvent> get events => _events.stream;

  /// The folder files are kept under, made when needed.
  final Future<Directory> Function() folder;
  final http.Client Function() _client;
  final Future<void> Function(String path) _opener;

  /// Hands a file on the phone to whatever the phone offers for it (a reader, usually) through its share sheet.
  static Future<void> _share(String path) =>
      SharePlus.instance.share(ShareParams(files: [XFile(path)]));

  /// Opens the file with a program of the phone's choosing.
  Future<void> open(String path) => _opener(path);

  final _states = <String, BookFileState>{};

  static String _key(int workId, String format) =>
      '$workId/${format.toUpperCase()}';

  BookFileState stateOf(int workId, String format) =>
      _states[_key(workId, format)] ?? BookFileState.none;

  /// Reads which of [formats] are already on the phone, so a tile can say so on opening.
  Future<void> refresh(int workId, Iterable<String> formats) async {
    final dir = await folder();
    var changed = false;
    for (final f in formats) {
      final k = _key(workId, f);
      if (_states[k]?.stage == BookFileStage.downloading) continue;
      final before = _states[k];
      final found = await _find(dir, workId, f);
      // a download that began or ended while the folder was read has the last word
      if (!identical(_states[k], before)) continue;
      final now = found == null
          ? BookFileState.none
          : BookFileState(BookFileStage.done, fraction: 1, path: found.path);
      if (_states[k]?.stage != now.stage || _states[k]?.path != now.path) {
        _states[k] = now;
        changed = true;
      }
    }
    if (changed) notifyListeners();
  }

  Future<File?> _find(Directory dir, int workId, String format) async {
    final d = Directory('${dir.path}/$workId');
    if (!await d.exists()) return null;
    await for (final e in d.list()) {
      if (e is File &&
          !e.path.endsWith('.part') &&
          _base(e.path).startsWith('${format.toUpperCase()}.')) {
        return e;
      }
    }
    return null;
  }

  static String _base(String path) => path.split(Platform.pathSeparator).last;

  /// Downloads the file, or does nothing while it is already coming. A failure is kept as the state with its words.
  Future<void> download({
    required int workId,
    required int serverId,
    required String format,
    String? title,
  }) async {
    final k = _key(workId, format);
    if (_states[k]?.stage == BookFileStage.downloading) return;
    _set(k, const BookFileState(BookFileStage.downloading));
    final client = _client();
    File? part;
    try {
      final t = await ticket(serverId, format);
      if (t == null) {
        _fail(workId, format, '');
        return;
      }
      final dir = await folder();
      final d = Directory('${dir.path}/$workId');
      await d.create(recursive: true);
      final name = '${t.format}.${t.extension}';
      final partial = part = File('${d.path}/$name.part');
      final total = t.sizeKb > 0 ? t.sizeKb * 1024 : 0;
      var shown = -1;
      // the app is kept alive for the whole transfer, and a lost connection is waited out and resumed from the bytes
      // already kept, so a long book on a train is not lost to a tunnel
      await Transfers.instance.run(
        title ?? 'Book file',
        () => withRespite((progress) async {
          final have = await partial.exists() ? await partial.length() : 0;
          final req = http.Request('GET', t.url)
            ..headers['Authorization'] = 'Bearer ${t.token}';
          if (have > 0) req.headers['Range'] = 'bytes=$have-';
          final resp = await client
              .send(req)
              .timeout(const Duration(seconds: 30));
          if (resp.statusCode == 416 && have > 0) {
            // what is kept is the whole file (or no longer matches): start over
            await partial.delete();
            throw const SocketException('the kept part did not match');
          }
          if (resp.statusCode < 200 || resp.statusCode >= 300) {
            throw HttpException('HTTP ${resp.statusCode}');
          }
          final resumed = resp.statusCode == 206 && have > 0;
          var got = resumed ? have : 0;
          final size = resp.contentLength != null
              ? got + resp.contentLength!
              : total;
          final sink = partial.openWrite(
            mode: resumed ? FileMode.append : FileMode.write,
          );
          try {
            await for (final chunk in resp.stream.timeout(
              const Duration(seconds: 30),
            )) {
              sink.add(chunk);
              got += chunk.length;
              progress();
              // a screen is told at each whole percent, not at each chunk
              final pct = size > 0 ? (got * 100 ~/ size).clamp(0, 100) : 0;
              if (pct != shown) {
                shown = pct;
                _set(
                  k,
                  BookFileState(BookFileStage.downloading, fraction: pct / 100),
                );
              }
            }
          } finally {
            await sink.close();
          }
          if (size > 0 && got < size) {
            throw const SocketException('the connection closed early');
          }
        }, respite: respite),
      );
      final done = await partial.rename('${d.path}/$name');
      _set(k, BookFileState(BookFileStage.done, fraction: 1, path: done.path));
      _events.add(
        BookFileEvent(workId, format.toUpperCase(), BookFileStage.done),
      );
    } on Object catch (e) {
      try {
        if (part != null && await part.exists()) await part.delete();
      } on Object {
        // a half file that cannot be removed is overwritten by the next try
      }
      _fail(workId, format, '$e');
    } finally {
      client.close();
    }
  }

  /// Every file on the phone, by work then type.
  Future<List<BookFileEntry>> listAll() async {
    final dir = await folder();
    if (!await dir.exists()) return const [];
    final out = <BookFileEntry>[];
    await for (final w in dir.list()) {
      if (w is! Directory) continue;
      final id = int.tryParse(_base(w.path));
      if (id == null) continue;
      await for (final f in w.list()) {
        if (f is! File || f.path.endsWith('.part')) continue;
        final name = _base(f.path);
        final dot = name.indexOf('.');
        if (dot <= 0) continue;
        out.add(
          BookFileEntry(
            workId: id,
            format: name.substring(0, dot).toUpperCase(),
            path: f.path,
            bytes: await f.length(),
            work: await workOf?.call(id),
          ),
        );
      }
    }
    out.sort((a, b) {
      final c = (a.work?.title ?? '').toLowerCase().compareTo(
        (b.work?.title ?? '').toLowerCase(),
      );
      return c != 0 ? c : a.format.compareTo(b.format);
    });
    return out;
  }

  /// The downloads running or failed now, for the Downloads screen (a finished one is a file, in [listAll]).
  List<(int workId, String format, BookFileState state)> get inFlight => [
    for (final e in _states.entries)
      if (e.value.stage == BookFileStage.downloading ||
          e.value.stage == BookFileStage.failed)
        (int.parse(e.key.split('/').first), e.key.split('/').last, e.value),
  ];

  /// Removes the file from the phone.
  Future<void> remove(int workId, String format) async {
    final dir = await folder();
    final f = await _find(dir, workId, format);
    if (f != null) await f.delete();
    _set(_key(workId, format), BookFileState.none);
  }

  void _fail(int workId, String format, String why) {
    _set(_key(workId, format), BookFileState(BookFileStage.failed, error: why));
    _events.add(
      BookFileEvent(
        workId,
        format.toUpperCase(),
        BookFileStage.failed,
        error: why,
      ),
    );
  }

  void _set(String k, BookFileState s) {
    _states[k] = s;
    notifyListeners();
  }
}
