import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tippani/account/account_service.dart';
import 'package:tippani/app_controller.dart';
import 'package:tippani/harness/harness.dart';
import 'package:tippani/l10n/l10n.dart';
import 'package:tippani/listen/listen_kit.dart';
import 'package:tippani/listen/player/listen_controller.dart';
import 'package:tippani/listen/player/listen_prefs.dart';
import 'package:tippani/metadata/supplier_keys.dart';
import 'package:tippani/screens/settings/catalogue.dart';
import 'package:tippani/screens/settings/settings_doors.dart';
import 'package:tippani/settings/preference_scope.dart';
import 'package:tippani/settings/settings_search.dart';
import 'package:tippani/settings/settings_store.dart';
import 'package:tippani/tools/koreader_service.dart';

import '../support/fake_abs.dart';
import '../support/fake_admin.dart';
import '../support/fake_checks.dart';
import '../support/fake_console.dart';
import '../support/fake_listen.dart';
import '../support/fake_metadata.dart';
import '../support/fake_preferences.dart';
import '../support/fake_server.dart';
import '../support/fake_tippani.dart';
import '../support/fake_sources.dart';
import '../support/fake_tools.dart';
import '../support/memory_library.dart';

// The search of Settings, over the app's real words and synonyms in an FTS5 table (ADR-0162). It knows the ids the
// search answers with and the files the words come from: what a reader types and which setting comes back is the thing
// under test, and nothing on a screen lists every setting at once.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  late SettingsSynonyms synonyms;
  late Map<String, String> bengali;

  setUpAll(() async {
    databaseFactory = databaseFactoryFfi;
    synonyms = SettingsSynonyms.parse(
      File(SettingsSynonyms.asset).readAsStringSync(),
    );
    bengali = await bundledBengali();
  });

  /// The index over everything an administrator with every service on a paired phone can reach.
  Future<SettingsIndex> index(WidgetTester t) async {
    SharedPreferences.setMockInitialValues({'server_url': 'https://q.example'});
    final server = FakeServer(admin: true, revision: 19);
    final store = SettingsStore(
      await SharedPreferences.getInstance(),
      MemoryTokenVault(),
    );
    final c = AppController(store, clientFactory: server.factory);
    late SettingsIndex built;
    late BuildContext context;
    await t.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (b) {
            context = b;
            return const SizedBox();
          },
        ),
      ),
    );
    await t.runAsync(() async {
      await c.load();
      await c.refresh();
      await c.pair('ABCD2345', 'My phone');
      final abs = await connectedAbs(FakeAbs(), account: 'phone');
      final player = ListenController(FakeListenBackend());
      final kit = ListenKit(
        abs: abs.account,
        player: player,
        prefs: ListenPrefs(scope: PreferenceScope(), player: player),
      );
      final doors = SettingsDoors(
        controller: c,
        onTakeTour: () {},
        harness: Harness.fake(
          store,
          controller: c,
          library: MemoryLibrary(),
          imports: FakeImports(),
          checks: FakeChecks(),
          prefs: FakePreferences(),
          account: PairedAccount(c),
          contextRules: PairedContextRules(c),
          metadata: FakeMetadata(),
          keys: SupplierKeys(c, MemoryKeyVault()),
          sources: FakeSources(),
          peopleConsole: FakeConsole(),
          admin: FakeAdmin(),
          tools: FakeTools(),
          koreader: PairedKoreader(c),
          listen: kit,
        ),
      );
      built = await buildSettingsIndex(
        settingsCatalogue(doors, context),
        synonyms: synonyms,
        bengali: bengali,
        current: (token) => context.tr(token),
      );
    });
    addTearDown(() => t.runAsync(built.close));
    return built;
  }

  Future<List<String>> ask(
    WidgetTester t,
    SettingsIndex i,
    String words,
  ) async => (await t.runAsync(() => i.search(words)))!;

  testWidgets('the words are searched by FTS5', (t) async {
    expect((await index(t)).indexed, isTrue);
  });

  testWidgets(
    'every problem offered, in both languages, lands on its setting',
    (t) async {
      final i = await index(t);
      const lands = [
        'sync_now',
        'text_size',
        'car_left',
        'password',
        'backup_phone',
        'lookups',
        'light_dark',
        'bin',
      ];
      expect(synonyms.concerns, hasLength(lands.length));
      for (var n = 0; n < lands.length; n++) {
        for (final language in ['en', 'bn']) {
          final words = synonyms.concerns[n][language]!;
          expect((await ask(t, i, words)).first, lands[n], reason: words);
        }
      }
    },
  );

  testWidgets('either language finds a setting by the words people use', (
    t,
  ) async {
    final i = await index(t);
    const near = {
      // English, the name or a word for it
      'duplicates': 'duplicates',
      'wifi': 'wifi',
      'sleep timer': 'fade',
      'font': 'text_size',
      'paper': 'material',
      'dark': 'light_dark',
      'unpair': 'disconnect',
      'notification': 'alerts',
      'trash': 'bin',
      'koreader': 'ereaders',
      'mirror': 'abs',
      'transcribe': 'clips',
      // Bengali, typed with an English screen; two letters are enough
      'রং': 'app_colours',
      'গাড়ি': 'car_left',
      'ঘুম': 'fade',
      'ডাউনলোড': 'wifi',
      'পাসওয়ার্ড': 'password',
      'বিজ্ঞপ্তি': 'alerts',
      'ভাষা': 'language',
      'অভিধান': 'dictionaries',
      'ট্যাগ': 'tags',
      'আপডেট': 'app_update',
    };
    for (final e in near.entries) {
      expect(
        (await ask(t, i, e.key)).take(8),
        contains(e.value),
        reason: e.key,
      );
    }
  });

  testWidgets('a half-typed word finds it, and every word must match', (
    t,
  ) async {
    final i = await index(t);
    expect(await ask(t, i, 'dupl'), contains('duplicates'));
    expect(await ask(t, i, 'অভি'), contains('dictionaries'));
    expect(await ask(t, i, 'sleep zebra'), isEmpty);
  });

  testWidgets('the two spellings of one Bengali letter find the same', (
    t,
  ) async {
    final i = await index(t);
    // ওয়ালপেপার, with the letter as one code point, as two, and with a joiner nobody can see
    final one = await ask(t, i, 'ও\u09DFালপেপার');
    final two = await ask(t, i, 'ও\u09AF\u09BCালপেপার');
    final joined = await ask(t, i, 'ও\u09AF\u09BC\u200Cালপেপার');
    expect(one, contains('app_colours'));
    expect(two, one);
    expect(joined, one);
  });

  testWidgets('what is typed is never read as search syntax', (t) async {
    final i = await index(t);
    for (final words in [
      '"',
      '""',
      'a"b',
      'sleep AND timer',
      'NEAR(sleep timer)',
      '*',
      '-',
      'title:sleep',
      "'); DROP TABLE settings_fts; --",
      '(',
      '^',
    ]) {
      await ask(t, i, words);
    }
    // the table is still there
    expect(await ask(t, i, 'sleep'), contains('fade'));
  });

  test('the words of a query are quoted and each a prefix', () {
    expect(matchExpression('slee tim'), '"slee"* "tim"*');
    expect(matchExpression('a"b'), '"a""b"*');
    expect(matchExpression('  *  '), isNull);
  });

  testWidgets('without FTS5 the words are still matched', (t) async {
    final plain = (await t.runAsync(
      () => SettingsIndex.build(const [
        SettingsDoc(id: 'sleep', title: 'Sleep timer', words: 'ঘুম'),
        SettingsDoc(id: 'other', title: 'Other'),
      ], factory: _NoDatabase()),
    ))!;
    expect(plain.indexed, isFalse);
    expect(await ask(t, plain, 'ঘুম'), ['sleep']);
    expect(await ask(t, plain, 'sle tim'), ['sleep']);
  });
}

class _NoDatabase implements DatabaseFactory {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('no database here');
}
