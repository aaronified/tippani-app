import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/anthologies/anthologies.dart';
import 'package:tippani/anthologies/offline_anthologies.dart';
import 'package:tippani/api/offline_cache.dart';
import 'package:tippani/harness/harness.dart' show passageOf;
import 'package:tippani/library/models.dart';
import 'package:tippani/settings/settings_store.dart';

import '../support/memory_library.dart';

// Anthologies with no server (ADR-0022). A reader makes and edits them where there is no signal; what they did
// shows at once from the phone's copy, and goes to the server, in the order it was done, the next time it
// answers. The server here is a small model that can be switched off; the layer under test is the real one.

/// A server that holds anthologies in memory and can be unreachable. It keeps the phone's cache the way the API
/// client does: every read it answers is remembered.
class _Server implements AnthologyService {
  _Server(this.cache);

  final OfflineCache cache;
  bool up = true;

  /// Writes get through but the reads that follow them do not.
  bool refuseReads = false;
  int _next = 100;
  final rows = <int, Map<String, Object?>>{};
  final entries = <int, List<Map<String, Object?>>>{};
  final sections = <int, List<Map<String, Object?>>>{};
  final sent = <String>[];
  Set<int> refuse = {};

  /// When set, `edit` waits for it: a request that is out while the reader goes on working.
  Completer<void>? hold;

  @override
  bool get available => true;

  @override
  bool get hasPoster => true;

  @override
  bool get hasEntryDisplay => true;

  /// The key each request was sent under, in order (null: none).
  final keys = <String?>[];

  /// The key of every create tried, whether or not the server could be reached.
  final attempts = <String?>[];
  String? _key;

  @override
  Future<T> keyed<T>(String? key, Future<T> Function() run) async {
    _key = key;
    try {
      return await run();
    } finally {
      _key = null;
    }
  }

  void _reach() {
    if (!up) {
      throw const AnthologyException('no route', unreachable: true);
    }
  }

  Map<String, Object?> _row(int id) => {
    ...rows[id]!,
    'entries': entries[id]!.length,
  };

  Future<void> _remember() async {
    await cache.write(
      '/anthologies',
      jsonEncode({
        'anthologies': [for (final id in rows.keys) _row(id)],
      }),
    );
  }

  @override
  Future<List<Anthology>> list() async {
    _reach();
    if (refuseReads) {
      throw const AnthologyException('no route', unreachable: true);
    }
    await _remember();
    return [for (final id in rows.keys) Anthology.fromJson(_row(id))];
  }

  @override
  Future<AnthologyDetail> get(int id) async {
    _reach();
    if (!rows.containsKey(id)) throw const AnthologyException('not found');
    await cache.write(
      '/anthologies/$id',
      jsonEncode({
        'anthology': _row(id),
        'entries': entries[id],
        'sections': sections[id],
      }),
    );
    return AnthologyDetail(
      Anthology.fromJson(_row(id)),
      [for (final e in entries[id]!) AnthologyEntry.fromJson(e)],
      [for (final s in sections[id]!) AnthologySection.fromJson(s)],
    );
  }

  @override
  Future<Anthology> create(String title, String intro) async {
    // the key of every attempt is recorded, including one that did not get through
    attempts.add(_key);
    _reach();
    sent.add('create $title');
    keys.add(_key);
    final id = _next++;
    rows[id] = {'id': id, 'title': title, 'intro': intro};
    entries[id] = [];
    sections[id] = [];
    return Anthology.fromJson(_row(id));
  }

  @override
  Future<void> edit(
    Anthology a, {
    required String title,
    required String intro,
  }) async {
    _reach();
    if (hold != null) await hold!.future;
    if (refuse.contains(a.id)) throw const AnthologyException('it is gone');
    sent.add('edit ${a.id} $title');
    rows[a.id]!
      ..['title'] = title
      ..['intro'] = intro;
  }

  @override
  Future<bool> add(int id, String kind, int itemId) async {
    attempts.add(_key);
    _reach();
    sent.add('add $id $kind/$itemId');
    keys.add(_key);
    entries[id]!.add({
      'kind': kind,
      'item_id': itemId,
      'position': entries[id]!.length + 1.0,
      'quote': 'from the server',
      'note': '',
      'source': '',
      'credit': '',
      'color': 'yellow',
      'language': '',
      'locator': '',
      'translation': 'What the quote says.',
      'quote_note': 'The quote\'s own note.',
    });
    return true;
  }

  @override
  Future<void> setNote(int id, String kind, int itemId, String note) async {
    _reach();
    sent.add('note $id $kind/$itemId $note');
    for (final e in entries[id]!) {
      if (e['kind'] == kind && e['item_id'] == itemId) e['note'] = note;
    }
  }

  @override
  Future<void> setEntryDisplay(
    int id,
    String kind,
    int itemId, {
    Map<String, bool?> fields = const {},
    Map<String, String?> edits = const {},
  }) async {
    _reach();
    sent.add('display $id $kind/$itemId $fields $edits');
  }

  @override
  Future<void> removeEntry(int id, String kind, int itemId) async {
    _reach();
    sent.add('remove $id $kind/$itemId');
    entries[id]!.removeWhere(
      (e) => e['kind'] == kind && e['item_id'] == itemId,
    );
  }

  @override
  Future<AnthologySection> addSection(
    int id,
    String title,
    String prose, {
    ({String kind, int itemId})? after,
  }) async {
    _reach();
    sent.add('section $id $title after ${after?.itemId}');
    keys.add(_key);
    final s = {'id': _next++, 'position': 9.0, 'title': title, 'prose': prose};
    sections[id]!.add(s);
    return AnthologySection.fromJson(s);
  }

  @override
  Future<void> editSection(
    int id,
    int sectionId,
    String title,
    String prose,
  ) async {
    _reach();
    sent.add('editSection $id/$sectionId $title');
  }

  @override
  Future<void> delete(int id) async {
    _reach();
    sent.add('delete $id');
    rows.remove(id);
  }

  @override
  Future<String> setCover(int id, Uint8List bytes, String fileName) async {
    _reach();
    sent.add('cover $id ${bytes.length} $fileName');
    return 'c.jpg';
  }

  @override
  Future<void> setFront(
    int id,
    String epigraph,
    String dedication, {
    String? description,
  }) async {
    _reach();
    sent.add('front $id ${description ?? '-'} [$epigraph|$dedication]');
    rows[id]!['epigraph'] = epigraph;
    rows[id]!['dedication'] = dedication;
    if (description != null) rows[id]!['description'] = description;
  }

  @override
  Future<String> setPoster(int id, Uint8List bytes, String fileName) async {
    _reach();
    sent.add('poster $id ${bytes.length} $fileName');
    rows[id]!['poster_path'] = 'abcdefabcdefabcd.jpg';
    return 'abcdefabcdefabcd.jpg';
  }

  @override
  Future<void> removePoster(int id) async {
    _reach();
    sent.add('poster- $id');
  }

  @override
  Future<FillResult> fill(
    int id,
    String rule, {
    bool preview = false,
    bool auto = false,
  }) async {
    _reach();
    sent.add('fill $id $rule $auto');
    return const FillResult(added: 1, matched: 1, skipped: 0, capped: false);
  }

  @override
  Future<FillVocabulary> vocabulary() async {
    _reach();
    return const FillVocabulary();
  }

  @override
  Future<ExportedFile> export(int id, {bool epub = false}) async {
    _reach();
    return ExportedFile('x.md', Uint8List(0));
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

Future<
  ({
    _Server server,
    OfflineAnthologies service,
    SettingsStore store,
    OfflineCache cache,
    List<String> discarded,
  })
>
_rig({PassageLookup? lookup}) async {
  SharedPreferences.setMockInitialValues({});
  final store = SettingsStore(
    await SharedPreferences.getInstance(),
    MemoryTokenVault(),
  );
  final cache = OfflineCache(store);
  final server = _Server(cache);
  var kept = 0;
  final discarded = <String>[];
  final service = OfflineAnthologies(
    server,
    cache,
    store,
    lookup: lookup,
    keepPicture: (bytes, name) async =>
        '${(kept++).toRadixString(16).padLeft(16, '0')}.jpg',
    discardPicture: (name) async => discarded.add(name),
  );
  return (
    server: server,
    service: service,
    store: store,
    cache: cache,
    discarded: discarded,
  );
}

void main() {
  test(
    'an anthology made with no server is there at once and goes up later',
    () async {
      final r = await _rig();
      r.server.up = false;
      final made = await r.service.create('Proverbs', 'Ones I like');
      expect(made.id, lessThan(0), reason: 'not on the server yet');
      expect((await r.service.list()).map((a) => a.title), ['Proverbs']);
      expect(r.service.pending.value, 1);

      r.server.up = true;
      expect(await r.service.flush(), 1);
      expect(r.server.sent, ['create Proverbs']);
      final all = await r.service.list();
      expect(all.single.id, greaterThan(0));
      expect(all.single.title, 'Proverbs');
      expect(r.service.pending.value, 0);
    },
  );

  test(
    'changes made to it while it is still only here follow it to its real id',
    () async {
      final r = await _rig();
      r.server.up = false;
      final made = await r.service.create('Draft', '');
      await r.service.edit(made, title: 'Final', intro: 'Done');
      await r.service.add(made.id, 'book', 7);
      await r.service.addSection(made.id, 'Part one', '');
      final open = await r.service.get(made.id);
      expect(open.anthology.title, 'Final');
      expect(open.entries.single.itemId, 7);
      expect(open.sections.single.title, 'Part one');

      r.server.up = true;
      expect(await r.service.flush(), 4);
      expect(r.server.sent, [
        'create Draft',
        'edit 100 Final',
        'add 100 book/7',
        'section 100 Part one after null',
      ]);
      expect((await r.service.get(100)).entries.single.itemId, 7);
    },
  );

  test(
    'a passage added with no server shows its words when the phone knows them',
    () async {
      final r = await _rig(
        lookup: (kind, id) async => kind == 'utterance' && id == 3
            ? {'quote': 'Well begun is half done.'}
            : null,
      );
      r.server.up = true;
      final made = await r.service.create('Proverbs', '');
      await r.service.list();
      r.server.up = false;
      await r.service.add(made.id, 'utterance', 3);
      final open = await r.service.get(made.id);
      expect(open.entries.single.quote, 'Well begun is half done.');
      expect(
        await r.service.add(made.id, 'utterance', 3),
        isFalse,
        reason: 'already in it',
      );
    },
  );

  test('an older quote added with no server shows its words, however many quotes are newer', () async {
    // the phone's own library, as the app wires it: three hundred quotes, the one added the oldest of them
    final lib = MemoryLibrary();
    final old = await lib.addQuote(
      QuoteDraft(text: 'Well begun is half done.', notedAt: DateTime.utc(2001)),
    );
    await lib.setQuoteServerId(old.id, 3);
    for (var i = 0; i < 300; i++) {
      await lib.addQuote(
        QuoteDraft(text: 'newer $i', notedAt: DateTime.utc(2020, 1, 1, 0, i)),
      );
    }
    final r = await _rig(lookup: (kind, id) => passageOf(lib, kind, id));
    r.server.up = true;
    final made = await r.service.create('Proverbs', '');
    await r.service.list();
    r.server.up = false;
    await r.service.add(made.id, 'utterance', 3);
    final open = await r.service.get(made.id);
    expect(open.entries.single.quote, 'Well begun is half done.');
  });

  test(
    'notes and removals made with no server are applied here and sent in order',
    () async {
      final r = await _rig();
      final made = await r.service.create('Proverbs', '');
      await r.service.add(made.id, 'book', 1);
      await r.service.add(made.id, 'book', 2);
      await r.service.get(made.id);
      r.server.up = false;
      await r.service.setNote(made.id, 'book', 1, 'my favourite');
      await r.service.removeEntry(made.id, 'book', 2);
      final open = await r.service.get(made.id);
      expect(open.entries.map((e) => e.itemId), [1]);
      expect(open.entries.single.note, 'my favourite');

      r.server.up = true;
      await r.service.flush();
      expect(r.server.sent.sublist(3), [
        'note ${made.id} book/1 my favourite',
        'remove ${made.id} book/2',
      ]);
    },
  );

  test('what a passage shows and says is changed here with no server, kept apart from the quote, and sent in order', () async {
    final r = await _rig();
    final made = await r.service.create('Poems', '');
    await r.service.add(made.id, 'book', 1);
    await r.service.get(made.id);
    r.server.up = false;
    await r.service.setEntryDisplay(
      made.id,
      'book',
      1,
      fields: {'translation': true},
      edits: {'translation': 'A fearless mind.', 'note': 'My own words.'},
    );
    var e = (await r.service.get(made.id)).entries.single;
    expect(e.translation, 'A fearless mind.');
    expect(e.quoteNote, 'My own words.');
    expect(e.fields, {'translation': true});
    expect(e.originals, {
      'translation': 'What the quote says.',
      'note': 'The quote\'s own note.',
    });

    // put back: the quote's own words return and the restatement is forgotten
    await r.service.setEntryDisplay(
      made.id,
      'book',
      1,
      edits: {'translation': null, 'note': null},
    );
    e = (await r.service.get(made.id)).entries.single;
    expect(e.translation, 'What the quote says.');
    expect(e.quoteNote, 'The quote\'s own note.');
    expect(e.edits, isEmpty);

    r.server.up = true;
    await r.service.flush();
    expect(r.server.sent.where((s) => s.startsWith('display')), [
      'display ${made.id} book/1 {translation: true} {translation: A fearless mind., note: My own words.}',
      'display ${made.id} book/1 {} {translation: null, note: null}',
    ]);
  });

  test('a change made online waits behind changes already waiting', () async {
    final r = await _rig();
    final made = await r.service.create('A', '');
    r.server.up = false;
    await r.service.setNote(made.id, 'book', 1, 'first');
    r.server.up = true;
    await r.service.setNote(made.id, 'book', 1, 'second');
    expect(r.server.sent.where((s) => s.startsWith('note')), [
      'note ${made.id} book/1 first',
      'note ${made.id} book/1 second',
    ]);
    expect(r.service.pending.value, 0);
  });

  test(
    'a change the server refuses is dropped and the ones behind it still go',
    () async {
      final r = await _rig();
      final a = await r.service.create('A', '');
      final b = await r.service.create('B', '');
      r.server.up = false;
      await r.service.edit(a, title: 'A2', intro: '');
      await r.service.edit(b, title: 'B2', intro: '');
      r.server.up = true;
      r.server.refuse = {a.id};
      await r.service.flush();
      expect(r.server.sent.where((s) => s.startsWith('edit')), [
        'edit ${b.id} B2',
      ]);
      expect(r.service.problems.value, ['it is gone']);
      expect(r.service.pending.value, 0);
    },
  );

  test('a count of what a fill would find, and an EPUB, need the server and say so instead of queueing', () async {
    final r = await _rig();
    r.server.up = false;
    final made = await r.service.create('Draft', '');
    await expectLater(
      r.service.fill(made.id, 'tag:x', preview: true),
      throwsA(isA<AnthologyException>()),
    );
    expect(r.service.pending.value, 1, reason: 'only the creation waits');
  });

  test('the queue survives the app closing', () async {
    final r = await _rig();
    r.server.up = false;
    await r.service.create('Kept', '');
    final again = OfflineAnthologies(r.server, OfflineCache(r.store), r.store);
    expect(again.pending.value, 1);
    r.server.up = true;
    expect(await again.flush(), 1);
    expect(r.server.sent, ['create Kept']);
  });

  test('a change made while a send is out is kept, not written over', () async {
    final r = await _rig();
    final a = await r.service.create('A', '');
    r.server.up = false;
    await r.service.edit(a, title: 'A2', intro: '');
    await r.service.setNote(a.id, 'book', 1, 'first');
    r.server.up = true;
    r.server.hold = Completer<void>();
    final flushing = r.service.flush();
    await Future<void>.delayed(const Duration(milliseconds: 10));
    // the edit is out; the reader goes on working
    r.server.up = false;
    await r.service.setNote(a.id, 'book', 1, 'second');
    r.server.up = true;
    r.server.hold!.complete();
    await flushing;
    await r.service.flush();
    expect(r.server.sent.where((x) => x.startsWith('note')), [
      'note ${a.id} book/1 first',
      'note ${a.id} book/1 second',
    ]);
    expect(r.service.pending.value, 0);
  });

  test('a screen opened before the anthology was sent goes on working with its temporary id', () async {
    final r = await _rig();
    r.server.up = false;
    final made = await r.service.create('Draft', '');
    final tmp = made.id;
    r.server.up = true;
    await r.service.flush();
    // the screen still holds the temporary id: it reads, edits and adds through it
    final open = await r.service.get(tmp);
    expect(open.anthology.id, greaterThan(0));
    await r.service.edit(
      Anthology.fromJson({...made.raw}),
      title: 'Final',
      intro: '',
    );
    await r.service.add(tmp, 'book', 9);
    expect(r.server.rows[open.anthology.id]!['title'], 'Final');
    expect(r.server.entries[open.anthology.id]!.single['item_id'], 9);
    // and the next anthology made with no server does not reuse its temporary id
    r.server.up = false;
    final next = await r.service.create('Another', '');
    expect(next.id, isNot(tmp));
  });

  test(
    'a heading added with no server is sent after the passage it was put after',
    () async {
      final r = await _rig();
      final a = await r.service.create('A', '');
      await r.service.get(a.id);
      r.server.up = false;
      await r.service.addSection(
        a.id,
        'Part two',
        '',
        after: (kind: 'book', itemId: 4),
      );
      r.server.up = true;
      await r.service.flush();
      expect(r.server.sent.last, 'section ${a.id} Part two after 4');
    },
  );

  test(
    'a section made with no server is edited and removed under its real id',
    () async {
      final r = await _rig();
      final a = await r.service.create('A', '');
      r.server.up = false;
      final s = await r.service.addSection(a.id, 'Part one', '');
      await r.service.editSection(a.id, s.id, 'Part one, renamed', 'prose');
      r.server.up = true;
      await r.service.flush();
      final real = r.server.sections[a.id]!.single['id'];
      expect(r.server.sent.last, 'editSection ${a.id}/$real Part one, renamed');
    },
  );

  test(
    'a cover picture and a fill made with no server are queued and sent',
    () async {
      final r = await _rig();
      final a = await r.service.create('A', '');
      await r.service.get(a.id);
      r.server.up = false;
      await r.service.setCover(
        a.id,
        Uint8List.fromList([1, 2, 3]),
        'poster.jpg',
      );
      await r.service.fill(a.id, 'tag:proverb', auto: true);
      expect(r.service.pending.value, 2);
      r.server.up = true;
      await r.service.flush();
      expect(r.server.sent.sublist(r.server.sent.length - 2), [
        'cover ${a.id} 3 poster.jpg',
        'fill ${a.id} tag:proverb true',
      ]);
    },
  );

  test('a description made with no server shows at once, and it and a poster are sent in order', () async {
    final r = await _rig();
    final a = await r.service.create('A', '');
    await r.service.get(a.id);
    r.server.up = false;
    await r.service.setFront(a.id, '', '', description: 'Written on a train.');
    // an edit that names no description leaves the one just written
    await r.service.setFront(a.id, 'E', '');
    await r.service.setPoster(a.id, Uint8List.fromList([1, 2]), 'wide.jpg');
    expect(
      (await r.service.get(a.id)).anthology.description,
      'Written on a train.',
    );
    expect(r.service.pending.value, 3);
    r.server.up = true;
    await r.service.flush();
    expect(r.server.sent.sublist(r.server.sent.length - 3), [
      'front ${a.id} Written on a train. [|]',
      'front ${a.id} - [E|]',
      'poster ${a.id} 2 wide.jpg',
    ]);
  });

  test('a front-matter change made with no server does not write over a piece edited on the web meanwhile', () async {
    final r = await _rig();
    final a = await r.service.create('A', '');
    r.server.rows[a.id]!['epigraph'] = 'Old epigraph.';
    await r.service.get(a.id);
    r.server.up = false;
    await r.service.setFront(a.id, 'Old epigraph.', 'For R.');
    r.server.rows[a.id]!['epigraph'] = 'Edited on the web.';
    r.server.up = true;
    await r.service.flush();
    expect(r.server.sent.last, 'front ${a.id} - [Edited on the web.|For R.]');
  });

  test('a picture chosen with no server shows at once, and choosing again replaces the upload that waits', () async {
    final r = await _rig();
    final a = await r.service.create('A', '');
    await r.service.get(a.id);
    r.server.up = false;
    final first = await r.service.setPoster(
      a.id,
      Uint8List.fromList([1]),
      'one.jpg',
    );
    expect(first, matches(RegExp(r'^[0-9a-f]{16}\.jpg$')));
    expect((await r.service.get(a.id)).anthology.posterPath, first);

    final second = await r.service.setPoster(
      a.id,
      Uint8List.fromList([1, 2]),
      'two.jpg',
    );
    expect(second, isNot(first));
    expect((await r.service.get(a.id)).anthology.posterPath, second);
    expect(r.service.pending.value, 1, reason: 'one upload waits, not two');

    r.server.up = true;
    await r.service.flush();
    expect(r.server.sent.where((s) => s.startsWith('poster')), [
      'poster ${a.id} 2 two.jpg',
    ]);
    expect(
      (await r.service.get(a.id)).anthology.posterPath,
      'abcdefabcdefabcd.jpg',
      reason:
          'the server\'s name replaces the local one once it has the picture',
    );
  });

  test('a create tried live and then queued is replayed under the key it was tried with', () async {
    final r = await _rig();
    r.server.up = false;
    final made = await r.service.create('Draft', '');
    await r.service.addSection(made.id, 'Heading', '');
    expect(
      r.server.keys,
      isEmpty,
      reason: 'nothing got through while it was out of reach',
    );
    final tried = r.server.attempts.single;
    expect(tried, isNotNull);

    r.server.up = true;
    await r.service.flush();
    expect(r.server.keys, hasLength(2));
    expect(
      r.server.keys.first,
      tried,
      reason: 'the replay carries the key of the attempt whose reply may have been lost',
    );
    expect(
      r.server.keys.toSet(),
      hasLength(2),
      reason: 'each change has its own key',
    );

    final online = await r.service.create('Online', '');
    expect(online.title, 'Online');
    expect(
      r.server.keys.last,
      isNotNull,
      reason: 'a change sent at once carries a key too',
    );
  });

  test('a kept picture is removed once it is uploaded or replaced, and replacing one anthology\'s leaves another\'s', () async {
    final r = await _rig();
    final a = await r.service.create('A', '');
    final b = await r.service.create('B', '');
    await r.service.get(a.id);
    await r.service.get(b.id);
    r.server.up = false;
    final first = await r.service.setPoster(
      a.id,
      Uint8List.fromList([1]),
      'one.jpg',
    );
    final other = await r.service.setPoster(
      b.id,
      Uint8List.fromList([2]),
      'two.jpg',
    );
    final second = await r.service.setPoster(
      a.id,
      Uint8List.fromList([3]),
      'three.jpg',
    );
    expect(r.discarded, [
      first,
    ], reason: 'only the replaced picture of the same anthology goes');
    expect(r.service.pending.value, 2, reason: 'one upload for each anthology');

    r.server.up = true;
    await r.service.flush();
    expect(r.server.sent.where((s) => s.startsWith('poster')), [
      'poster ${b.id} 1 two.jpg',
      'poster ${a.id} 1 three.jpg',
    ]);
    expect(r.discarded.toSet(), {
      first,
      other,
      second,
    }, reason: 'uploaded pictures are removed from the phone');
  });

  test('a passage added live and then queued is replayed under the key it was tried with', () async {
    final r = await _rig();
    final made = await r.service.create('A', '');
    await r.service.get(made.id);
    r.server.attempts.clear();
    r.server.keys.clear();
    r.server.up = false;
    await r.service.add(made.id, 'book', 1);
    final tried = r.server.attempts.single;
    expect(tried, isNotNull);
    r.server.up = true;
    await r.service.flush();
    expect(
      r.server.keys,
      [tried],
      reason:
          'the replay repeats the key of the attempt that may have been lost',
    );
  });

  test('an uploaded cover is removed from the phone, but only once the screens read the server\'s name for it', () async {
    final r = await _rig();
    final a = await r.service.create('A', '');
    await r.service.get(a.id);
    r.server.up = false;
    final local = await r.service.setCover(
      a.id,
      Uint8List.fromList([1]),
      'c.jpg',
    );
    r.server.up = true;
    r.server.refuseReads = true;
    await r.service.flush();
    expect(r.server.sent.where((s) => s.startsWith('cover')), hasLength(1));
    expect(
      r.discarded,
      isEmpty,
      reason: 'the kept copy still names the local file, so it is still drawn',
    );

    r.server.refuseReads = false;
    await r.service.flush();
    expect(r.discarded, [
      local,
    ], reason: 'removed once a read of the server succeeds');
  });

  test(
    'a Markdown export with no server is made from the phone\'s copy',
    () async {
      final r = await _rig();
      final a = await r.service.create('Proverbs', 'Ones I like');
      await r.service.add(a.id, 'book', 1);
      await r.service.get(a.id);
      r.server.up = false;
      final file = await r.service.export(a.id);
      final text = utf8.decode(file.bytes);
      expect(file.name, 'Proverbs.md');
      expect(text, contains('# Proverbs'));
      expect(text, contains('Ones I like'));
      await expectLater(
        r.service.export(a.id, epub: true),
        throwsA(isA<AnthologyException>()),
      );
    },
  );

  test('unpairing (the cache is cleared) forgets what waited, so it is never sent to another account', () async {
    final r = await _rig();
    r.server.up = false;
    await r.service.create('Draft', '');
    expect(r.service.pending.value, 1);
    await r.cache.clear();
    expect(r.service.pending.value, 0);
    r.server.up = true;
    expect(await r.service.flush(), 0);
    expect(r.server.sent, isEmpty);
  });
}
