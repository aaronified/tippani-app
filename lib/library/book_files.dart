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

/// The feature that says the server can hand out a book's file.
const String grimmoryFilesFeature = 'grimmory-files';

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
  }) : _client = client ?? http.Client.new,
       _opener = opener ?? _share;

  final FileTicketCall ticket;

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
        _set(k, const BookFileState(BookFileStage.failed, error: ''));
        return;
      }
      final dir = await folder();
      final d = Directory('${dir.path}/$workId');
      await d.create(recursive: true);
      final name = '${t.format}.${t.extension}';
      part = File('${d.path}/$name.part');
      final req = http.Request('GET', t.url)
        ..headers['Authorization'] = 'Bearer ${t.token}';
      final resp = await client.send(req);
      if (resp.statusCode < 200 || resp.statusCode >= 300) {
        throw HttpException('HTTP ${resp.statusCode}');
      }
      final total = resp.contentLength ?? (t.sizeKb > 0 ? t.sizeKb * 1024 : 0);
      var got = 0;
      var shown = -1;
      final sink = part.openWrite();
      try {
        await for (final chunk in resp.stream) {
          sink.add(chunk);
          got += chunk.length;
          // a screen is told at each whole percent, not at each chunk
          final pct = total > 0 ? (got * 100 ~/ total).clamp(0, 100) : 0;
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
      final done = await part.rename('${d.path}/$name');
      _set(k, BookFileState(BookFileStage.done, fraction: 1, path: done.path));
    } on Object catch (e) {
      try {
        if (part != null && await part.exists()) await part.delete();
      } on Object {
        // a half file that cannot be removed is overwritten by the next try
      }
      _set(k, BookFileState(BookFileStage.failed, error: '$e'));
    } finally {
      client.close();
    }
  }

  /// Removes the file from the phone.
  Future<void> remove(int workId, String format) async {
    final dir = await folder();
    final f = await _find(dir, workId, format);
    if (f != null) await f.delete();
    _set(_key(workId, format), BookFileState.none);
  }

  void _set(String k, BookFileState s) {
    _states[k] = s;
    notifyListeners();
  }
}
