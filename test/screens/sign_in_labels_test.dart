// The labels of a sign-in form (finding A-15). A reader opens Audiobookshelf or Grimmory before signing in: the
// empty Username box and the empty Password box beside it carry their labels the same way, standing small above the
// box, where the first had its label lying inside the box and the second above it. Setup answers the gateway's
// status route as "not connected".
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tippani/api/abs_gateway.dart';
import 'package:tippani/api/api_client.dart';
import 'package:tippani/api/capabilities.dart';
import 'package:tippani/api/grimmory_gateway.dart';
import 'package:tippani/l10n/l10n.dart';
import 'package:tippani/screens/abs_gateway_screen.dart';
import 'package:tippani/screens/grimmory_gateway_screen.dart';

ApiClient _client() => ApiClient(
  base: Uri.parse('https://tippani.example.org/api'),
  client: MockClient(
    (r) async => http.Response(
      jsonEncode({'connected': false, 'libraries': <Object?>[]}),
      200,
      headers: {'content-type': 'application/json'},
    ),
  ),
);

const _caps = Capabilities(
  version: '3.23.0',
  apiRevision: 15,
  minClientRevision: 1,
  features: {'abs-gateway', 'grimmory-sync', 'grimmory-files'},
);

Future<void> _show(WidgetTester t, Widget page) async {
  SharedPreferences.setMockInitialValues({});
  await t.binding.setSurfaceSize(const Size(412, 2000));
  addTearDown(() => t.binding.setSurfaceSize(null));
  await t.pumpWidget(
    L10nScope(
      l10n: L10n(deviceLanguage: 'en'),
      child: MaterialApp(home: page),
    ),
  );
  for (var i = 0; i < 8; i++) {
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await t.pump(const Duration(milliseconds: 100));
  }
  await t.pumpAndSettle();
}

/// The two labels are drawn alike: the same height of letter, and each above the middle of its own box.
void _alike(WidgetTester t) {
  final user = t.getRect(find.text('Username'));
  final password = t.getRect(find.text('Password'));
  expect(user.height, moreOrLessEquals(password.height, epsilon: 0.5));
  final userBox = t.getRect(find.widgetWithText(TextField, 'Username'));
  final passwordBox = t.getRect(find.widgetWithText(TextField, 'Password'));
  expect(
    user.top - userBox.top,
    moreOrLessEquals(password.top - passwordBox.top, epsilon: 0.5),
  );
}

void main() {
  testWidgets('Audiobookshelf: Username and Password carry their labels '
      'alike', (t) async {
    final c = _client();
    await _show(
      t,
      AbsGatewayScreen(
        call: <T>(run) => run(AbsGatewayApi(c)),
        capabilities: _caps,
      ),
    );
    _alike(t);
  });

  testWidgets('Grimmory: Username and Password carry their labels alike', (
    t,
  ) async {
    final c = _client();
    await _show(
      t,
      GrimmoryGatewayScreen(
        call: <T>(run) => run(GrimmoryGatewayApi(c)),
        capabilities: _caps,
      ),
    );
    _alike(t);
  });
}
