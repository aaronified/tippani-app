import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/api/capabilities.dart';
import 'package:tippani/app_controller.dart';
import 'package:tippani/harness/app_log.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/listen/portion/quote_audio.dart';
import 'package:tippani/listen/portion/quote_audio_waiting.dart';
import 'package:tippani/settings/settings_store.dart';
import 'package:tippani/sync/pull_sync.dart';
import 'package:tippani/sync/push_sync.dart';

import '../support/fake_server.dart';
import '../support/memory_library.dart';

/// The audio fields on their way to the server and back (ADR-0057): the create body, the update body, the pull, the
/// Pending imports hand-over and an older screen saving the quote.
class Rig {
  Rig(this.server, this.lib, this.controller, this.settings)
    : waiting = QuoteAudioWaiting(settings),
      push = PushSync(lib, controller);
  final FakeServer server;
  final MemoryLibrary lib;
  final AppController controller;
  final SettingsStore settings;
  final QuoteAudioWaiting waiting;
  final PushSync push;
  late final PullSync pull = PullSync(lib, controller, waiting: waiting);
}

const audio = QuoteAudio(
  start: 4100.5,
  end: 4145,
  itemId: 'li-1',
  chapter: AudioChapterRef(1, 'The Tree of Knowledge'),
);

Future<Rig> rig({bool capable = true}) async {
  SharedPreferences.setMockInitialValues({
    'server_url': 'https://q.example.org',
  });
  final server = FakeServer();
  final settings = SettingsStore(
    await SharedPreferences.getInstance(),
    MemoryTokenVault(),
  );
  final controller = AppController(
    settings,
    clientFactory: server.factory,
    log: AppLog(),
  );
  await controller.load();
  await controller.pair('ABCD2345', 'My Android phone');
  final features = {if (capable) quoteAudioFeature, 'trash-bin'};
  server.features
    ..clear()
    ..addAll(features);
  await controller.connect(
    'https://q.example.org',
    ServerCheck.answered(
      Capabilities(
        version: '3.15.0',
        apiRevision: capable ? 17 : 16,
        minClientRevision: 1,
        features: features,
      ),
    ),
  );
  return Rig(server, MemoryLibrary(), controller, settings);
}

Map<String, Object?> annotation(int bookId, String quote) => {
  'book_id': bookId,
  'quote': quote,
  'note': '',
  'translation': '',
  'language': 'English',
  'color': 'yellow',
  'favorite': false,
  'tags': <String>[],
  'chapter': 'The Tree of Knowledge',
  'location': '1:08:20–1:09:05 · The Tree of Knowledge',
  'character': '',
  'noted_at': '2026-12-01 10:00:00',
};

void main() {
  group('create', () {
    test(
      'a server with quote-audio-time gets the audio object with the quote',
      () async {
        final r = await rig();
        final w = await r.lib.addWork(const WorkDraft(title: 'Sapiens'));
        await r.lib.addQuote(
          QuoteDraft(
            text: 'Fiction has enabled us.',
            workId: w.id,
            chapter: 'The Tree of Knowledge',
            location: '1:08:20',
            audio: audio,
          ),
        );
        await r.push.push();
        final sent = r.server.created['/annotations']!.single;
        expect(sent['audio'], audio.toJson());
        // the text chapter and place are what they always were
        expect(sent['chapter'], 'The Tree of Knowledge');
        expect(sent['location'], '1:08:20');
      },
    );

    test('an older server gets exactly the body it always did, and the phone keeps the audio', () async {
      final r = await rig(capable: false);
      final w = await r.lib.addWork(const WorkDraft(title: 'Sapiens'));
      final q = await r.lib.addQuote(
        QuoteDraft(
          text: 'Fiction has enabled us.',
          workId: w.id,
          chapter: 'The Tree of Knowledge',
          audio: audio,
        ),
      );
      await r.push.push();
      final sent = r.server.created['/annotations']!.single;
      expect(sent.containsKey('audio'), isFalse);
      expect(sent['chapter'], 'The Tree of Knowledge');
      expect((await r.lib.quote(q.id))!.audio, audio);
    });

    test('a quote written while the server was away keeps its audio and sends it when the server answers', () async {
      final r = await rig();
      final w = await r.lib.addWork(const WorkDraft(title: 'Sapiens'));
      final q = await r.lib.addQuote(
        QuoteDraft(text: 'Made offline.', workId: w.id, audio: audio),
      );
      r.server.failCreatesWith = 503;
      final first = await r.push.push();
      expect(first.complete, isFalse);
      expect(r.server.created['/annotations'] ?? [], isEmpty);
      expect((await r.lib.quote(q.id))!.audio, audio);

      r.server.failCreatesWith = null;
      await r.push.push();
      expect(r.server.created['/annotations']!.single['audio'], audio.toJson());
    });

    test('a standalone or film quote never gets an audio key', () async {
      final r = await rig();
      await r.lib.addQuote(const QuoteDraft(text: 'Loose.', audio: audio));
      await r.push.push();
      expect(r.server.created['/quotes']!.single.containsKey('audio'), isFalse);
    });
  });

  group('pull', () {
    test('a quote made on another device comes down with its audio', () async {
      final r = await rig();
      final bookId = r.server.seed('/books', {'title': 'Sapiens'});
      r.server.seed('/annotations', {
        ...annotation(bookId, 'Seen elsewhere.'),
        'audio': audio.toJson(),
      });
      await r.pull.sync();
      expect((await r.lib.quotes()).single.audio, audio);
    });

    test(
      'a quote the server holds with no audio comes down with none',
      () async {
        final r = await rig();
        final bookId = r.server.seed('/books', {'title': 'Sapiens'});
        r.server.seed('/annotations', annotation(bookId, 'Plain.'));
        await r.pull.sync();
        expect((await r.lib.quotes()).single.audio, isNull);
      },
    );

    test('audio the phone holds is sent up once to a capable server, and the server\'s text is not touched', () async {
      final r = await rig();
      final w = await r.lib.addWork(const WorkDraft(title: 'Sapiens'));
      // made while the server was older: pushed without audio
      await r.controller.connect(
        'https://q.example.org',
        ServerCheck.answered(
          const Capabilities(
            version: '3.9',
            apiRevision: 16,
            minClientRevision: 1,
            features: {},
          ),
        ),
      );
      final q = await r.lib.addQuote(
        QuoteDraft(text: 'Before.', workId: w.id, audio: audio),
      );
      await r.push.push();
      expect(
        r.server.created['/annotations']!.single.containsKey('audio'),
        isFalse,
      );

      // the server is upgraded, and someone changes the note on the web meanwhile
      await r.controller.connect(
        'https://q.example.org',
        ServerCheck.answered(
          const Capabilities(
            version: '3.15',
            apiRevision: 17,
            minClientRevision: 1,
            features: {quoteAudioFeature},
          ),
        ),
      );
      final id = (await r.lib.quote(q.id))!.serverId!;
      r.server.edit('/annotations', id, {'note': 'web note'});
      final res = await r.pull.sync();
      expect(res.conflicts, isEmpty);
      final put = r.server.updated.single;
      expect(put.body['audio'], audio.toJson());
      expect(
        put.body['note'],
        'web note',
        reason: 'the server\'s own row goes back as it was',
      );
      expect(r.server.row('/annotations', id)['audio'], audio.toJson());

      // and not again
      r.server.updated.clear();
      await r.pull.sync();
      expect(r.server.updated, isEmpty);
    });

    test(
      'an older server is sent nothing: the audio waits on the phone',
      () async {
        final r = await rig(capable: false);
        final w = await r.lib.addWork(const WorkDraft(title: 'Sapiens'));
        await r.lib.addQuote(
          QuoteDraft(text: 'Old.', workId: w.id, audio: audio),
        );
        await r.push.push();
        await r.pull.sync();
        expect(r.server.updated, isEmpty);
        expect((await r.lib.quotes()).single.audio, audio);
      },
    );

    test(
      'an older screen saves the quote and neither side loses the audio',
      () async {
        final r = await rig();
        final w = await r.lib.addWork(const WorkDraft(title: 'Sapiens'));
        final q = await r.lib.addQuote(
          QuoteDraft(text: 'Edit me.', workId: w.id, audio: audio),
        );
        await r.push.push();
        await r.pull.sync();
        // the quote form: a draft that has no audio
        await r.lib.updateQuote(
          q.id,
          QuoteDraft(text: 'Edit me.', workId: w.id, note: 'a thought'),
        );
        final res = await r.pull.sync();
        expect(res.quotesSent, 1);
        final id = (await r.lib.quote(q.id))!.serverId!;
        expect((await r.lib.quote(q.id))!.audio, audio);
        expect(r.server.row('/annotations', id)['audio'], audio.toJson());
        expect(r.server.row('/annotations', id)['note'], 'a thought');
      },
    );
  });

  group('a phone edit and the audio time in one run', () {
    test('a text edit that goes up carries the audio and is not overwritten by a second, older write', () async {
      final r = await rig();
      final w = await r.lib.addWork(const WorkDraft(title: 'Sapiens'));
      // pushed while the server was older, so it holds no audio
      await r.controller.connect(
        'https://q.example.org',
        ServerCheck.answered(
          const Capabilities(
            version: '3.9',
            apiRevision: 16,
            minClientRevision: 1,
            features: {},
          ),
        ),
      );
      final q = await r.lib.addQuote(
        QuoteDraft(text: 'Edit.', workId: w.id, audio: audio),
      );
      await r.push.push();
      await r.controller.connect(
        'https://q.example.org',
        ServerCheck.answered(
          const Capabilities(
            version: '3.15',
            apiRevision: 17,
            minClientRevision: 1,
            features: {quoteAudioFeature},
          ),
        ),
      );
      await r.lib.updateQuote(
        q.id,
        QuoteDraft(text: 'Edit.', workId: w.id, note: 'phone note'),
      );
      await r.pull.sync();
      final id = (await r.lib.quote(q.id))!.serverId!;
      expect(r.server.updated, hasLength(1), reason: 'one write, not two');
      expect(r.server.row('/annotations', id)['note'], 'phone note');
      expect(r.server.row('/annotations', id)['audio'], audio.toJson());
    });

    test('an audio time already on the server is not replaced by the one on the phone when the text goes up', () async {
      final r = await rig();
      final w = await r.lib.addWork(const WorkDraft(title: 'Sapiens'));
      final q = await r.lib.addQuote(
        QuoteDraft(text: 'Two devices.', workId: w.id, audio: audio),
      );
      await r.push.push();
      final id = (await r.lib.quote(q.id))!.serverId!;
      const theirs = QuoteAudio(start: 9, itemId: 'li-1');
      r.server.edit('/annotations', id, {'audio': theirs.toJson()});
      await r.lib.updateQuote(
        q.id,
        QuoteDraft(text: 'Two devices.', workId: w.id, note: 'phone note'),
      );
      await r.pull.sync();
      expect(r.server.row('/annotations', id)['note'], 'phone note');
      expect(r.server.row('/annotations', id)['audio'], theirs.toJson());
    });
  });

  group('Pending imports hand-over', () {
    Future<void> queued(Rig r, {String words = 'Fiction has enabled us.'}) =>
        r.waiting.add(
          WaitingAudio.of(
            title: 'Sapiens',
            author: 'Harari',
            text: words,
            audio: audio,
            at: DateTime.now(),
          ),
        );

    test(
      'the approved quote arrives, takes the waiting audio and sends it up',
      () async {
        final r = await rig();
        await queued(r);
        // the server made the quote from the file, with no audio
        final bookId = r.server.seed('/books', {
          'title': 'Sapiens',
          'author': 'Harari',
        });
        final id = r.server.seed(
          '/annotations',
          annotation(bookId, 'Fiction  has enabled us.'),
        );
        await r.pull.sync();
        expect((await r.lib.quotes()).single.audio, audio);
        expect(r.server.row('/annotations', id)['audio'], audio.toJson());
        expect(r.waiting.load(), isEmpty, reason: 'handed over, so forgotten');
      },
    );

    test('the same words in another book do not take it', () async {
      final r = await rig();
      await queued(r);
      final bookId = r.server.seed('/books', {'title': 'Other book'});
      r.server.seed(
        '/annotations',
        annotation(bookId, 'Fiction has enabled us.'),
      );
      await r.pull.sync();
      expect((await r.lib.quotes()).single.audio, isNull);
      expect(r.waiting.load(), hasLength(1));
    });

    test('other words in the same book do not take it', () async {
      final r = await rig();
      await queued(r);
      final bookId = r.server.seed('/books', {'title': 'Sapiens'});
      r.server.seed('/annotations', annotation(bookId, 'Something else.'));
      await r.pull.sync();
      expect((await r.lib.quotes()).single.audio, isNull);
    });

    test(
      'on an older server the phone keeps it and the server is sent nothing',
      () async {
        final r = await rig(capable: false);
        await queued(r);
        final bookId = r.server.seed('/books', {'title': 'Sapiens'});
        r.server.seed(
          '/annotations',
          annotation(bookId, 'Fiction has enabled us.'),
        );
        await r.pull.sync();
        expect((await r.lib.quotes()).single.audio, audio);
        expect(r.server.updated, isEmpty);
      },
    );

    test('an entry nobody approved is forgotten after four months', () async {
      final r = await rig();
      await r.waiting.add(
        WaitingAudio.of(
          title: 'Sapiens',
          author: '',
          text: 'Old.',
          audio: audio,
          at: DateTime.now().subtract(const Duration(days: 121)),
        ),
      );
      expect(r.waiting.load(), isEmpty);
    });

    test('the list keeps words only as a key', () async {
      final r = await rig();
      await queued(r, words: 'Private words here.');
      expect(
        r.settings.read(QuoteAudioWaiting.key),
        isNot(contains('Private')),
      );
    });
  });
}
