// The phone's own rule for a name several people share (ADR-0164), in the shape of the report that asked for it: the
// reader has a quote by Bhagat Singh. What is asked, what is filled, what is remembered, and that an answer given on
// one side is not asked again by the other. It knows the lookup service's calls and the fake suppliers' addresses,
// since which side was asked and what was written are what is being held.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/app_controller.dart';
import 'package:tippani/api/server_call.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/lookup/kept_people.dart';
import 'package:tippani/lookup/people_doors.dart';
import 'package:tippani/lookup/phone_choices.dart';
import 'package:tippani/people/choices.dart';
import 'package:tippani/people/people_service.dart';
import 'package:tippani/settings/settings_store.dart';

import '../support/fake_server.dart';
import '../support/memory_library.dart';
import 'doors_test.dart' show Covers, phone;
import 'fake_web.dart';
import 'namesake_web.dart';
import 'people_test.dart' show People;

const _name = 'Bhagat Singh';

/// The reader's loose quote, which says who said it and nothing about which of them.
Future<MemoryLibrary> _quoted() async {
  final lib = MemoryLibrary();
  await lib.addQuote(
    const QuoteDraft(
      text: 'They may kill me, but they cannot kill my ideas.',
      speaker: _name,
    ),
  );
  return lib;
}

class _Phone {
  _Phone(this.web, this.library, {Future<File> Function()? file})
    : covers = Covers(),
      kept = KeptPeople() {
    choices = PhoneChoices(
      phone(web),
      library,
      kept: kept,
      covers: covers,
      file: file,
    );
    service = FallbackPeopleService(
      People()..paired = false,
      phone(web),
      kept,
      library: library,
      covers: covers,
      choices: choices,
    );
  }

  final FakeWeb web;
  final MemoryLibrary library;
  final Covers covers;
  final KeptPeople kept;
  late final PhoneChoices choices;
  late final FallbackPeopleService service;

  Future<ChoiceAsked> asked(String kind, {int serverId = 0}) async {
    try {
      await service.lookUp(kind, _name, serverId: serverId);
    } on ChoiceAsked catch (e) {
      return e;
    }
    fail('nothing was asked');
  }

  Future<Choice> question({int serverId = 0}) async =>
      (await choices.choice((await asked('speaker', serverId: serverId)).key))!;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'a book of theirs in the library settles it, and it is filled',
    () async {
      final lib = MemoryLibrary();
      await lib.addWork(
        const WorkDraft(
          title: 'Why I am an Atheist: and other writings',
          kind: WorkKind.book,
          creator: _name,
        ),
      );
      final p = _Phone(bhagatSingh(), lib);
      await p.service.lookUp('author', _name);
      final kept = p.kept.find(_name)!;
      expect((kept.born, kept.died), ('1907', '1931'));
      expect(await p.choices.waiting(), isEmpty);
    },
  );

  test('a loose quote settles nothing: the reader is asked, the same person '
      'in two sources once, and nothing is filled', () async {
    final p = _Phone(bhagatSingh(), await _quoted());
    final q = await p.question();

    expect(q.options.map((o) => (o.born, o.died, o.about)), [
      ('1907', '1931', 'Indian revolutionary'),
      ('1948', '', 'Indian actor'),
      ('1960', '', ''),
    ]);
    final revolutionary = q.options.first;
    expect(revolutionary.sources, ['wikipedia', 'openlibrary']);
    expect(revolutionary.works, ['Why I Am an Atheist', 'The Jail Notebook']);
    expect(revolutionary.image, isNotEmpty);
    expect(revolutionary.signature, isNotEmpty);
    expect(q.works.single.role, 'speaker');
    expect(q.works.single.quote, startsWith('They may kill me'));
    expect(p.kept.find(_name), isNull);
    final row = (await p.choices.waiting()).single;
    expect((row.name, row.options), (_name, 3));

    // the question stands: another lookup asks nothing of anybody
    final asked = p.web.asked.length;
    await p.asked('speaker');
    expect(p.web.asked, hasLength(asked));
  });

  test(
    '"None of these" is remembered: never asked again, never filled',
    () async {
      final p = _Phone(bhagatSingh(), await _quoted());
      final q = await p.question();
      expect(
        await p.choices.answer(q, const NoneOfThese()),
        ChoiceOutcome.none,
      );
      expect(await p.choices.waiting(), isEmpty);
      final asked = p.web.asked.length;
      final again = await p.asked('speaker');
      expect(again.ref.state, 'none');
      expect(p.web.asked, hasLength(asked));
      expect(p.kept.find(_name), isNull);
    },
  );

  test('picking one keeps what that person is, and only that one', () async {
    final p = _Phone(bhagatSingh(), await _quoted());
    final q = await p.question();
    await p.choices.answer(q, PickOption(q.options[1].id));
    final kept = p.kept.find(_name)!;
    expect((kept.born, kept.died, kept.chosen), ('1948', '', true));
    expect(await p.choices.waiting(), isEmpty);
    // a later lookup is of the person chosen, not of the name
    await p.service.lookUp('speaker', _name);
    expect(p.kept.find(_name)!.born, '1948');
  });

  test('a pasted link to somebody else, or to nobody, is refused', () async {
    final p = _Phone(bhagatSingh(), await _quoted());
    final q = await p.question();
    for (final link in ['https://example.com/x', 'not a link']) {
      await expectLater(
        p.choices.answer(q, PastedLink(link)),
        throwsA(
          isA<ServerException>().having(
            (e) => e.message,
            'message',
            contains('paste a Wikipedia'),
          ),
        ),
      );
    }
    expect(await p.choices.waiting(), hasLength(1));
    expect(
      await p.choices.answer(
        q,
        const PastedLink('https://www.wikidata.org/wiki/Q100'),
      ),
      ChoiceOutcome.linked,
    );
    expect(p.kept.find(_name)!.born, '1907');
  });

  test('a question is still there at the next start', () async {
    final dir = await Directory.systemTemp.createTemp('tippani_choices');
    addTearDown(() => dir.delete(recursive: true));
    Future<File> file() async => File('${dir.path}/person_choices.json');
    final lib = await _quoted();
    final first = _Phone(bhagatSingh(), lib, file: file);
    await first.asked('speaker');

    final web = FakeWeb({});
    final second = _Phone(web, lib, file: file);
    final asked = await second.asked('speaker');
    expect(asked.ref.options, 3);
    expect(web.asked, isEmpty);
    expect((await second.choices.waiting()).single.name, _name);
  });

  group('with a server', () {
    Future<(FakeServer, PairedPeopleService, ServerChoices)> paired() async {
      SharedPreferences.setMockInitialValues({
        'server_url': 'https://q.example.org',
      });
      final server = FakeServer()..keepsChoices();
      final c = AppController(
        SettingsStore(
          await SharedPreferences.getInstance(),
          MemoryTokenVault(),
        ),
        clientFactory: server.factory,
      );
      await c.load();
      await c.pair('ABCD2345', 'My phone');
      await c.refresh();
      server.personDetails[5] = {
        'id': 5,
        'name': _name,
        'kinds': ['speaker'],
      };
      return (server, PairedPeopleService(c), ServerChoices(c));
    }

    /// The server's question about record 5.
    Map<String, Object?> theirs() => {
      'id': 40,
      'name': _name,
      'kind': 'speaker',
      'state': 'waiting',
      'person_id': 5,
      'works': <Object?>[],
      'options': [
        {'id': 1, 'name': _name, 'born': '1907', 'died': '1931'},
      ],
      'link_kinds': ['wikidata'],
    };

    test('an answer given on the phone is given there too', () async {
      final (server, service, choices) = await paired();
      server.askable[5] = theirs();
      final p = _Phone(bhagatSingh(), await _quoted());
      final q = await p.question(serverId: 5);
      await p.choices.answer(q, PickOption(q.options.first.id));

      await p.choices.sendTo(service, choices);
      final (id, body, key) = server.choiceAnswers.single;
      expect(id, 40);
      expect(body, {'link': 'https://www.wikidata.org/wiki/Q100'});
      expect(key, isNotEmpty);
      // the server holds it now: this phone keeps nothing of its own to send or ask
      expect(p.kept.find(_name), isNull);
      expect(p.choices.untold, 0);
      expect(await p.choices.waiting(), isEmpty);
    });

    test('"None of these" given on the phone is given there too', () async {
      final (server, service, choices) = await paired();
      server.choices[40] = theirs();
      final p = _Phone(bhagatSingh(), await _quoted());
      final q = await p.question(serverId: 5);
      await p.choices.answer(q, const NoneOfThese());

      await p.choices.sendTo(service, choices);
      expect(server.choiceAnswers.single.$2, {'none': true});
      await p.choices.sendTo(service, choices);
      expect(server.choiceAnswers, hasLength(1));
      expect((await p.asked('speaker')).ref.state, 'none');
    });

    test('a name the server has already identified is dropped here, '
        'unanswered', () async {
      final (server, service, choices) = await paired();
      server.personDetails[5]!.addAll({
        'source': 'wikidata',
        'source_id': 'Q100',
      });
      server.personDetails[6] = {...server.personDetails[5]!, 'id': 6};
      final p = _Phone(bhagatSingh(), await _quoted());
      try {
        await p.choices.resolve('speaker', _name, serverId: 5);
      } on ChoiceAsked {
        // the phone asked while it could not reach the server
      }
      expect(await p.choices.waiting(), hasLength(1));
      await p.choices.sendTo(service, choices);
      expect(await p.choices.waiting(), isEmpty);
      expect(server.choiceAnswers, isEmpty);
    });

    test('a question answered in the app for the server is not asked again '
        'by the phone', () async {
      final (server, service, choices) = await paired();
      server.choices[40] = theirs();
      final p = _Phone(bhagatSingh(), await _quoted());
      await p.asked('speaker');
      final both = AppChoices(choices, p.choices);
      // one name, one row: the server's
      final row = (await both.waiting()).single;
      expect(row.key, (id: 40, onPhone: false));

      await both.answer((await both.choice(row.key))!, const NoneOfThese());
      expect(await both.waiting(), isEmpty);
      expect((await p.asked('speaker')).ref.state, 'none');
    });
  });
}
