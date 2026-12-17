import 'dart:async';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../../api/api_client.dart';
import '../../harness/transfers.dart';
import '../../api/capabilities.dart';
import '../../api/speech_models.dart';
import 'speech_model_engine.dart';
import 'speech_model_files.dart';

/// Where the model files are kept and how much room there is, as the native side says.
class SpeechModelStorage {
  const SpeechModelStorage({required this.directory, this.freeBytes});

  /// The folder (inside the app's private files) that holds one sub-folder per model.
  final Directory directory;

  /// Free bytes on that storage, or null when the phone does not say.
  final int? freeBytes;
}

/// Tippani's own model on this phone (ADR-0052): lists the models the server has, downloads the chosen one's files with
/// `Range` resume, checks every file's SHA-256, and keeps what it knows in the model folder:
///
/// ```
/// speech_models/choice            the chosen id (read by the native side, which loads that model)
/// speech_models/<id>/<file>       a finished, verified file
/// speech_models/<id>/<file>.part  a half-downloaded file, resumed by the next try
/// speech_models/<id>/ready.json   written last: the model is whole (one "name size" line per file)
/// ```
///
/// One manager lives as long as the app, so leaving the Speech check screen does not stop a download. A download
/// does not survive the app's process being killed; the next one goes on from the `.part` files.
class SpeechModelManager extends ChangeNotifier
    implements SpeechModelController {
  SpeechModelManager({
    required this.storage,
    required this.api,
    required this.capabilities,
    required this.runTest,
    this.onChanged,
    this.respite = const Respite(),
  });

  /// How long a lost connection is waited out before the download fails as unreachable.
  final Respite respite;

  /// The model folder and the free space.
  final Future<SpeechModelStorage> Function() storage;

  /// A client for the paired server, or null when there is none. The manager closes it.
  final SpeechModelsApi? Function() api;

  /// What the server's handshake said, or null when it has not answered.
  final Capabilities? Function() capabilities;

  /// Runs the native test on a model: `text`, `error`, `seconds`, `sentences`, `loadSeconds`, `peakMb`.
  final Future<Map<Object?, Object?>?> Function(String id) runTest;

  /// Called after the model on the phone changed (downloaded or removed), so the screen's saved results can follow.
  final Future<void> Function()? onChanged;

  /// How much free space to ask for on top of the bytes still to fetch.
  static const spaceMargin = 64 * 1024 * 1024;

  /// What the two models weigh, until the server says (ADR-0051).
  static const plannedBytes = {
    whisperTinyId: 104 * 1024 * 1024,
    whisperBaseId: 161 * 1024 * 1024,
  };

  String _chosen = whisperTinyId;
  final _installed = <String>{};

  /// The files each whole model holds (its `ready.json`): what the chips are read from.
  final _held = <String, List<String>>{};

  /// Whole models the server now lists more files for, and the bytes those files weigh.
  final _missing = <String, int>{};
  final _infos = <String, SpeechModelInfo>{};
  SpeechModelIssue? _issue;
  String? _detail;
  int? _needed;
  bool _running = false;
  bool _cancel = false;
  String? _runningId;
  double _progress = 0;
  Future<void>? _job;
  bool _disposed = false;
  Duration _lastNotify = Duration.zero;

  @override
  String get chosenId => _chosen;

  @override
  List<SpeechModelOption> get options {
    final ids = <String>[
      ..._infos.keys,
      for (final id in plannedBytes.keys)
        if (!_infos.containsKey(id)) id,
      for (final id in _installed)
        if (!_infos.containsKey(id) && !plannedBytes.containsKey(id)) id,
    ];
    return [
      for (final id in ids)
        SpeechModelOption(
          id: id,
          sizeBytes: _sizeOf(id),
          language: _infos[id]?.language ?? (id.contains('.en') ? 'en' : ''),
          installed: _installed.contains(id),
          features: SpeechModelFeatures.of(
            id,
            _installed.contains(id)
                ? _held[id] ?? const []
                : [for (final f in _infos[id]?.files ?? const []) f.name],
          ),
          updateBytes: _installed.contains(id) ? _missing[id] ?? 0 : 0,
        ),
    ];
  }

  int _sizeOf(String id) {
    final info = _infos[id];
    if (info != null && info.filesBytes > 0) return info.filesBytes;
    return plannedBytes[id] ?? 0;
  }

  @override
  SpeechModelIssue? get issue => _issue;

  @override
  String? get issueDetail => _detail;

  @override
  int? get neededBytes => _needed;

  @override
  double get progress => _progress;

  @override
  int get sizeBytes => _sizeOf(_chosen);

  @override
  SpeechModelState get state {
    if (_running && _runningId == _chosen) return SpeechModelState.downloading;
    if (_installed.contains(_chosen)) return SpeechModelState.ready;
    return switch (_issue) {
      SpeechModelIssue.serverTooOld ||
      SpeechModelIssue.notFetched ||
      SpeechModelIssue.fetching ||
      SpeechModelIssue.serverFailed => SpeechModelState.unavailable,
      _ => SpeechModelState.notDownloaded,
    };
  }

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  // ---- what is on the phone ----

  File _choiceFile(SpeechModelStorage s) => File('${s.directory.path}/choice');

  /// Reads the choice and which models are whole.
  Future<SpeechModelStorage> _scan() async {
    final s = await storage();
    await s.directory.create(recursive: true);
    final choice = _choiceFile(s);
    if (await choice.exists()) {
      final id = (await choice.readAsString()).trim();
      if (_validId(id)) _chosen = id;
    }
    _installed.clear();
    _held.clear();
    // Every folder is looked at, not a fixed pair: whatever the server has listed may have been downloaded.
    await for (final e in s.directory.list()) {
      if (e is! Directory) continue;
      final id = e.uri.pathSegments.where((p) => p.isNotEmpty).last;
      final names = await _wholeFiles(e);
      if (names != null) {
        _installed.add(id);
        _held[id] = names;
      }
    }
    _missing.removeWhere((id, _) => !_installed.contains(id));
    return s;
  }

  /// A model id is a folder name: something the server lists, never a path.
  static bool _validId(String id) =>
      id.isNotEmpty && !id.contains('/') && !id.contains('\\') && id != '..';

  /// The names the marker lists when it exists and every file it names is there at the size it names; null otherwise.
  /// The hashes were checked as each file arrived, so opening the screen does not read 100 MB again.
  static Future<List<String>?> _wholeFiles(Directory dir) async {
    final marker = File('${dir.path}/ready.json');
    try {
      if (!await marker.exists()) return null;
      final names = <String>[];
      for (final line in (await marker.readAsString()).split('\n')) {
        if (line.trim().isEmpty) continue;
        final at = line.lastIndexOf(' ');
        if (at < 1) return null;
        final size = int.tryParse(line.substring(at + 1));
        final name = line.substring(0, at);
        final f = File('${dir.path}/$name');
        if (size == null || !await f.exists() || await f.length() != size) {
          return null;
        }
        names.add(name);
      }
      return names.isEmpty ? null : names;
    } on FileSystemException {
      return null;
    }
  }

  /// Notes which whole models the server now lists files for that they do not hold.
  void _noteMissing() {
    for (final id in _installed) {
      final info = _infos[id];
      if (info == null || info.state != ServerModelState.ready) continue;
      final held = (_held[id] ?? const []).toSet();
      final lacking = info.files.where((f) => !held.contains(f.name));
      final bytes = lacking.fold<int>(0, (a, f) => a + f.size);
      if (bytes > 0) {
        _missing[id] = bytes;
      } else {
        _missing.remove(id);
      }
    }
  }

  /// Reads the server's list without saying anything about it: a model already on the phone works with no server, so
  /// a server that does not answer is no issue, only no news.
  Future<void> _listQuietly() async {
    if (!serverHasSpeechModels(capabilities())) return;
    final client = api();
    if (client == null) return;
    try {
      for (final m in await client.list()) {
        _infos[m.id] = m;
      }
      _noteMissing();
    } on ApiException {
      // no news
    } finally {
      client.close();
    }
  }

  Future<void> _writeChoice(SpeechModelStorage s) async {
    await _choiceFile(s).writeAsString(_chosen);
  }

  @override
  Future<void> choose(String id) async {
    final known =
        plannedBytes.containsKey(id) ||
        _infos.containsKey(id) ||
        _installed.contains(id);
    if (!known || !_validId(id) || id == _chosen) return;
    _chosen = id;
    _issue = null;
    _detail = null;
    _needed = null;
    _changed();
    try {
      final s = await storage();
      await s.directory.create(recursive: true);
      await _writeChoice(s);
    } on FileSystemException {
      // The choice is kept for this run; the next download writes it again.
    }
    await refresh();
  }

  // ---- what the server has ----

  @override
  Future<void> refresh() async {
    try {
      await _scan();
    } on FileSystemException {
      // no folder yet: nothing is installed
    }
    if (_running) return _changed();
    _issue = null;
    _detail = null;
    _needed = null;
    _changed();
    if (_installed.contains(_chosen)) {
      await _listQuietly();
      return _changed();
    }
    await _askServer();
  }

  @override
  Future<void> update(String id) async {
    await choose(id);
    if (_chosen != id) return;
    await download();
  }

  /// Sets the issue the server's answer for the chosen model stands for, or clears it. Returns the model's info when it
  /// can be downloaded.
  Future<SpeechModelInfo?> _askServer() async {
    final id = _chosen;
    if (!serverHasSpeechModels(capabilities())) {
      _issue = capabilities() == null
          ? SpeechModelIssue.unreachable
          : SpeechModelIssue.serverTooOld;
      _changed();
      return null;
    }
    final client = api();
    if (client == null) {
      _issue = SpeechModelIssue.notPaired;
      _changed();
      return null;
    }
    try {
      for (final m in await client.list()) {
        _infos[m.id] = m;
      }
      _noteMissing();
      final info = _infos[id];
      if (info == null || info.state == ServerModelState.absent) {
        _issue = SpeechModelIssue.notFetched;
      } else if (info.state == ServerModelState.fetching) {
        _issue = SpeechModelIssue.fetching;
      } else if (info.state == ServerModelState.failed) {
        _issue = SpeechModelIssue.serverFailed;
        _detail = info.message;
      } else if (info.files.isEmpty) {
        _issue = SpeechModelIssue.notFetched;
      } else {
        _issue = null;
        _changed();
        return info;
      }
    } on ApiException catch (e) {
      _setApiIssue(e);
    } finally {
      client.close();
    }
    _changed();
    return null;
  }

  void _setApiIssue(ApiException e) {
    _issue = switch (e.failure) {
      ApiFailure.network || ApiFailure.timeout => SpeechModelIssue.unreachable,
      ApiFailure.unauthorised => SpeechModelIssue.notPaired,
      _ => SpeechModelIssue.failed,
    };
    _detail = e.detail.isEmpty ? null : e.detail;
  }

  // ---- download ----

  @override
  Future<void> download() {
    if (_running) return _job ?? Future.value();
    _running = true;
    _runningId = _chosen;
    _cancel = false;
    _progress = 0;
    _issue = null;
    _detail = null;
    _needed = null;
    _changed();
    return _job = Transfers.instance
        .run('Speech model', _runPatiently)
        .whenComplete(() {
          _running = false;
          _runningId = null;
          _job = null;
          _changed();
        });
  }

  @override
  void cancel() {
    if (_running) _cancel = true;
  }

  /// Runs the download again, from the bytes already kept, while the connection keeps dropping: it fails as unreachable
  /// only once ten minutes have gone by with nothing more received.
  Future<void> _runPatiently() async {
    var lastSign = DateTime.now();
    var seen = _progress;
    var pause = respite.firstWait;
    while (true) {
      await _run();
      if (_issue != SpeechModelIssue.unreachable || _cancel) return;
      if (_progress > seen) {
        seen = _progress;
        lastSign = DateTime.now();
        pause = respite.firstWait;
      }
      if (DateTime.now().difference(lastSign) >= respite.patience) {
        return;
      }
      await Future<void>.delayed(pause);
      if (_cancel) return;
      pause = pause * 2 > respite.longestWait ? respite.longestWait : pause * 2;
      _issue = null;
    }
  }

  Future<void> _run() async {
    final id = _chosen;
    try {
      final s = await _scan();
      // A whole model is left alone unless the server lists files it lacks (an update), and then only those are fetched.
      if (_installed.contains(id) && !_missing.containsKey(id)) return;
      final info = await _askServer();
      if (info == null || _cancel) return;
      final dir = Directory('${s.directory.path}/$id');
      await dir.create(recursive: true);

      var have = 0;
      for (final f in info.files) {
        have += await _bytesHeld(dir, f);
      }
      final need = info.filesBytes - have;
      final free = s.freeBytes;
      if (free != null && free < need + spaceMargin) {
        _issue = SpeechModelIssue.noSpace;
        _needed = need + spaceMargin;
        return;
      }

      var done = 0;
      for (final f in info.files) {
        final ok = await _fetch(
          info,
          f,
          dir,
          doneBefore: done,
          total: info.filesBytes,
        );
        if (!ok) return;
        done += f.size;
      }
      await File(
        '${dir.path}/ready.json',
      ).writeAsString(info.files.map((f) => '${f.name} ${f.size}').join('\n'));
      _installed.add(id);
      _held[id] = [for (final f in info.files) f.name];
      _missing.remove(id);
      await _writeChoice(s);
      _progress = 1;
      _issue = null;
      await onChanged?.call();
    } on ApiException catch (e) {
      _setApiIssue(e);
    } on FileSystemException catch (e) {
      final full = e.osError?.errorCode == 28;
      _issue = full ? SpeechModelIssue.noSpace : SpeechModelIssue.failed;
      _detail = full ? null : e.message;
    } on TimeoutException {
      _issue = SpeechModelIssue.unreachable;
    } on SocketException {
      _issue = SpeechModelIssue.unreachable;
    } on http.ClientException {
      _issue = SpeechModelIssue.unreachable;
    }
  }

  /// Bytes of [f] already on the phone: the finished file, or the part that resumes.
  Future<int> _bytesHeld(Directory dir, SpeechModelFile f) async {
    final done = File('${dir.path}/${f.name}');
    if (await done.exists() && await done.length() == f.size) return f.size;
    final part = File('${dir.path}/${f.name}.part');
    if (await part.exists()) {
      final n = await part.length();
      return n <= f.size ? n : 0;
    }
    return 0;
  }

  /// Fetches one file to its final name, resuming a `.part`. False when it stopped (cancelled, cut off, wrong sum); the
  /// issue says which, and a cancel leaves none.
  Future<bool> _fetch(
    SpeechModelInfo info,
    SpeechModelFile f,
    Directory dir, {
    required int doneBefore,
    required int total,
  }) async {
    final target = File('${dir.path}/${f.name}');
    final part = File('${target.path}.part');
    if (await target.exists() && await target.length() == f.size) {
      _progressTo(doneBefore + f.size, total, force: true);
      return true;
    }
    var have = await part.exists() ? await part.length() : 0;
    if (have > f.size) {
      await part.delete();
      have = 0;
    }
    if (have < f.size) {
      final client = api();
      if (client == null) {
        _issue = SpeechModelIssue.notPaired;
        return false;
      }
      try {
        final response = await client.file(info.id, f.name, from: have);
        final resumed = have > 0 && response.statusCode == 206;
        if (resumed) {
          final range = response.headers['content-range'];
          if (range != null && !range.startsWith('bytes $have-')) {
            await response.stream.drain<void>();
            _issue = SpeechModelIssue.failed;
            _detail = 'the server answered a different range';
            return false;
          }
        }
        if (!resumed) have = 0;
        final sink = part.openWrite(
          mode: resumed ? FileMode.append : FileMode.write,
        );
        var got = have;
        final clock = Stopwatch()..start();
        try {
          await for (final chunk in response.stream.timeout(
            const Duration(seconds: 30),
          )) {
            if (_cancel) break;
            sink.add(chunk);
            got += chunk.length;
            _progressTo(doneBefore + got, total, clock: clock);
          }
        } finally {
          await sink.close();
        }
        if (_cancel) return false;
        if (got < f.size) {
          _issue = SpeechModelIssue.unreachable;
          return false;
        }
      } finally {
        client.close();
      }
    }
    final digest = await sha256.bind(part.openRead()).first;
    if (digest.toString() != f.sha256) {
      await part.delete();
      _issue = SpeechModelIssue.checksum;
      return false;
    }
    if (await target.exists()) await target.delete();
    await part.rename(target.path);
    _progressTo(doneBefore + f.size, total, force: true);
    return true;
  }

  void _progressTo(
    int done,
    int total, {
    Stopwatch? clock,
    bool force = false,
  }) {
    _progress = total <= 0 ? 0 : (done / total).clamp(0.0, 1.0);
    if (!force && clock != null) {
      if (clock.elapsed - _lastNotify < const Duration(milliseconds: 200)) {
        return;
      }
      _lastNotify = clock.elapsed;
    }
    _changed();
  }

  // ---- remove and test ----

  @override
  Future<void> remove() async {
    cancel();
    await _job;
    try {
      final s = await storage();
      if (await s.directory.exists()) {
        await s.directory.delete(recursive: true);
      }
    } on FileSystemException {
      // what could not be deleted is found again by the next scan
    }
    _installed.clear();
    _progress = 0;
    _issue = null;
    _detail = null;
    _changed();
    await onChanged?.call();
    await refresh();
  }

  @override
  Future<SpeechModelTestResult> test() async {
    if (state != SpeechModelState.ready) {
      return SpeechModelTestResult.unavailable;
    }
    final m = await runTest(_chosen);
    if (m == null) {
      return const SpeechModelTestResult(available: true, error: 'model_load');
    }
    double d(String k) => m[k] is num ? (m[k] as num).toDouble() : 0;
    return SpeechModelTestResult(
      available: true,
      text: m['text'] is String ? m['text'] as String : null,
      seconds: d('seconds'),
      sentences: d('sentences').toInt(),
      loadSeconds: d('loadSeconds'),
      peakMb: d('peakMb').toInt(),
      error: m['error'] is String ? m['error'] as String : null,
    );
  }
}
