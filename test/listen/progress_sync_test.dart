import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/listen/abs/abs_client.dart';
import 'package:tippani/listen/abs/abs_models.dart';
import 'package:tippani/listen/mirror/abs_mirror.dart';
import 'package:tippani/listen/mirror/edition_store.dart';
import 'package:tippani/listen/mirror/progress_sync.dart';
import 'package:tippani/tools/work_details_source.dart';

import '../support/fake_abs.dart';
import '../support/memory_library.dart';

/// The shelf as the server keeps it: remembers what it was asked and answers with the record changed.
class _Shelf implements WorkDetailsSource {
  _Shelf(this.library);

  final MemoryLibrary library;
  final calls = <String>[];

  @override
  Future<WorkDetails?> fetch(Work work) async => null;

  @override
  Future<WorkDetails?> setStatus(
    Work work,
    String status, {
    int progress = 0,
    String format = 'text',
  }) async {
    calls.add('$format $status $progress');
    final now = (await library.work(work.id))!.details;
    return format == 'audio'
        ? now.copyWith(audioStatus: status, audioProgress: progress)
        : now.copyWith(status: status, progress: progress);
  }
}

void main() {
  group('the audiobook state both ways', () {
    late FakeAbs server;
    late AbsClient client;
    late MemoryLibrary library;
    late MemoryEditionStore editions;
    late _Shelf shelf;
    late ProgressSync sync;
    late Work work;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      server = FakeAbs();
      client = AbsClient('https://abs.example', client: server.client);
      await client.loginWithPassword('test', '1234');
      library = MemoryLibrary();
      editions = MemoryEditionStore();
      await AbsMirror(
        library: library,
        editions: editions,
      ).run(client, ['lib-1']);
      work = (await library.works()).single;
      await library.setWorkServerId(work.id, 7);
      work = (await library.work(work.id))!;
      shelf = _Shelf(library);
      sync = ProgressSync(
        library: library,
        editions: editions,
        details: shelf,
        prefs: await SharedPreferences.getInstance(),
      );
    });

    Future<WorkDetails> now() async => (await library.work(work.id))!.details;

    test('what the state means: finished, partway, or not started', () {
      AudioState of(bool fin, double t, double d) => AudioState.ofAbs(
        AbsProgress(itemId: 'x', currentTime: t, duration: d, finished: fin),
      );
      expect(of(true, 0, 100).status, 'completed');
      expect(of(false, 50, 100).status, 'reading');
      expect(of(false, 50, 100).percent, 50);
      expect(of(false, 0, 100).status, '');
      expect(AudioState.ofAbs(null).status, '');
    });

    test(
      'a book being listened to comes onto the audiobook side of the shelf',
      () async {
        final r = await sync.run(client);
        expect(r.toTippani, 1);
        expect(shelf.calls, ['audio reading 3']);
        final d = await now();
        expect(d.audioStatus, 'reading');
        expect(d.audioProgress, 3);
        // the book side is untouched
        expect(d.status, '');
      },
    );

    test('a finished book comes over too, not only the current one', () async {
      server.absFinished = true;
      await sync.run(client);
      expect(shelf.calls, ['audio completed 100']);
      expect((await now()).audioStatus, 'completed');
      expect((await now()).status, '');
    });

    test('nothing is sent twice when nothing changed', () async {
      await sync.run(client);
      final r = await sync.run(client);
      expect(r.toTippani + r.toAbs, 0);
      expect(shelf.calls, hasLength(1));
    });

    test(
      'Finished pressed on the audiobook side is sent to Audiobookshelf',
      () async {
        await sync.run(client); // base: reading 3%
        await library.setWorkDetails(
          work.id,
          (await now()).copyWith(audioStatus: 'completed', audioProgress: 100),
        );
        final r = await sync.run(client);
        expect(r.toAbs, 1);
        expect(server.patches.single['isFinished'], true);
        expect(server.absFinished, isTrue);
      },
    );

    test(
      'clearing the audiobook status resets the progress on Audiobookshelf',
      () async {
        await sync.run(client);
        await library.setWorkDetails(
          work.id,
          (await now()).copyWith(audioStatus: '', audioProgress: 0),
        );
        await sync.run(client);
        expect(server.progressReset, isTrue);
      },
    );

    test(
      'a percent set on the shelf moves Audiobookshelf to that place',
      () async {
        await sync.run(client);
        await library.setWorkDetails(
          work.id,
          (await now()).copyWith(audioStatus: 'reading', audioProgress: 50),
        );
        await sync.run(client);
        expect(server.patches.single['currentTime'], closeTo(573.8, 0.01));
      },
    );

    test('both changed: Audiobookshelf wins', () async {
      await sync.run(client);
      await library.setWorkDetails(
        work.id,
        (await now()).copyWith(audioStatus: 'completed', audioProgress: 100),
      );
      server.absTime = 600;
      await sync.run(client);
      expect(server.patches, isEmpty);
      expect((await now()).audioStatus, 'reading');
      expect((await now()).audioProgress, 52);
    });

    test('paused and abandoned have no equivalent: nothing is sent', () async {
      await sync.run(client);
      await library.setWorkDetails(
        work.id,
        (await now()).copyWith(audioStatus: 'paused'),
      );
      final r = await sync.run(client);
      expect(r.toAbs, 0);
      expect(server.patches, isEmpty);
      expect((await now()).audioStatus, 'paused');
    });

    test('a work not on the server yet is left alone', () async {
      // a mirrored work has no server id until the first sync sends it
      final fresh = MemoryLibrary();
      final ed = MemoryEditionStore();
      await AbsMirror(library: fresh, editions: ed).run(client, ['lib-1']);
      final s = _Shelf(fresh);
      final r = await ProgressSync(
        library: fresh,
        editions: ed,
        details: s,
        prefs: await SharedPreferences.getInstance(),
      ).run(client);
      expect(r.toTippani, 0);
      expect(s.calls, isEmpty);
    });

    test('every present finished stays the book side: a read keeps its text format', () {
      expect(const ReadEntry(outcome: 'finished').format, 'text');
      final d = WorkDetails.fromJson({
        'status': 'completed',
        'audio_status': 'reading',
        'audio_progress': 40,
        'reads': [
          {'id': 1, 'outcome': 'finished'},
          {'id': 2, 'outcome': 'open', 'format': 'audio'},
        ],
      });
      expect(d.status, 'completed');
      expect(d.audioStatus, 'reading');
      expect(d.audioProgress, 40);
      expect(d.timesFinished, 1);
      expect(d.audioTimesFinished, 0);
      expect(d.textReads, hasLength(1));
      expect(d.audioReads.single.id, 2);
    });
  });
}
