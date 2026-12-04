import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tippani/api/api_client.dart';
import 'package:tippani/api/capabilities.dart';
import 'package:tippani/listen/abs/abs_account.dart';
import 'package:tippani/listen/abs/gateway_abs_client.dart';

import 'fake_abs.dart';

const absAddress = 'https://abs.example';
const gatewayPath = '/api/integrations/abs';

Capabilities gatewayCaps(Set<String> f) => Capabilities(
  version: '3.12.0',
  apiRevision: 15,
  minClientRevision: 1,
  features: f,
);

/// THE TIPPANI SERVER'S AUDIOBOOKSHELF GATEWAY, in memory: it answers the status and the token, and relays every allowed
/// call to a [FakeAbs] as the signed-in reader, answering as Audiobookshelf did. It records what the phone sent.
class FakeTippani {
  FakeTippani(this.abs) {
    client = MockClient((req) async {
      seen.add(
        SeenRequest(
          req.method,
          req.url.path,
          req.url.query,
          req.body,
          req.headers['Authorization'] ?? '',
        ),
      );
      if (down) throw http.ClientException('no route to host');
      final path = req.url.path;
      if (path == '$gatewayPath/token') {
        tokenCalls++;
        if (failWith != null) return _error(failWith!.$1, failWith!.$2);
        return _json({
          'address': absAddress,
          'access_token': tokens.isEmpty ? abs.access : tokens.removeAt(0),
          if (expiresAt != null)
            'expires_at': expiresAt!.toUtc().toIso8601String(),
        });
      }
      if (path == gatewayPath) {
        statusCalls++;
        return _json(status);
      }
      if (path.startsWith('$gatewayPath/api/')) {
        if (failWith != null) return _error(failWith!.$1, failWith!.$2);
        final rest = path.substring('$gatewayPath/'.length);
        final relay = http.Request(
          req.method,
          Uri.parse('$absAddress/$rest').replace(query: req.url.query),
        )..headers['Authorization'] = 'Bearer ${abs.access}';
        if (req.body.isNotEmpty) {
          relay.headers['Content-Type'] = 'application/json';
          relay.body = req.body;
        }
        final r = await http.Response.fromStream(await abs.client.send(relay));
        if (r.statusCode == 401 || r.statusCode >= 500) {
          return _error(502, 'Audiobookshelf did not answer.');
        }
        if (r.statusCode >= 400) {
          return _error(r.statusCode, 'Audiobookshelf said no.');
        }
        return http.Response(
          r.body,
          r.statusCode,
          headers: {'content-type': r.headers['content-type'] ?? 'text/plain'},
        );
      }
      return _error(404, 'no such route');
    });
  }

  final FakeAbs abs;
  late final http.Client client;
  final seen = <SeenRequest>[];
  int statusCalls = 0, tokenCalls = 0;
  bool down = false;

  /// Every call answers this status and words, as the server does when Audiobookshelf needs the password (409) or
  /// does not answer (502).
  (int, String)? failWith;
  DateTime? expiresAt;
  final tokens = <String>[];
  Map<String, Object?> status = connectedStatus();

  static Map<String, Object?> connectedStatus({
    bool connected = true,
    bool needsLogin = false,
    bool offline = false,
  }) => {
    'connected': connected,
    'needs_login': needsLogin,
    'offline': offline,
    'address': absAddress,
    'username': 'test',
    'libraries': ['lib-1'],
  };

  http.Response _json(Object body) => http.Response(
    jsonEncode(body),
    200,
    headers: {'content-type': 'application/json'},
  );

  http.Response _error(int status, String words) => http.Response(
    jsonEncode({'error': words}),
    status,
    headers: {'content-type': 'application/json'},
  );

  /// Calls to the gateway's relay, as `METHOD path?query` after `/api/integrations/abs/`.
  List<String> get relayed => [
    for (final s in seen)
      if (s.path.startsWith('$gatewayPath/api/'))
        '${s.method} ${s.path.substring('$gatewayPath/'.length)}${s.query.isEmpty ? '' : '?${s.query}'}',
  ];
}

class SeenRequest {
  SeenRequest(this.method, this.path, this.query, this.body, this.auth);
  final String method, path, query, body, auth;
}

/// An [AbsAccount] the way the app has it: Audiobookshelf reached only through a Tippani server (a [FakeTippani]
/// relaying to [abs]), already asked and connected. The server's own sign-in to [abs] is made here too.
Future<({AbsAccount account, FakeTippani server})> connectedAbs(
  FakeAbs abs, {
  String account = 'phone',
  bool connected = true,
}) async {
  await abs.signIn();
  final server = FakeTippani(abs);
  if (!connected) {
    server.status = FakeTippani.connectedStatus(connected: false);
  }
  final gateway = AbsGateway(
    run: <T>(Future<T> Function(ApiClient c) run) => run(
      ApiClient(
        base: Uri.parse('https://tippani.example/api'),
        token: 'device-token',
        client: server.client,
      ),
    ),
    capabilities: () => gatewayCaps({'abs-gateway'}),
    httpClient: abs.client,
  );
  final a = AbsAccount(gateway: gateway, account: () => account);
  await a.load();
  await gateway.refresh(force: true);
  return (account: a, server: server);
}

/// The reader disconnects Audiobookshelf on the Tippani server, and the phone is told.
Future<void> disconnectAbs(FakeTippani server, AbsAccount account) async {
  server.status = FakeTippani.connectedStatus(connected: false);
  await account.gatewayChanged();
}

/// The reader connects Audiobookshelf on the Tippani server, and the phone is told.
Future<void> connectAbsOnServer(FakeTippani server, AbsAccount account) async {
  server.status = FakeTippani.connectedStatus();
  await account.gatewayChanged();
}
