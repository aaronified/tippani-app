import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../api/api_client.dart';
import '../api/offline_writes.dart' show RefusedWrite;
import '../app_controller.dart';
import '../harness/app_log.dart';

/// The keys and switches the metadata suppliers use, by the server's names for them (`/admin/metadata-keys`).
abstract final class SupplierField {
  static const tmdbKey = 'tmdb_key';
  static const tvdbKey = 'tvdb_key';
  static const tvdbPin = 'tvdb_pin';
  static const igdbClientId = 'igdb_client_id';
  static const igdbSecret = 'igdb_secret';
  static const googleBooksKey = 'google_books_key';
  static const amazonCookie = 'amazon_cookie';
  static const amazonDomain = 'amazon_domain';

  /// The opt-in to reading Google's image results. A switch: its value is 'true' or ''.
  static const googleScrape = 'google_scrape';

  /// The fields that hold text, in the order they are listed.
  static const texts = [
    tmdbKey,
    tvdbKey,
    tvdbPin,
    igdbClientId,
    igdbSecret,
    googleBooksKey,
    amazonCookie,
    amazonDomain,
  ];

  static const all = [...texts, googleScrape];
}

/// What a lookup reads: the value in effect for a supplier's field.
abstract class SupplierKeyValues {
  /// Completes when what the phone keeps has been read. [value] is '' for everything until then.
  Future<void> get ready;

  /// The value in effect for [field] (a [SupplierField]): the saved one, else the server's default; '' for neither.
  /// A field that is no use alone is '' too: TheTVDB's PIN without a saved TheTVDB key (the built-in key takes none),
  /// and either half of IGDB's id and secret without the other.
  String value(String field);

  /// Whether Google's image results may be read.
  bool get googleScrape;
}

/// Where the keys are kept. They are secrets, so never the plain preferences.
abstract class KeyVault {
  Future<String?> read();
  Future<void> write(String text);
}

/// The platform's secure storage, in a file of its own that Android's backup leaves out.
class SecureKeyVault implements KeyVault {
  SecureKeyVault([FlutterSecureStorage? storage])
    : _storage =
          storage ??
          const FlutterSecureStorage(
            aOptions: AndroidOptions(storageNamespace: name),
          );

  /// The storage's own name; `backup_rules.xml` and `data_extraction_rules.xml` name its file.
  static const name = 'supplier_keys';
  final FlutterSecureStorage _storage;

  @override
  Future<String?> read() => _storage.read(key: name);

  @override
  Future<void> write(String text) => _storage.write(key: name, value: text);
}

/// A vault in memory, for tests.
class MemoryKeyVault implements KeyVault {
  String? text;

  @override
  Future<String?> read() async => text;

  @override
  Future<void> write(String value) async => text = value;
}

/// The supplier keys on this phone, kept in step with the server's for an admin (ADR-0155).
///
/// TWO LAYERS. [_own] is what was typed on this phone by a reader who is not a paired admin: it never leaves the phone
/// by itself and nothing removes it but the reader. [_server], [_defaults] and [_pending] are the server's keys, kept
/// for one paired admin account ([_serverOwner]) and removed when that pairing ends.
///
/// NO VALUE IS EVER LOGGED, and no error that could quote one is passed on.
class SupplierKeys extends ChangeNotifier implements SupplierKeyValues {
  SupplierKeys(this._controller, this._vault, {this.dropped, this._log}) {
    // signing out, forgetting the server and changing accounts all end here
    _controller.offline.whenCleared.add(forgetServerKeys);
    _controller.addListener(_accountChanged);
  }

  /// The route the admin's keys are written through, and the one that reads their values back.
  static const route = '/admin/metadata-keys';
  static const valuesRoute = '$route/values';

  /// What a server that has [valuesRoute] names among its features.
  static const valuesFeature = 'metadata-key-values';

  final AppController _controller;
  final KeyVault _vault;
  final AppLog? _log;

  /// Told of a change the server will never take, so the reader can be (ADR-0150).
  final Future<void> Function(List<RefusedWrite> changes)? dropped;

  /// How many of the admin's changes wait for the server.
  final ValueNotifier<int> pending = ValueNotifier(0);

  final Map<String, String> _own = {};

  /// The account each of [_own] has been offered to: each goes up once, into a field that server has empty.
  final Map<String, String> _offeredTo = {};

  final Map<String, String> _server = {};
  final Map<String, String> _defaults = {};
  final Map<String, String> _pending = {};
  String _serverOwner = '';

  /// Whether [_server] holds all the server's values, not only what this phone has sent.
  bool _fetched = false;

  /// Goes up each time the server's keys are forgotten, so an answer asked for before cannot bring them back.
  int _generation = 0;

  Future<void>? _loading;
  bool _loaded = false;

  /// Whether what the phone keeps has been read.
  bool get loaded => _loaded;

  @override
  Future<void> get ready => _loading ??= _load();

  Future<void> _load() async {
    try {
      final text = await _vault.read();
      if (text != null && text.isNotEmpty) {
        final j = jsonDecode(text);
        if (j is Map) {
          _fill(_own, j['own']);
          _fill(_offeredTo, j['offered']);
          _fill(_server, j['server']);
          _fill(_defaults, j['default']);
          _fill(_pending, j['pending']);
          _serverOwner = j['owner'] is String ? j['owner'] as String : '';
          _fetched = j['fetched'] == true;
        }
      }
    } on PlatformException {
      _log?.warn('the supplier keys on this phone could not be read');
    } on MissingPluginException {
      // not on Android
    } on FormatException {
      _log?.warn('the supplier keys on this phone were damaged');
    }
    _loaded = true;
    _changed();
  }

  static void _fill(Map<String, String> into, Object? from) {
    if (from is! Map) return;
    for (final f in SupplierField.all) {
      final v = from[f];
      if (v is String) into[f] = v;
    }
  }

  Future<void> _writes = Future.value();

  /// Keeps what is held now; false when the phone could not.
  Future<bool> _save() {
    final done = _writes.then((_) async {
      try {
        await _vault.write(
          jsonEncode({
            'own': _own,
            'offered': _offeredTo,
            'owner': _serverOwner,
            'server': _server,
            'default': _defaults,
            'pending': _pending,
            'fetched': _fetched,
          }),
        );
        return true;
      } on PlatformException {
        _log?.warn('the supplier keys could not be kept on this phone');
        return false;
      } on MissingPluginException {
        return false;
      }
    });
    _writes = done;
    return done;
  }

  void _changed() {
    pending.value = _serverKeys ? _pending.length : 0;
    notifyListeners();
  }

  /// Whether this phone is paired as an admin, whose keys are the server's.
  bool get admin => _controller.paired && _controller.isAdmin;

  /// Whether what is held for the server belongs to the account in use.
  bool get _serverKeys =>
      _serverOwner.isNotEmpty &&
      _serverOwner == _controller.owner &&
      !_controller.notAdmin;

  /// Whether the server's values have been read for the account in use.
  bool get fetched => _serverKeys && _fetched;

  /// The saved value of [field], without the default.
  String saved(String field) {
    if (_serverKeys) {
      final v = _pending[field] ?? _server[field];
      if (v != null) return v;
    }
    return _own[field] ?? '';
  }

  @override
  String value(String field) {
    switch (field) {
      // a PIN belongs to the saved key it came with, never to the built-in one
      case SupplierField.tvdbPin when saved(SupplierField.tvdbKey).isEmpty:
        return '';
      case SupplierField.igdbClientId || SupplierField.igdbSecret
          when _savedOrDefault(SupplierField.igdbClientId).isEmpty ||
              _savedOrDefault(SupplierField.igdbSecret).isEmpty:
        return '';
    }
    return _savedOrDefault(field);
  }

  String _savedOrDefault(String field) {
    final v = saved(field);
    if (v.isNotEmpty || !_serverKeys) return v;
    return _defaults[field] ?? '';
  }

  @override
  bool get googleScrape => value(SupplierField.googleScrape) == 'true';

  /// Whether a change to [field] waits to be sent to the server.
  bool waiting(String field) => _serverKeys && _pending.containsKey(field);

  /// Whether clearing [field] here clears the server's too, rather than only what this phone holds.
  bool clearsOnServer(String field) =>
      admin &&
      _serverKeys &&
      (_fetched || _server.containsKey(field) || _pending.containsKey(field));

  /// Saves what the reader typed for [field] ('' clears it). For a paired admin it is sent to the server, now or when
  /// it answers; for anyone else it stays on this phone. False when the phone could not keep it.
  Future<bool> set(String field, String typed) async {
    if (!_loaded) await ready;
    final next = typed.trim();
    if (next == saved(field)) return true;
    if (admin) {
      _takeOwner();
      // a value only this phone has ever held (nothing read from the server, nothing sent) is cleared here alone:
      // sending the clear would empty a server key the reader has never seen
      final send = next.isNotEmpty || clearsOnServer(field);
      _own.remove(field);
      _offeredTo.remove(field);
      if (send) _pending[field] = next;
    } else {
      if (next.isEmpty) {
        _own.remove(field);
      } else {
        _own[field] = next;
      }
      _offeredTo.remove(field);
    }
    final kept = await _save();
    _changed();
    unawaited(sync());
    return kept;
  }

  /// A key was saved on the server from this phone by another screen: it is the server's value now, and nothing older
  /// typed here may be sent over it.
  Future<void> savedOnServer(String field, String next) async {
    if (!_loaded) await ready;
    if (!admin || !SupplierField.all.contains(field)) return;
    _takeOwner();
    _server[field] = next.trim();
    _pending.remove(field);
    _own.remove(field);
    _offeredTo.remove(field);
    await _save();
    _changed();
    unawaited(sync());
  }

  /// Starts the server's layer afresh when it was another account's.
  void _takeOwner() {
    final owner = _controller.owner!;
    if (_serverOwner == owner) return;
    _clearServerLayer();
    _serverOwner = owner;
  }

  void _clearServerLayer() {
    // what was to go up and has not is offered again next time
    for (final e in _pending.entries) {
      if (_own[e.key] == e.value) _offeredTo.remove(e.key);
    }
    _server.clear();
    _defaults.clear();
    _pending.clear();
    _serverOwner = '';
    _fetched = false;
  }

  /// Removes the server's keys, defaults and unsent changes from the phone. What the reader typed while not a paired
  /// admin stays.
  Future<void> forgetServerKeys() async {
    if (!_loaded) await ready;
    _generation++;
    if (_serverOwner.isEmpty) return;
    _clearServerLayer();
    await _save();
    _changed();
  }

  /// An admin who was made a reader keeps none of the server's keys.
  void _accountChanged() {
    if (_controller.loaded && _controller.notAdmin) {
      unawaited(forgetServerKeys());
    } else {
      notifyListeners();
    }
  }

  Future<void>? _running;
  bool _again = false;

  /// For a paired admin: sends the changes made here, then reads the server's values. It never throws; what could not
  /// be done is done at the next one. A call while one runs makes it go round once more.
  Future<void> sync() {
    final running = _running;
    if (running != null) {
      _again = true;
      return running;
    }
    return _running = () async {
      try {
        do {
          _again = false;
          await _syncOnce();
        } while (_again);
      } finally {
        _running = null;
      }
    }();
  }

  Future<void> _syncOnce() async {
    if (!_loaded) await ready;
    // said again here, so a run that follows a demotion has removed them before it ends
    if (_controller.notAdmin) await forgetServerKeys();
    if (!admin) return;
    final owner = _controller.owner!;
    final generation = _generation;
    bool stale() =>
        generation != _generation || _controller.owner != owner || !admin;
    try {
      if (_serverOwner == owner && _pending.isNotEmpty) {
        final sent = Map.of(_pending);
        try {
          await _controller.withClient(
            (c) => c.putJson(route, {
              for (final e in sent.entries)
                e.key: e.key == SupplierField.googleScrape
                    ? e.value == 'true'
                    : e.value,
            }),
          );
        } on ApiException catch (e) {
          if (stale() || (e.status != 400 && e.status != 422)) rethrow;
          // a change the server will never take: its own value stands. Its words are not kept, as they may quote
          // the key back.
          sent.forEach((f, v) {
            if (_pending[f] == v) _pending.remove(f);
          });
          await _save();
          _changed();
          await dropped?.call([
            RefusedWrite(method: 'PUT', path: route, status: e.status),
          ]);
          return;
        }
        if (stale()) return;
        sent.forEach((f, v) {
          _server[f] = v;
          if (_pending[f] == v) _pending.remove(f);
        });
        await _save();
        _changed();
      }
      if (!await _serverHasValues() || stale()) return;
      final answer = await _controller.withClient(
        (c) => c.getJsonLive(valuesRoute),
      );
      if (stale() || answer is! Map) return;
      _takeOwner();
      _read(answer);
      // what was typed here before this account was paired goes into the fields its server has empty; the switch is
      // not a key, and is left as the server has it
      for (final f in SupplierField.texts) {
        final mine = _own[f] ?? '';
        if (mine.isEmpty || _offeredTo[f] == owner) continue;
        _offeredTo[f] = owner;
        if (_theirs(f).isEmpty && _fitsTheirs(f)) {
          _pending[f] = mine;
          _again = true;
        }
      }
      await _save();
      _changed();
    } on ApiException catch (e) {
      // a server with no such route (404), one that cannot be reached, and one that refuses are all left for later
      if (e.status != 404) {
        _log?.warn(
          'keeping the supplier keys in step failed: ${e.failure.name}${e.status == null ? '' : ' ${e.status}'}',
        );
      }
    } on Object {
      _log?.warn('keeping the supplier keys in step failed');
    }
  }

  /// Whether the server says it can give its keys' values. It is asked what it is if nothing has asked yet.
  Future<bool> _serverHasValues() async {
    var server = _controller.check?.capabilities;
    final url = _controller.serverUrl;
    if (server == null && url != null) {
      server = (await _controller.probe(url)).capabilities;
    }
    return server != null && server.has(valuesFeature);
  }

  /// What the server has, or is about to be sent, for [field].
  String _theirs(String field) => _pending[field] ?? _server[field] ?? '';

  /// Whether what was typed for [field] belongs with the server's other half of the same credential.
  bool _fitsTheirs(String field) {
    bool same(String other) => _theirs(other) == (_own[other] ?? '');
    return switch (field) {
      // only beside the key it was typed with
      SupplierField.tvdbPin =>
        (_own[SupplierField.tvdbKey] ?? '').isNotEmpty &&
            same(SupplierField.tvdbKey),
      SupplierField.igdbClientId =>
        _theirs(SupplierField.igdbSecret).isEmpty ||
            same(SupplierField.igdbSecret),
      SupplierField.igdbSecret =>
        _theirs(SupplierField.igdbClientId).isEmpty ||
            same(SupplierField.igdbClientId),
      _ => true,
    };
  }

  void _read(Map<Object?, Object?> answer) {
    String text(Object? v) => v is String ? v : '';
    _server.clear();
    for (final f in SupplierField.texts) {
      _server[f] = text(answer[f]);
    }
    _server[SupplierField.googleScrape] =
        answer[SupplierField.googleScrape] == true ? 'true' : '';
    _defaults.clear();
    final defaults = answer['default'];
    if (defaults is Map) {
      for (final f in SupplierField.texts) {
        final v = text(defaults[f]);
        if (v.isNotEmpty) _defaults[f] = v;
      }
    }
    _fetched = true;
  }

  @override
  void dispose() {
    _controller.removeListener(_accountChanged);
    pending.dispose();
    super.dispose();
  }
}
