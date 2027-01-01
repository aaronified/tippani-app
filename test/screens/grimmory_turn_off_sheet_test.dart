// Grimmory's "Turn off" sheet (finding A-19). A reader with faster reading on presses Turn off and gets a sheet
// built like every other: Cancel and then the press that does it, at the end, and that press in the danger colour
// while it would delete the database login. Declared exception: setup answers the gateway's status route, whose
// field names the screen is drawn from.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tippani/api/api_client.dart';
import 'package:tippani/api/capabilities.dart';
import 'package:tippani/api/grimmory_gateway.dart';
import 'package:tippani/l10n/l10n.dart';
import 'package:tippani/screens/grimmory_gateway_screen.dart';

void main() {
  testWidgets('the sheet ends in Cancel and then Turn off, which is red '
      'while the login is removed and plain when it is only turned off', (
    t,
  ) async {
    await t.binding.setSurfaceSize(const Size(412, 1600));
    addTearDown(() => t.binding.setSurfaceSize(null));
    final client = ApiClient(
      base: Uri.parse('https://tippani.example.org/api'),
      client: MockClient(
        (r) async => http.Response.bytes(
          utf8.encode(
            jsonEncode(
              r.url.path.endsWith('/libraries')
                  ? {'libraries': <Object?>[]}
                  : {
                      'connected': true,
                      'address': 'https://books.example.org',
                      'username': 'reader',
                      'libraries': <String>[],
                      'rating_scale': 5,
                      'push': true,
                      'db_state': 'ready',
                      'db_host': 'books.example.org',
                      'db_port': 3306,
                      'db_name': 'grimmory',
                      'db_user': 'tippani_readonly',
                    },
            ),
          ),
          200,
          headers: {'content-type': 'application/json'},
        ),
      ),
    );
    await t.pumpWidget(
      L10nScope(
        l10n: L10n(deviceLanguage: 'en'),
        child: MaterialApp(
          home: GrimmoryGatewayScreen(
            call: <T>(run) => run(GrimmoryGatewayApi(client)),
            capabilities: const Capabilities(
              version: '3.23.0',
              apiRevision: 15,
              minClientRevision: 1,
              features: {
                'grimmory-sync',
                'grimmory-files',
                'grimmory-database',
              },
            ),
          ),
        ),
      ),
    );
    for (var i = 0; i < 8; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await t.pump(const Duration(milliseconds: 100));
    }
    final open = find.text('Turn off');
    await t.ensureVisible(open);
    await t.pumpAndSettle();
    await t.tap(open);
    await t.pumpAndSettle();

    final sheet = find.byType(BottomSheet);
    final cancel = find.descendant(of: sheet, matching: find.text('Cancel'));
    final confirm = find.descendant(
      of: sheet,
      matching: find.widgetWithText(FilledButton, 'Turn off'),
    );
    expect(cancel, findsOneWidget);
    // Cancel, then the press that does it, at the end of the sheet
    expect(t.getRect(cancel).right, lessThan(t.getRect(confirm).left));
    expect(t.getRect(confirm).right, greaterThan(412 * 0.7));

    Color? fill() => t
        .widget<FilledButton>(confirm)
        .style
        ?.backgroundColor
        ?.resolve(const {});
    final danger = Theme.of(t.element(confirm)).colorScheme.error;
    expect(fill(), danger, reason: 'the login is deleted by this press');
    await t.tap(find.text('Turn off only'));
    await t.pumpAndSettle();
    expect(fill(), isNot(danger), reason: 'nothing is deleted');
  });
}
