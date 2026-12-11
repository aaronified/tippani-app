/// Where the reader was in a book, kept on the server so another phone, or the web, can offer to continue from it
/// (Tippani ADR-0095; the server half is Tippani ADR-0970, `/reading-progress/{work_id}`).
library;

import '../api/api_client.dart';

class RemotePlace {
  const RemotePlace({
    required this.cfi,
    required this.fraction,
    required this.device,
    required this.at,
  });

  final String cfi;
  final double fraction;
  final String device;
  final DateTime at;
}

abstract class ProgressRemote {
  /// The newest place the server holds for [workId] in [format], or null when it holds none.
  Future<RemotePlace?> get(int workId, String format);

  Future<void> put(int workId, String format, RemotePlace p);
}

class ServerProgress implements ProgressRemote {
  const ServerProgress(this.api);

  final ApiClient? Function() api;

  /// The app's one connection, set by the harness.
  static ProgressRemote? instance;

  @override
  Future<RemotePlace?> get(int workId, String format) async {
    final c = api();
    if (c == null) return null;
    final Object? j;
    try {
      j = await c.getJson('/reading-progress/$workId?format=$format');
    } on Object {
      return null; // none held, an old server, or no connection: there is nothing to offer
    }
    if (j is! Map || j['location'] is! String) return null;
    final at = DateTime.tryParse('${j['updated_at']}');
    if (at == null) return null;
    return RemotePlace(
      cfi: j['location'] as String,
      fraction: (j['fraction'] as num?)?.toDouble() ?? 0,
      device: j['device'] as String? ?? '',
      at: at.toUtc(),
    );
  }

  @override
  Future<void> put(int workId, String format, RemotePlace p) async {
    final c = api();
    if (c == null) return;
    await c.putJson('/reading-progress/$workId', {
      'format': format,
      'location': p.cfi,
      'fraction': p.fraction,
      'device': p.device,
      'updated_at': p.at.toUtc().toIso8601String(),
    });
  }
}
