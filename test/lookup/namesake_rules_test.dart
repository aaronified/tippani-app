// Who counts as a person when a name is looked up on the phone (ADR-0164), a source that is busy, and "Not this
// person?" on somebody already identified, which must leave nothing behind when the reader does not answer. It knows
// the lookup services' calls and the fake suppliers' addresses, since what was asked and what was kept are what is
// being held.
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:tippani/library/models.dart';
import 'package:tippani/lookup/kept_people.dart';
import 'package:tippani/lookup/lookup_http.dart';
import 'package:tippani/lookup/lookups.dart';
import 'package:tippani/lookup/people_doors.dart';
import 'package:tippani/lookup/phone_choices.dart';
import 'package:tippani/people/choices.dart';

import '../support/memory_library.dart';
import 'doors_test.dart' show Covers, phone;
import 'fake_web.dart';
import 'namesake_shapes.dart';
import 'namesake_web.dart';
import 'people_test.dart' show People;

class _Phone {
  _Phone(this.web, this.library) : covers = Covers(), kept = KeptPeople() {
    choices = PhoneChoices(phone(web), library, kept: kept, covers: covers);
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

  /// The question a look-up raised, or null where it was filled in without one.
  Future<Choice?> lookUp(String name, {String kind = 'author'}) async {
    try {
      await service.lookUp(kind, name);
      return null;
    } on ChoiceAsked catch (e) {
      return choices.choice(e.key);
    }
  }
}

Future<MemoryLibrary> _shelf(String author, [String title = '']) async {
  final lib = MemoryLibrary();
  if (title.isNotEmpty) {
    await lib.addWork(
      WorkDraft(title: title, kind: WorkKind.book, creator: author),
    );
  }
  return lib;
}

Future<MemoryLibrary> _quoted(String name) async {
  final lib = MemoryLibrary();
  await lib.addQuote(QuoteDraft(text: 'Ideas are not killed.', speaker: name));
  return lib;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('empty copies of a record are not other people', () {
    test('the poet is filled in with no question', () async {
      final p = _Phone(rabindranathTagore(), await _shelf(tagore));
      expect(await p.lookUp(tagore), isNull);
      final kept = p.kept.find(tagore)!;
      expect((kept.born, kept.died), ('1861', '1941'));
      expect(await p.choices.waiting(), isEmpty);
    });

    test(
      'and asked about afresh he is one option, the dated copy part of him',
      () async {
        final p = _Phone(rabindranathTagore(), await _shelf(tagore));
        final q = await p.choices.askAgain(
          personId: 0,
          name: tagore,
          kind: 'author',
        );
        expect(q.options.map((o) => (o.born, o.died)), [('1861', '1941')]);
        expect(q.options.single.works, contains('A casa e o mundo'));
      },
    );

    test('so is the astrophysicist', () async {
      final p = _Phone(carlSagan(), await _shelf(sagan));
      expect(await p.lookUp(sagan), isNull);
      expect(p.kept.find(sagan)!.born, '1934');
    });

    test(
      'and for a reader of "Cosmos", which he and a copy both list',
      () async {
        final p = _Phone(carlSagan(), await _shelf(sagan, 'Cosmos'));
        expect(await p.lookUp(sagan), isNull);
        expect(p.kept.find(sagan)!.born, '1934');
      },
    );

    test('a copy holding the reader\'s book is never taken over him without '
        'asking', () async {
      final p = _Phone(carlSagan(listed: false), await _shelf(sagan, 'Cosmos'));
      final q = (await p.lookUp(sagan))!;
      expect(q.options.map((o) => o.born).toSet(), {'1934', ''});
      expect(q.options, hasLength(2));
      expect(p.kept.find(sagan), isNull);
    });

    test('among real namesakes the reader is still asked, the revolutionary '
        'first and the bare records left out', () async {
      final p = _Phone(bhagatSinghAsFound(), await _quoted(bhagat));
      final q = (await p.lookUp(bhagat, kind: 'speaker'))!;
      expect(q.options.first.born, '1907');
      expect(q.options.first.about, 'Indian revolutionary');
      expect(q.options.map((o) => o.born), containsAll(['1965', '1977']));
      expect(q.options.map((o) => o.works).expand((w) => w), [
        'Bhagat Singh Jail Note Book',
        'Keno Ami Nastik',
        'Celebrating nature',
      ]);
    });

    test('where nobody is identified, the one copy holding the reader\'s book '
        'is taken', () async {
      final web = shape([
        held('OL1A', 'Ann Writer', works: ['One Book']),
        held('OL2A', 'Ann Writer', works: ['Another Book']),
      ], {});
      final p = _Phone(web, await _shelf('Ann Writer', 'Another Book'));
      expect(await p.lookUp('Ann Writer'), isNull);
    });
  });

  group('a busy source', () {
    /// The suppliers, Wikidata's search answering [code] the first [times].
    FakeWeb busy(int times, {int code = 429, String after = '0'}) {
      final web = bhagatSingh();
      final answer = web.routes['wbsearchentities']!;
      var left = times;
      web.routes['wbsearchentities'] = (r) => left-- > 0
          ? http.Response(
              '',
              code,
              headers: {if (after.isNotEmpty) 'retry-after': after},
            )
          : answer(r);
      return web;
    }

    int searches(FakeWeb web) =>
        web.urls.where((u) => '$u'.contains('wbsearchentities')).length;

    test('is waited for and asked again, twice', () async {
      for (final code in [429, 503]) {
        final web = busy(2, code: code);
        final p = _Phone(web, await _quoted(bhagat));
        expect(await p.lookUp(bhagat, kind: 'speaker'), isNotNull);
        expect(searches(web), 3);
      }
    });

    test('is not asked again at once', () async {
      final web = busy(1, after: '1');
      final p = _Phone(web, await _quoted(bhagat));
      final since = Stopwatch()..start();
      await p.lookUp(bhagat, kind: 'speaker');
      expect(since.elapsed, greaterThan(const Duration(milliseconds: 900)));
    });

    test('but not a third time', () async {
      final web = busy(3);
      final p = _Phone(web, await _quoted(bhagat));
      await expectLater(
        p.lookUp(bhagat, kind: 'speaker'),
        throwsA(isA<LookupProblem>()),
      );
      expect(searches(web), 3);
    });

    test('the wait it names is read as it says it', () async {
      for (final (said, wait) in [
        ('3', 3),
        ('90', 90),
        ('9999999999999999', 86400),
        ('', 1),
        ('soon', 1),
      ]) {
        final web = FakeWeb({
          'busy': (_) => http.Response(
            '',
            429,
            headers: {if (said.isNotEmpty) 'retry-after': said},
          ),
        });
        final answer = await LookupHttp(web.client)
            .get(Uri.parse('https://example.org/busy'));
        expect(answer.retryAfter, Duration(seconds: wait), reason: said);
      }
    });

    test('and one asking for more than five seconds is not asked again, nor '
        'waited for', () async {
      for (final (code, after) in [
        (429, '6'),
        (503, '600'),
        (429, 'Fri, 01 Jan 2100 00:00:00 GMT'),
      ]) {
        final web = busy(3, code: code, after: after);
        final p = _Phone(web, await _quoted(bhagat));
        final since = Stopwatch()..start();
        await expectLater(
          p.lookUp(bhagat, kind: 'speaker'),
          throwsA(isA<LookupProblem>()),
        );
        expect(searches(web), 1, reason: after);
        expect(since.elapsed, lessThan(const Duration(seconds: 3)));
      }
    });
  });

  group('"Not this person?" left unanswered', () {
    /// The revolutionary, settled by a book of his.
    Future<_Phone> identified() async {
      final p = _Phone(
        bhagatSingh(),
        await _shelf(bhagat, 'Why I Am an Atheist'),
      );
      expect(await p.lookUp(bhagat), isNull);
      return p;
    }

    test('leaves nothing waiting and nothing in the way', () async {
      final p = await identified();
      final q = await p.choices.askAgain(
        personId: 0,
        name: bhagat,
        kind: 'author',
      );
      expect(q.options.length, greaterThan(1));
      expect(await p.choices.waiting(), isEmpty);
      expect(await p.choices.waitingOnPhone(bhagat), isNull);
      await p.choices.left(q);
      expect(await p.choices.choice(q.key), isNull);
      // another look-up goes ahead
      expect(await p.lookUp(bhagat), isNull);
      expect(p.kept.find(bhagat)!.born, '1907');
    });

    test(
      'can still be answered, and "None of these" keeps what was known',
      () async {
        final p = await identified();
        final q = await p.choices.askAgain(
          personId: 0,
          name: bhagat,
          kind: 'author',
        );
        await p.choices.answer(q, const NoneOfThese());
        expect(p.kept.find(bhagat)!.born, '1907');
        expect(await p.choices.waiting(), isEmpty);
        // and it is not asked again
        await expectLater(
          p.service.lookUp('author', bhagat),
          throwsA(
            isA<ChoiceAsked>().having((e) => e.ref.state, 'state', 'none'),
          ),
        );
      },
    );

    test(
      'after "None of these", looking again and leaving changes nothing',
      () async {
        final p = _Phone(bhagatSingh(), await _quoted(bhagat));
        final first = (await p.lookUp(bhagat, kind: 'speaker'))!;
        await p.choices.answer(first, const NoneOfThese());
        final q = await p.choices.askAgain(
          personId: 0,
          name: bhagat,
          kind: 'speaker',
        );
        await p.choices.left(q);
        expect(await p.choices.waiting(), isEmpty);
        await expectLater(
          p.service.lookUp('speaker', bhagat),
          throwsA(
            isA<ChoiceAsked>().having((e) => e.ref.state, 'state', 'none'),
          ),
        );
      },
    );

    test('a question already waiting stays waiting', () async {
      final p = _Phone(bhagatSingh(), await _quoted(bhagat));
      expect(await p.lookUp(bhagat, kind: 'speaker'), isNotNull);
      final q = await p.choices.askAgain(
        personId: 0,
        name: bhagat,
        kind: 'speaker',
        identified: true,
      );
      await p.choices.left(q);
      // the one listed is the one just asked, so asking again replaced it
      final row = (await p.choices.waiting()).single;
      expect((row.name, row.key), (bhagat, q.key));
    });
  });
}
