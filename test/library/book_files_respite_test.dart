import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tippani/harness/transfers.dart';
import 'package:tippani/library/book_files.dart';

// A reader downloads a book and the connection drops. It knows what the server is asked and answers (a `Range` header,
// a 206), what the Downloads screen would show (the state), and the bytes of the file the reader ends up with.

class _Alive implements KeepAlive {
  final calls = <String>[];
  @override
  Future<void> start(String label) async => calls.add('start $label');
  @override
  Future<void> stop() async => calls.add('stop');
}

void main() {
  late Directory dir;
  late _Alive alive;
  late Transfers before;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('book_files_respite');
    alive = _Alive();
    before = Transfers.instance;
    Transfers.instance = Transfers(keepAlive: alive);
  });
  tearDown(() {
    Transfers.instance = before;
    dir.deleteSync(recursive: true);
  });

  BookFiles files(MockClient Function() client, {Respite? respite}) =>
      BookFiles(
        ticket: (sid, format) async => GrimmoryFileTicket.fromJson({
          'url': 'https://grimmory.example/b/$sid?t=$format',
          'access_token': 'tok',
          'format': format,
          'extension': format.toLowerCase(),
          'size_kb': 1,
        }),
        folder: () async => dir,
        client: client,
        respite:
            respite ??
            const Respite(
              patience: Duration(seconds: 5),
              firstWait: Duration(milliseconds: 1),
              longestWait: Duration(milliseconds: 5),
            ),
      );

  test(
    'a connection that drops part-way is resumed, and the file is whole',
    () async {
      final ranges = <String?>[];
      final f = files(
        () => MockClient.streaming((req, body) async {
          ranges.add(req.headers['Range']);
          if (ranges.length == 1) {
            return http.StreamedResponse(
              () async* {
                yield [1, 2, 3];
                throw const SocketException('connection reset');
              }(),
              200,
              contentLength: 5,
            );
          }
          return http.StreamedResponse(
            Stream.value([4, 5]),
            206,
            contentLength: 2,
          );
        }),
      );
      await f.download(workId: 7, serverId: 11, format: 'EPUB');
      expect(ranges, [null, 'bytes=3-']);
      expect(f.stateOf(7, 'EPUB').stage, BookFileStage.done);
      expect(File('${dir.path}/7/EPUB.epub').readAsBytesSync(), [
        1,
        2,
        3,
        4,
        5,
      ]);
    },
  );

  test('a download keeps trying while the connection is out, and fails only when it stays out', () async {
    var tries = 0;
    final f = files(
      () => MockClient.streaming((req, body) async {
        tries++;
        throw const SocketException('no route');
      }),
      respite: const Respite(
        patience: Duration(milliseconds: 80),
        firstWait: Duration(milliseconds: 5),
        longestWait: Duration(milliseconds: 10),
      ),
    );
    await f.download(workId: 7, serverId: 11, format: 'EPUB');
    expect(tries, greaterThan(2));
    expect(f.stateOf(7, 'EPUB').stage, BookFileStage.failed);
  });

  test('a refusal is not waited out', () async {
    var tries = 0;
    final f = files(
      () => MockClient.streaming((req, body) async {
        tries++;
        return http.StreamedResponse(const Stream.empty(), 403);
      }),
    );
    await f.download(workId: 7, serverId: 11, format: 'EPUB');
    expect(tries, 1);
    expect(f.stateOf(7, 'EPUB').stage, BookFileStage.failed);
  });

  test(
    'the app is kept alive for the download, once for two at the same time',
    () async {
      final gate = Completer<void>();
      final f = files(
        () => MockClient.streaming((req, body) async {
          await gate.future;
          return http.StreamedResponse(
            Stream.value([1]),
            200,
            contentLength: 1,
          );
        }),
      );
      final a = f.download(workId: 1, serverId: 11, format: 'EPUB');
      final b = f.download(workId: 2, serverId: 12, format: 'PDF');
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(alive.calls, hasLength(1));
      gate.complete();
      await Future.wait([a, b]);
      expect(alive.calls.map((c) => c.split(' ').first), ['start', 'stop']);
    },
  );
}
