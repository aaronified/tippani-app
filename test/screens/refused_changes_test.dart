import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/account/account_service.dart';
import 'package:tippani/api/api_client.dart';
import 'package:tippani/api/offline_writes.dart';
import 'package:tippani/app.dart';
import 'package:tippani/app_controller.dart';
import 'package:tippani/harness/harness.dart';
import 'package:tippani/library/models.dart';
import 'package:tippani/settings/settings_store.dart';
import 'package:tippani/tags/tag_service.dart';
import 'package:tippani/tools/server_tools.dart';

import '../support/fake_quiz.dart';
import '../support/fake_server.dart';
import '../support/memory_library.dart';

// A change made with no server that the server then turns down (issue #361): the reader is told on Home which it was
// and why, and clears it. The changes are made through the app's own services against the fake server; what is checked
// is what is on the screen.

void main() {
  late FakeServer server;
  late AppController controller;
  late SettingsStore store;
  late MemoryLibrary lib;
  late OfflineWrites writes;

  /// When true the server answers every change "not found", as for something removed there meanwhile.
  var refuseAll = false;

  ApiClient client(Uri base, String? token) => ApiClient(
    base: base,
    token: token,
    client: MockClient((r) async {
      if (refuseAll && r.method != 'GET' && !server.unreachable) {
        return http.Response('{"error": "not found"}', 404);
      }
      return http.Response.fromStream(
        await server.client.send(
          http.Request(r.method, r.url)
            ..headers.addAll(r.headers)
            ..bodyBytes = r.bodyBytes,
        ),
      );
    }),
  );

  Map<String, Object?> tag(int id, String name) => {
    'id': id,
    'name': name,
    'color': 'blue',
    'style': 'sticker',
    'annotations': 1,
    'dialogues': 0,
  };

  Future<void> boot(WidgetTester t) async {
    t.view.physicalSize = const Size(412, 915);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.runAsync(() async {
      SharedPreferences.setMockInitialValues({
        'server_url': 'https://q.example.org',
      });
      store = SettingsStore(
        await SharedPreferences.getInstance(),
        MemoryTokenVault(),
      );
      server = FakeServer();
      refuseAll = false;
      controller = AppController(store, clientFactory: client);
      await controller.load();
      await controller.pair('ABCD2345', 'My phone');
      lib = MemoryLibrary();
      writes = OfflineWrites(controller, store);
    });
    server.tags.addAll([tag(1, 'life'), tag(2, 'craft')]);
  }

  Future<void> open(WidgetTester t, OfflineWrites w) async {
    await t.pumpWidget(
      TippaniApp(
        key: UniqueKey(),
        controller: controller,
        harness: Harness.fake(
          store,
          controller: controller,
          library: lib,
          quiz: FakeQuiz(),
          writes: w,
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  /// Makes [changes] with no server, then sends them to the server once it answers.
  Future<void> offline(WidgetTester t, Future<void> Function() changes) async {
    await t.runAsync(() async {
      server.unreachable = true;
      await changes();
      server.unreachable = false;
      await writes.flush();
    });
    await t.pumpAndSettle();
  }

  PairedTagService tags() => PairedTagService(controller, writes: writes);

  Future<void> rename(String to) =>
      tags().save(ServerTag.fromJson(tag(1, 'life')), name: to);

  testWidgets('a rename the server turns down is said, listed with its reason, '
      'kept until Done, and then gone', (t) async {
    await boot(t);
    await open(t, writes);
    expect(find.textContaining('not taken'), findsNothing);

    await offline(t, () => rename('CRAFT'));
    // the word that the server is back stands first; this one follows it
    for (var i = 0; i < 6; i++) {
      await t.pump(const Duration(seconds: 1));
    }
    await t.pumpAndSettle();

    expect(
      find.text(
        'A change you made offline was not taken. Home says which, and why.',
      ),
      findsOneWidget,
    );
    expect(
      find.text('A change you made offline was not taken'),
      findsOneWidget,
    );
    expect(find.text('Renaming the tag “life” to “CRAFT”'), findsOneWidget);
    expect(find.text('The server said: tag already exists'), findsOneWidget);

    // the app is closed and opened again: it is still to be read
    final again = OfflineWrites(controller, store);
    await open(t, again);
    expect(find.text('Renaming the tag “life” to “CRAFT”'), findsOneWidget);

    await t.tap(find.text('Done'));
    await t.pumpAndSettle();
    expect(find.textContaining('not taken'), findsNothing);
    await open(t, OfflineWrites(controller, store));
    expect(find.textContaining('not taken'), findsNothing);
  });

  testWidgets('a tag deleted, a restore, a context rule and a rating each say '
      'what they were', (t) async {
    await boot(t);
    server.trash.add({'id': 5, 'kind': 'annotation', 'label': 'A binned line'});
    await t.runAsync(() => controller.authedClient()!.getJson('/trash'));
    final book = await lib.addWork(
      const WorkDraft(title: 'Emma', kind: WorkKind.book),
    );
    await lib.setWorkServerId(book.id, 4);
    await open(t, writes);

    await offline(t, () async {
      await tags().delete(ServerTag.fromJson(tag(9, 'gone')));
      await PairedServerTools(controller, writes: writes).restore(5);
      server.trash.clear();
      await PairedContextRules(
        controller,
        writes: writes,
      ).setForWork('book', 77, const ContextRule(before: 1));
      await PairedContextRules(
        controller,
        writes: writes,
      ).setForWork('book', 4, const ContextRule(before: 1));
      await writes.write('PUT', '/books/4/ratings', const {
        'book': 8,
      }, local: () async {});
      refuseAll = true;
    });

    expect(find.text('Deleting the tag “gone”'), findsOneWidget);
    expect(find.text('Restoring “A binned line” from the bin'), findsOneWidget);
    expect(find.text('A new context setting for one title'), findsOneWidget);
    expect(find.text('A new context setting for “Emma”'), findsOneWidget);
    expect(find.text('Your rating of “Emma”'), findsOneWidget);
  });

  testWidgets('a share the server will not note is not listed', (t) async {
    await boot(t);
    await open(t, writes);
    await offline(
      t,
      () => writes.write('POST', '/review/seen', const {
        'kind': 'annotation',
        'id': 1,
      }, local: () async {}),
    );
    expect(find.textContaining('not taken'), findsNothing);
  });

  testWidgets('unpairing clears the list', (t) async {
    await boot(t);
    await open(t, writes);
    await offline(t, () => rename('CRAFT'));
    await t.runAsync(controller.unpair);
    await t.pumpAndSettle();
    expect(find.textContaining('not taken'), findsNothing);
    expect(OfflineWrites(controller, store).problems.value, isEmpty);
  });
}
