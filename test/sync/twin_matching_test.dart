// Twin matching: a work or quote the phone never sent, that the server already holds, is linked to the server's copy
// instead of being sent (push) or brought down (pull) a second time.
//
// This file knows the old matching rule itself, written out below as the oracle: every pair compared, the first match
// in list order taken. It has to, because what is under test is that the indexed matching finds EXACTLY the twins the
// pairwise one did, over libraries no one would write out by hand, and nothing on a screen says which row was paired
// with which. Everything else it asserts is what the server was sent and what the library holds afterwards.

import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/app_controller.dart';
import 'package:tippani/harness/app_log.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/settings/settings_store.dart';
import 'package:tippani/sync/fingerprint.dart';
import 'package:tippani/sync/pull_sync.dart';
import 'package:tippani/sync/push_sync.dart';

import '../support/fake_server.dart';
import '../support/memory_library.dart';

class Rig {
  Rig(this.server, this.lib, this.controller)
    : push = PushSync(lib, controller),
      pull = PullSync(lib, controller);
  final FakeServer server;
  final MemoryLibrary lib;
  final AppController controller;
  final PushSync push;
  final PullSync pull;
}

Future<Rig> rig() async {
  SharedPreferences.setMockInitialValues({
    'server_url': 'https://q.example.org',
  });
  final server = FakeServer();
  final store = SettingsStore(
    await SharedPreferences.getInstance(),
    MemoryTokenVault(),
  );
  final controller = AppController(
    store,
    clientFactory: server.factory,
    log: AppLog(),
  );
  await controller.load();
  await controller.pair('ABCD2345', 'My Android phone');
  return Rig(server, MemoryLibrary(), controller);
}

/// Server ids the test seeds start here, well clear of the ids the fake gives what it is sent.
const seeded = 1000000;

const _titles = [
  'Dune',
  ' dune ',
  'DUNE',
  'Walden',
  'walden  ',
  'The Road',
  'the   road',
  'Emma',
  'It',
  '',
  '   ',
];

/// The titles a server can hold: it refuses a work with none.
final _named = [
  for (final t in _titles)
    if (t.trim().isNotEmpty) t,
];
const _creators = ['Herbert', 'herbert ', 'Thoreau', '', ' ', 'Austen'];
const _words = [
  'Simplify.',
  'simplify. ',
  'SIMPLIFY.',
  'Fear is the mind-killer.',
  'fear  is the mind-killer.',
  'All happy families.',
  '',
];

T pick<T>(Random r, List<T> l) => l[r.nextInt(l.length)];

WorkKind bookKind(Random r) => pick(r, [WorkKind.book, WorkKind.other]);
WorkKind screenKind(Random r) =>
    pick(r, [WorkKind.film, WorkKind.show, WorkKind.game]);

/// The server row for a work, in the shape `/books` and `/movies` list it.
Map<String, Object?> serverWork(Realm realm, String title, String creator) =>
    realm == Realm.screen
    ? {'title': title, 'director': creator, 'media_type': 'movie'}
    : {'title': title, 'author': creator};

/// THE ORACLE: the push's twin search as it was, every server work compared with every phone work.
Map<int, int> pushOracle(
  List<Work> unsynced,
  Map<Realm, List<Map<String, Object?>>> theirs,
  Set<(Realm, int)> taken,
) {
  final out = <int, int>{};
  final used = {...taken};
  for (final w in unsynced) {
    final realm = realmOfKind(w.kind);
    for (final row in theirs[realm]!) {
      final sf = serverWorkFields(row, realm);
      if (!used.contains((realm, row['id']! as int)) &&
          sameWork(
            w.title,
            w.creator,
            sf['title']! as String,
            sf['creator']! as String,
          )) {
        out[w.id] = row['id']! as int;
        used.add((realm, row['id']! as int));
        break;
      }
    }
  }
  return out;
}

/// THE ORACLE: the pull's twin search for works as it was.
Map<int, int> pullWorksOracle(
  List<Work> all,
  Map<Realm, List<Map<String, Object?>>> theirs,
) {
  final local = {
    for (final w in all)
      if (w.serverId != null) (realmOfKind(w.kind), w.serverId!),
  };
  final unlinked = [
    for (final w in all)
      if (w.serverId == null) w,
  ];
  final out = <int, int>{};
  for (final realm in [Realm.book, Realm.screen]) {
    for (final row in theirs[realm]!) {
      final id = row['id']! as int;
      if (local.contains((realm, id))) continue;
      final sf = serverWorkFields(row, realm);
      final twin = unlinked
          .where(
            (u) =>
                realmOfKind(u.kind) == realm &&
                sameWork(
                  u.title,
                  u.creator,
                  sf['title']! as String,
                  sf['creator']! as String,
                ),
          )
          .firstOrNull;
      if (twin != null) {
        unlinked.remove(twin);
        out[twin.id] = id;
      }
    }
  }
  return out;
}

/// THE ORACLE: the pull's twin search for quotes as it was. [work] finds the phone's work for a server row's parent.
Map<int, int> pullQuotesOracle(
  List<Quote> all,
  Map<Realm, List<Map<String, Object?>>> rows,
  Work? Function(Realm realm, int? parent) work,
) {
  final unlinked = [
    for (final q in all)
      if (q.serverId == null) q,
  ];
  final out = <int, int>{};
  for (final realm in Realm.values) {
    for (final row in rows[realm]!) {
      final sf = serverQuoteFields(row, realm);
      final parent = (row['book_id'] ?? row['movie_id']) as int?;
      final w = work(realm, parent);
      if ((sf['text']! as String).isEmpty ||
          (realm != Realm.loose && w == null)) {
        continue;
      }
      final twin = unlinked
          .where(
            (u) =>
                u.workId == w?.id && sameWords(u.text, sf['text']! as String),
          )
          .firstOrNull;
      if (twin != null) {
        unlinked.remove(twin);
        out[twin.id] = row['id']! as int;
      }
    }
  }
  return out;
}

/// What the server lists now, by realm, as the sync reads it.
Map<Realm, List<Map<String, Object?>>> serverWorks(FakeServer s) => {
  Realm.book: [...?s.created['/books']],
  Realm.screen: [...?s.created['/movies']],
};

void main() {
  var found = 0, foundQuotes = 0;
  group('the same twins as comparing every pair', () {
    for (var seed = 1; seed <= 12; seed++) {
      test(
        'a push links the works the server already has (seed $seed)',
        () async {
          final rnd = Random(seed);
          final r = await rig();
          var sid = seeded;
          // the server's works, some of which the phone already holds
          for (var i = 0; i < 40; i++) {
            final realm = rnd.nextBool() ? Realm.book : Realm.screen;
            r.server.seed(
              realm == Realm.book ? '/books' : '/movies',
              serverWork(realm, pick(rnd, _titles), pick(rnd, _creators)),
              id: sid++,
            );
          }
          final theirs = serverWorks(r.server);
          // a few already linked: they are not anyone's twin
          for (var i = 0; i < 5; i++) {
            final realm = rnd.nextBool() ? Realm.book : Realm.screen;
            if (theirs[realm]!.isEmpty) continue;
            final row = pick(rnd, theirs[realm]!);
            final w = await r.lib.addWork(
              WorkDraft(
                title: 'Linked $i',
                kind: realm == Realm.book ? bookKind(rnd) : screenKind(rnd),
              ),
            );
            await r.lib.setWorkServerId(w.id, row['id']! as int);
          }
          for (var i = 0; i < 30; i++) {
            final title = pick(rnd, _titles);
            await r.lib.addWork(
              WorkDraft(
                // a title the server refuses would stop nothing, but an empty one is not a work the form makes
                title: title.trim().isEmpty ? 'Alone $i' : title,
                kind: rnd.nextBool() ? bookKind(rnd) : screenKind(rnd),
                creator: pick(rnd, _creators),
              ),
            );
          }
          final unsynced = await r.lib.unsyncedWorks();
          final expected = pushOracle(unsynced, theirs, {
            for (final w in await r.lib.works())
              if (w.serverId != null) (realmOfKind(w.kind), w.serverId!),
          });

          await r.push.push();

          final got = <int, int>{
            for (final w in unsynced)
              if ((await r.lib.work(w.id))!.serverId case final s?
                  when s >= seeded)
                w.id: s,
          };
          expect(got, expected);
          found += expected.length;
          // and what had no twin went up as new
          final sent =
              r.server.created['/books']!.length +
              (r.server.created['/movies']?.length ?? 0) -
              theirs[Realm.book]!.length -
              theirs[Realm.screen]!.length;
          expect(sent, unsynced.length - expected.length);
        },
      );

      test(
        'a pull links the works and quotes the phone already has (seed $seed)',
        () async {
          final rnd = Random(seed * 7919);
          final r = await rig();
          var sid = seeded;
          // works on both sides, linked, for the quotes to hang on
          final linked = <(Realm, int), Work>{};
          for (var i = 0; i < 4; i++) {
            final realm = i.isEven ? Realm.book : Realm.screen;
            final id = r.server.seed(
              realm == Realm.book ? '/books' : '/movies',
              serverWork(realm, 'Shared $i', 'Someone'),
              id: sid++,
            );
            final w = await r.lib.addWork(
              WorkDraft(
                title: 'Shared $i',
                creator: 'Someone',
                kind: realm == Realm.book ? WorkKind.book : WorkKind.film,
              ),
            );
            await r.lib.setWorkServerId(w.id, id);
            linked[(realm, id)] = (await r.lib.work(w.id))!;
          }
          // the server's other works, and the phone's never-sent ones
          for (var i = 0; i < 40; i++) {
            final realm = rnd.nextBool() ? Realm.book : Realm.screen;
            r.server.seed(
              realm == Realm.book ? '/books' : '/movies',
              serverWork(realm, pick(rnd, _named), pick(rnd, _creators)),
              id: sid++,
            );
          }
          for (var i = 0; i < 30; i++) {
            final title = pick(rnd, _titles);
            await r.lib.addWork(
              WorkDraft(
                title: title.trim().isEmpty ? 'Alone $i' : title,
                kind: rnd.nextBool() ? bookKind(rnd) : screenKind(rnd),
                creator: pick(rnd, _creators),
              ),
            );
          }
          // quotes: the server's, on the shared works and standalone, and the phone's never sent
          final shared = linked.entries.toList();
          for (var i = 0; i < 50; i++) {
            final which = rnd.nextInt(shared.length + 1);
            final text = pick(rnd, _words);
            if (which == shared.length) {
              r.server.seed('/quotes', {
                'quote': text,
                'speaker': '',
                'color': 'yellow',
              }, id: sid++);
            } else {
              final (realm, work) = shared[which].key;
              r.server.seed(
                realm == Realm.book ? '/annotations' : '/dialogues',
                {
                  realm == Realm.book ? 'book_id' : 'movie_id': work,
                  'quote': text,
                  'color': 'yellow',
                },
                id: sid++,
              );
            }
          }
          for (var i = 0; i < 40; i++) {
            final which = rnd.nextInt(shared.length + 1);
            final text = pick(rnd, _words);
            await r.lib.addQuote(
              QuoteDraft(
                text: text.trim().isEmpty ? 'Alone $i.' : text,
                workId: which == shared.length ? null : shared[which].value.id,
                notedAt: DateTime.utc(2026, 1, 1).add(Duration(hours: i % 7)),
              ),
            );
          }
          final allWorks = await r.lib.works();
          final allQuotes = await r.lib.quotes();
          final rows = {
            Realm.book: [...?r.server.created['/annotations']],
            Realm.screen: [...?r.server.created['/dialogues']],
            Realm.loose: [...?r.server.created['/quotes']],
          };
          final worksExpected = pullWorksOracle(
            allWorks,
            serverWorks(r.server),
          );
          final quotesExpected = pullQuotesOracle(
            allQuotes,
            rows,
            (realm, parent) => parent == null ? null : linked[(realm, parent)],
          );

          await r.pull.sync();

          final worksGot = <int, int>{
            for (final w in allWorks)
              if (w.serverId == null)
                if ((await r.lib.work(w.id))!.serverId case final s?
                    when s >= seeded)
                  w.id: s,
          };
          final quotesGot = <int, int>{
            for (final q in allQuotes)
              if (q.serverId == null)
                if ((await r.lib.quote(q.id))!.serverId case final s?
                    when s >= seeded)
                  q.id: s,
          };
          expect(worksGot, worksExpected);
          expect(quotesGot, quotesExpected);
          found += worksExpected.length;
          foundQuotes += quotesExpected.length;
          // nothing that found a twin came down a second time
          expect(
            (await r.lib.works()).length,
            allWorks.length +
                serverWorks(r.server).values.expand((l) => l).length -
                linked.length -
                worksExpected.length,
          );
        },
      );
    }
  });

  test(
    'the libraries above had twins to find, so the comparisons meant something',
    () {
      expect(found, greaterThan(100));
      expect(foundQuotes, greaterThan(50));
    },
  );

  group('at the size of a real library', () {
    // The pairwise search took 55 seconds for this on a desktop, with no frame drawn in between: every one of a
    // thousand works was compared with every one of ten thousand, building two regular expressions a comparison.
    test('a push of a thousand new works against ten thousand on the server takes seconds, and finds every twin', () async {
      final r = await rig();
      for (var i = 0; i < 10000; i++) {
        r.server.seed('/books', {
          'title': 'Book number $i',
          'author': 'Author ${i % 97}',
        }, id: seeded + i);
      }
      // every other one is already on the server
      for (var i = 0; i < 1000; i++) {
        await r.lib.addWork(
          WorkDraft(
            title: i.isEven ? 'book  NUMBER ${i * 10}' : 'Only here $i',
            creator: i.isEven ? 'author ${(i * 10) % 97}' : '',
          ),
        );
      }
      final watch = Stopwatch()..start();
      final result = await r.push.push();
      watch.stop();
      expect(result.worksSent, 500);
      final linked = [
        for (final w in await r.lib.works())
          if (w.serverId != null && w.serverId! >= seeded) w,
      ];
      expect(linked, hasLength(500));
      expect(
        watch.elapsed,
        lessThan(const Duration(seconds: 5)),
        reason: 'took ${watch.elapsed}',
      );
    }, timeout: const Timeout(Duration(minutes: 3)));

    test('a pull of ten thousand works onto a thousand never sent takes seconds, and finds every twin', () async {
      final r = await rig();
      for (var i = 0; i < 10000; i++) {
        r.server.seed('/books', {
          'title': 'Book number $i',
          'author': 'Author ${i % 97}',
        }, id: seeded + i);
      }
      for (var i = 0; i < 1000; i++) {
        await r.lib.addWork(
          WorkDraft(
            title: i.isEven ? 'book  NUMBER ${i * 10}' : 'Only here $i',
            creator: i.isEven ? 'author ${(i * 10) % 97}' : '',
          ),
        );
      }
      final watch = Stopwatch()..start();
      final result = await r.pull.sync();
      watch.stop();
      expect(result.linked, 500);
      expect(result.worksAdded, 9500);
      expect(await r.lib.works(), hasLength(10500));
      expect(
        watch.elapsed,
        lessThan(const Duration(seconds: 5)),
        reason: 'took ${watch.elapsed}',
      );
    }, timeout: const Timeout(Duration(minutes: 3)));
  });
}
