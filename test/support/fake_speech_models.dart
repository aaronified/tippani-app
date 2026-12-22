import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tippani/api/api_client.dart';
import 'package:tippani/api/speech_models.dart';

/// The server's speech model routes, in memory: `GET /models/speech` and `GET /models/speech/{id}/files/{name}` with
/// `Range` support, as the Tippani server's contract describes them. State is plain fields a test sets, and `requests`
/// records what was asked so a test can assert on the wire.
class FakeSpeechServer {
  FakeSpeechServer({this.id = whisperTinyId}) {
    for (final (name, size) in [
      ('enc.onnx', 3000),
      ('dec.onnx', 5000),
      ('tokens.txt', 700),
      ('silero_vad.onnx', 1200),
    ]) {
      files[name] = Uint8List.fromList(
        List.generate(size, (i) => (i * 31 + name.length + size) & 0xff),
      );
    }
  }

  final String id;

  /// Further models the list also names, each with its files: what a server that holds more than one says. Files are
  /// served by model id; [files] is the model [id].
  final others = <String, Map<String, Uint8List>>{};

  static Uint8List bytesFor(String name, int size) => Uint8List.fromList(
    List.generate(size, (i) => (i * 31 + name.length + size) & 0xff),
  );

  /// Adds a model with the given file names (each a few hundred bytes) to the list.
  void addModel(String modelId, Iterable<String> names) {
    others[modelId] = {for (final n in names) n: bytesFor(n, 400 + n.length)};
  }

  /// The state the list says for [id].
  String state = 'ready';
  String message = '';

  /// The bytes of each file.
  final files = <String, Uint8List>{};

  /// Names whose bytes are served changed, so the SHA-256 from the list no longer matches.
  final corrupt = <String>{};

  /// True when the server ignores `Range` and answers 200 with the whole file.
  bool ignoreRange = false;

  /// Cut the connection after this many bytes of the next file request (once).
  int? cutAfter;

  /// Like [cutAfter], but every answer is cut, not just the next; 0 cuts before any byte arrives.
  int? cutEveryTime;

  /// When set, a file stream waits for this between chunks (to let a test cancel mid-download).
  Completer<void>? gate;

  /// Throws a [SocketException] for every request.
  bool down = false;

  /// Every file request: its path name and Range header.
  final fileRequests = <({String name, String? range})>[];
  int listRequests = 0;

  Map<String, Object?> _info([String? modelId, Map<String, Uint8List>? of]) => {
    'id': modelId ?? id,
    'language': 'en',
    'size_bytes': (of ?? files).values.fold<int>(0, (a, b) => a + b.length),
    'state': state,
    'message': message,
    'files': [
      for (final e in (of ?? files).entries)
        {
          'name': e.key,
          'size': e.value.length,
          'sha256': sha256.convert(e.value).toString(),
        },
    ],
    'licence': 'Apache-2.0',
    'source': 'test',
  };

  static const int chunk = 700;

  ApiClient client() => ApiClient(
    base: Uri.parse('http://tippani.test/api'),
    token: 'tok',
    client: MockClient.streaming((req, body) async {
      if (down) throw const SocketException('down');
      final path = req.url.path;
      if (path == '/api/models/speech') {
        listRequests++;
        return _json({
          'models': [
            _info(),
            for (final e in others.entries) _info(e.key, e.value),
          ],
        });
      }
      final m = RegExp(r'^/api/models/speech/([^/]+)/files/([^/]+)$')
          .firstMatch(path);
      if (m == null) return http.StreamedResponse(const Stream.empty(), 404);
      final name = Uri.decodeComponent(m.group(2)!);
      final range = req.headers['Range'];
      fileRequests.add((name: name, range: range));
      final modelId = Uri.decodeComponent(m.group(1)!);
      var bytes = (modelId == id ? files : others[modelId])?[name];
      if (bytes == null) {
        return http.StreamedResponse(const Stream.empty(), 404);
      }
      if (corrupt.contains(name)) {
        bytes = Uint8List.fromList([for (final b in bytes) b ^ 0xff]);
      }
      var from = 0;
      var status = 200;
      final headers = <String, String>{};
      if (range != null && !ignoreRange) {
        from = int.parse(RegExp(r'bytes=(\d+)-').firstMatch(range)!.group(1)!);
        status = 206;
        headers['content-range'] =
            'bytes $from-${bytes.length - 1}/${bytes.length}';
      }
      final body2 = bytes.sublist(from);
      final cut = cutEveryTime ?? cutAfter;
      cutAfter = null;
      Stream<List<int>> stream() async* {
        var sent = 0;
        if (cutEveryTime == 0) throw const SocketException('connection cut');
        for (var i = 0; i < body2.length; i += chunk) {
          if (gate != null) await gate!.future;
          final end = (i + chunk).clamp(0, body2.length);
          yield body2.sublist(i, end);
          sent = end;
          if (cut != null && sent >= cut) {
            throw const SocketException('connection cut');
          }
        }
      }

      return http.StreamedResponse(
        stream(),
        status,
        contentLength: body2.length,
        headers: headers,
      );
    }),
  );

  http.StreamedResponse _json(Object body) {
    final bytes = utf8.encode(jsonEncode(body));
    return http.StreamedResponse(
      Stream.value(bytes),
      200,
      contentLength: bytes.length,
      headers: {'content-type': 'application/json'},
    );
  }
}
