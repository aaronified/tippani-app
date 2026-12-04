/// The calls the app makes to the Tippani server for Tippani's own speech models (ADR-0051, ADR-0052).
///
/// The server fetches the models once, keeps them, and serves their files to a signed-in phone with `Range` support, so
/// a download resumes. Nothing here is cached: a model list read back from the phone's kept copy would say a model is
/// ready that an admin has since removed.
library;

import 'package:http/http.dart' as http;

import 'api_client.dart';
import 'capabilities.dart';

/// The server feature that says the speech model routes exist.
const String speechModelsFeature = 'speech-models';

/// The first Tippani server version that has the speech model routes, for the words shown to a reader whose server is
/// older.
const String speechModelsServerVersion = '3.13';

/// The default model, and the optional bigger one.
const String whisperTinyId = 'whisper-tiny.en-int8';
const String whisperBaseId = 'whisper-base.en-int8';

/// Whether this server serves speech models.
bool serverHasSpeechModels(Capabilities? capabilities) =>
    capabilities?.has(speechModelsFeature) ?? false;

/// One file of a model, with the size and SHA-256 the server promises.
class SpeechModelFile {
  const SpeechModelFile({
    required this.name,
    required this.size,
    required this.sha256,
  });

  final String name;
  final int size;
  final String sha256;
}

/// Where the server stands with one model: `absent` (never fetched), `fetching`, `ready` or `failed`.
enum ServerModelState { absent, fetching, ready, failed }

class SpeechModelInfo {
  const SpeechModelInfo({
    required this.id,
    required this.language,
    required this.sizeBytes,
    required this.state,
    required this.message,
    required this.files,
    required this.licence,
    required this.source,
  });

  final String id;
  final String language;
  final int sizeBytes;
  final ServerModelState state;

  /// The server's own words about a failure or a fetch in progress.
  final String message;
  final List<SpeechModelFile> files;
  final String licence;
  final String source;

  /// Every file there is to download, summed.
  int get filesBytes => files.fold(0, (a, f) => a + f.size);

  static SpeechModelInfo? fromJson(Object? json) {
    if (json is! Map || json['id'] is! String) return null;
    String s(String k) => json[k] is String ? json[k] as String : '';
    final files = json['files'];
    return SpeechModelInfo(
      id: json['id'] as String,
      language: s('language'),
      sizeBytes: json['size_bytes'] is num
          ? (json['size_bytes'] as num).toInt()
          : 0,
      state: switch (json['state']) {
        'ready' => ServerModelState.ready,
        'fetching' => ServerModelState.fetching,
        'failed' => ServerModelState.failed,
        _ => ServerModelState.absent,
      },
      message: s('message'),
      files: [
        if (files is List)
          for (final f in files)
            if (f is Map &&
                f['name'] is String &&
                f['size'] is num &&
                f['sha256'] is String)
              SpeechModelFile(
                name: f['name'] as String,
                size: (f['size'] as num).toInt(),
                sha256: (f['sha256'] as String).toLowerCase(),
              ),
      ],
      licence: s('licence'),
      source: s('source'),
    );
  }

  static List<SpeechModelInfo> listFromJson(Object? json) {
    final raw = json is Map ? json['models'] : null;
    if (raw is! List) return const [];
    return [for (final m in raw) ?SpeechModelInfo.fromJson(m)];
  }
}

/// The server's routes for speech models. The client is the signed-in [ApiClient].
class SpeechModelsApi {
  const SpeechModelsApi(this._client);

  final ApiClient _client;

  /// `GET /models/speech`.
  Future<List<SpeechModelInfo>> list() async =>
      SpeechModelInfo.listFromJson(await _client.getJsonLive('/models/speech'));

  /// `GET /models/speech/{id}/files/{name}` from byte [from] on. 206 when the range is honoured, 200 with the whole
  /// file when it is not.
  Future<http.StreamedResponse> file(
    String id,
    String name, {
    int from = 0,
  }) => _client.getStream(
    '/models/speech/${Uri.encodeComponent(id)}/files/${Uri.encodeComponent(name)}',
    from: from,
  );

  /// `POST /admin/models/speech/{id}/fetch` (admin only): the server starts fetching the model as a job and answers at
  /// once. 503 with the server's words when it is in offline mode, 403 for an account that is not an admin; both come
  /// back as an [ApiException] carrying those words.
  Future<void> adminFetch(String id) => _client.postJson(
    '/admin/models/speech/${Uri.encodeComponent(id)}/fetch',
    const {},
  );

  /// `DELETE /admin/models/speech/{id}` (admin only): the server forgets the model. 409 while it is being fetched.
  /// Phones that already have the model keep it.
  Future<void> adminRemove(String id) =>
      _client.delete('/admin/models/speech/${Uri.encodeComponent(id)}');

  void close() => _client.close();
}
