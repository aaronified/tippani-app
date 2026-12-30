import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../app_controller.dart';
import '../harness/app_log.dart';
import '../settings/settings_store.dart';
import 'api_client.dart';

/// A change made with no server that the server then would not take: what was asked, and the server's reason.
class RefusedWrite {
  const RefusedWrite({
    required this.method,
    required this.path,
    this.name = '',
    this.to = '',
    this.reason = '',
    this.status,
  });

  factory RefusedWrite.fromJson(Map<String, Object?> j) => RefusedWrite(
    method: '${j['method'] ?? ''}',
    path: '${j['path'] ?? ''}',
    name: '${j['name'] ?? ''}',
    to: '${j['to'] ?? ''}',
    reason: '${j['reason'] ?? ''}',
    status: (j['status'] as num?)?.toInt(),
  );

  final String method, path;

  /// What the change was to (a tag's name before it, a binned item's words); empty where it was not known.
  final String name;

  /// The new name a change asked for, where it asked for one.
  final String to;

  /// The server's own words, empty where it gave none.
  final String reason;
  final int? status;

  Map<String, Object?> toJson() => {
    'method': method,
    'path': path,
    'name': name,
    'to': to,
    'reason': reason,
    'status': status,
  };
}

/// A queued change that is more than its one request: what it asks can only be worked out when it is sent, and what
/// comes of it is for the library to apply. Its operation names it in `do` ([OfflineWrites.kinds]).
abstract interface class QueuedChange {
  /// Whether it can be asked now. False leaves it in the queue without holding up what is behind it.
  Future<bool> ready(Map<String, Object?> op);

  /// Asks it, and returns what [taken] applies.
  Future<Object?> send(ApiClient client, Map<String, Object?> op);

  Future<void> taken(Map<String, Object?> op, Object? answer);

  /// The server would not take it. True to list it for the reader with the others.
  Future<bool> refused(Map<String, Object?> op, ApiException e);
}

/// Small server writes that wait for the server when there is none (ADR-0022): a tag's name, colour or style, a
/// tag deleted, a context rule, an item restored from the bin. They are kept in the phone's own storage and
/// sent in the order they were made the next time the server answers, each one shown at once on the kept copy
/// of the screen it changes. What cannot be undone or has to be answered (merging tags, emptying the bin, a
/// password) is not queued, and says it needs the server.
///
/// A change the server refuses (a name that exists, an item already gone) is dropped and listed in [problems],
/// which Home shows until the reader clears it (ADR-0146); one it could not be asked about stays and is tried
/// again. The queue and the list go when the pairing does, so neither reaches another account. The one exception is
/// a change marked `outlives` (a quote moved onto a work): it stays, and its [QueuedChange] says who it may be sent
/// to.
class OfflineWrites {
  OfflineWrites(this._controller, this._store, {this._log}) {
    pending.value = _load().length;
    problems.value = _loadRefused();
    _controller.offline.whenCleared.add(() async {
      // what still has to be done to the library the server holds stays, and names its account (ADR-0165)
      await _save([
        for (final op in _load())
          if (op['outlives'] == true) op,
      ]);
      await dismiss();
    });
  }

  static const _key = 'outbox.writes';
  static const _refusedKey = 'outbox.writes.refused';

  final AppController _controller;
  final SettingsStore _store;
  final AppLog? _log;

  /// How many changes wait.
  final pending = ValueNotifier<int>(0);

  /// What the server refused and the phone dropped, oldest first (each is also written to the app log). It is kept
  /// on the phone until [dismiss].
  final problems = ValueNotifier<List<RefusedWrite>>(const []);

  bool _flushing = false;

  /// The changes that are more than their request, by the name their operations carry.
  final kinds = <String, QueuedChange>{};

  QueuedChange? _kind(Map<String, Object?> op) => kinds[op['do']];

  Future<bool> _ready(Map<String, Object?> op) async =>
      await _kind(op)?.ready(op) ?? true;

  /// Whether any waiting change could be asked now: one made after it must wait behind it.
  Future<bool> _anyReady() async {
    for (final op in _load()) {
      if (await _ready(op)) return true;
    }
    return false;
  }

  /// The operations of one kind that wait, oldest first.
  List<Map<String, Object?>> queued(String kind) => pending.value == 0
      ? const []
      : [
          for (final op in _load())
            if (op['do'] == kind) op,
        ];

  List<Map<String, Object?>> _load() {
    final raw = _store.read(_key);
    if (raw == null || raw.isEmpty) return [];
    try {
      return [
        for (final e in jsonDecode(raw) as List)
          Map<String, Object?>.from(e as Map),
      ];
    } on Object {
      return [];
    }
  }

  Future<void> _save(List<Map<String, Object?>> ops) async {
    if (ops.isEmpty) {
      await _store.remove(_key);
    } else {
      await _store.write(_key, jsonEncode(ops));
    }
    pending.value = ops.length;
  }

  List<RefusedWrite> _loadRefused() {
    final raw = _store.read(_refusedKey);
    if (raw == null || raw.isEmpty) return const [];
    try {
      return [
        for (final e in jsonDecode(raw) as List)
          RefusedWrite.fromJson(Map<String, Object?>.from(e as Map)),
      ];
    } on Object {
      return const [];
    }
  }

  /// The reader has read what was not taken: it is cleared.
  Future<void> dismiss() async {
    problems.value = const [];
    await _store.remove(_refusedKey);
  }

  static bool _waits(ApiException e) =>
      e.failure == ApiFailure.network ||
      e.failure == ApiFailure.timeout ||
      e.failure == ApiFailure.rateLimited ||
      (e.failure == ApiFailure.server && (e.status ?? 0) >= 502);

  Future<Object?> _send(Map<String, Object?> op) async {
    final path = op['path'] as String;
    final body = op['body'] is Map
        ? Map<String, Object?>.from(op['body'] as Map)
        : <String, Object?>{};
    // THE TYPE ARGUMENT IS NOT OPTIONAL. Left to be inferred, withClient's result type becomes the Future the
    // closure returns, nothing waits for the request, and the client is closed with the request still in flight:
    // every queued write was then cut off on a real connection. The mock client the other tests use cannot
    // show that; offline_writes_wire_test.dart can.
    return _controller.withClient<Object?>((c) async {
      final kind = _kind(op);
      if (kind != null) return await kind.send(c, op);
      switch (op['method']) {
        case 'PUT':
          return await c.putJson(path, body);
        case 'POST':
          return await c.postJson(
            path,
            body,
            idempotencyKey: op['key'] as String?,
          );
        default:
          return await c.delete(path);
      }
    });
  }

  /// Makes [method] [path] with [body]: at once when the server answers, otherwise kept, with [local] applied to
  /// the screens' kept copy so the change shows. [sent] is true when it went (with the server's [answer]) and false
  /// when it waits. A refusal, or an error that is not a wait, is thrown as the [ApiException] it is. [name] is what
  /// the change is to, as the reader knows it, to say which one a later refusal was about. [idempotencyKey] is sent
  /// with a POST, so one sent twice is taken once; with [goneIsDone] a "not found" for a change already waiting is
  /// not listed as refused, because what it was to is no longer asked. [more] is kept on the operation, for a
  /// [QueuedChange].
  Future<({bool sent, Object? answer})> write(
    String method,
    String path,
    Map<String, Object?>? body, {
    required Future<void> Function() local,
    String name = '',
    String? idempotencyKey,
    bool goneIsDone = false,
    Map<String, Object?> more = const {},
  }) async {
    // nothing is kept for a phone that is not paired: the queue would be sent to whichever account pairs next
    if (!_controller.paired) {
      throw const ApiException(ApiFailure.unauthorised, 'not paired');
    }
    if (_load().isNotEmpty) await flush();
    // the flush above can end the pairing (a refused token clears the queue): nothing is kept after that either
    if (!_controller.paired) {
      throw const ApiException(ApiFailure.unauthorised, 'not paired');
    }
    final op = <String, Object?>{
      ..._op(method, path, name, idempotencyKey, more),
      'body': ?body,
      if (goneIsDone) 'gone_is_done': true,
    };
    if (!await _anyReady() && await _ready(op)) {
      try {
        final answer = await _send(op);
        await _kind(op)?.taken(op, answer);
        return (sent: true, answer: answer);
      } on ApiException catch (e) {
        if (!_waits(e)) rethrow;
      }
    }
    await _save(_load()..add(op));
    await local();
    return (sent: false, answer: null);
  }

  static Map<String, Object?> _op(
    String method,
    String path,
    String name,
    String? key,
    Map<String, Object?> more,
  ) => {
    ...more,
    'method': method,
    'path': path,
    if (name.isNotEmpty) 'name': name,
    'key': ?key,
  };

  /// Keeps a change that cannot be asked at all (the phone is not paired) and applies [local]. Only for one that
  /// says in [more] who it may be sent to and that it `outlives` the pairing.
  Future<void> keep(
    String method,
    String path, {
    required Future<void> Function() local,
    required Map<String, Object?> more,
    String name = '',
    String? idempotencyKey,
  }) async {
    assert(more['outlives'] == true);
    await _save(_load()..add(_op(method, path, name, idempotencyKey, more)));
    await local();
  }

  /// Keeps [more] on the waiting change [op]: something found out about it that a later try must know. [op] takes it
  /// too, so a change being asked right now is still known for the one that waits.
  Future<void> learned(
    Map<String, Object?> op,
    Map<String, Object?> more,
  ) async {
    final was = jsonEncode(op);
    op.addAll(more);
    final now = _load();
    final at = now.indexWhere((o) => jsonEncode(o) == was);
    if (at < 0) return;
    now[at] = op;
    await _save(now);
  }

  /// Whether a change to [path] waits to be sent. The sync reads it so a server answer does not undo a change that
  /// is still on its way.
  bool hasPending(String path) => _load().any((op) => op['path'] == path);

  /// [hasPending] for an address many changes share: whether one waits whose body [matches].
  bool hasPendingBody(String path, bool Function(Object? body) matches) =>
      _load().any((op) => op['path'] == path && matches(op['body']));

  /// Sends what waits, in order. Stops at the first change the server cannot be asked about; one that is not ready
  /// ([QueuedChange.ready]) is passed over. Returns how many are left.
  Future<int> flush() async {
    if (_flushing || !_controller.paired) return _load().length;
    _flushing = true;
    try {
      final refused = <RefusedWrite>[];
      final passed = <String>{};
      while (true) {
        final op = _load()
            .where((o) => !passed.contains(jsonEncode(o)))
            .firstOrNull;
        if (op == null) break;
        final said = jsonEncode(op);
        if (!await _ready(op)) {
          passed.add(said);
          continue;
        }
        try {
          final answer = await _send(op);
          await _kind(op)?.taken(op, answer);
        } on ApiException catch (e) {
          if (_waits(e) || e.failure == ApiFailure.unauthorised) break;
          // the same key still being answered: its answer is on the way. A 409 that names a work is the server's
          // answer about that work (a quote it already holds), not a wait.
          final about = e.body;
          if (e.status == 409 &&
              op['key'] != null &&
              !(about is Map && about['work'] != null)) {
            break;
          }
          final body = op['body'];
          final moot = e.status == 404 && op['gone_is_done'] == true;
          if (!moot && (await _kind(op)?.refused(op, e) ?? true)) {
            refused.add(
              RefusedWrite(
                method: '${op['method']}',
                path: '${op['path']}',
                name: '${op['name'] ?? ''}',
                to: body is Map ? '${body['name'] ?? ''}' : '',
                reason: e.detail,
                status: e.status,
              ),
            );
          }
        }
        // read again: a change made while this one was out is kept
        final now = _load();
        // as it says now: a change may have learned something while it was asked ([learned])
        final asked = jsonEncode(op);
        final at = now.indexWhere((o) => jsonEncode(o) == asked);
        if (at >= 0) now.removeAt(at);
        await _save(now);
      }
      for (final r in refused) {
        final said = r.reason.isEmpty
            ? '${r.method} ${r.path} was refused (${r.status ?? '?'})'
            : r.reason;
        _log?.warn('a change made offline was refused and dropped: $said');
      }
      // a share the server would not note costs the reader nothing they asked for (tellSharedThrough), so it is
      // only logged; and a pairing that ended on the way takes the list with it
      final told = [
        for (final r in refused)
          if (r.path != '/review/seen') r,
      ];
      await _list(told);
      return _load().length;
    } finally {
      _flushing = false;
    }
  }

  /// Lists what another queue had to drop (a setting, a change to an anthology) with this one's, so the reader is
  /// told of it in the same way and it is kept like the rest.
  Future<void> refuse(List<RefusedWrite> dropped) async {
    for (final r in dropped) {
      _log?.warn(
        'a change made offline was dropped: ${r.method} ${r.path} (${r.status ?? 'not sent'})',
      );
    }
    await _list(dropped);
  }

  Future<void> _list(List<RefusedWrite> dropped) async {
    if (dropped.isEmpty || !_controller.paired) return;
    problems.value = [...problems.value, ...dropped];
    await _store.write(
      _refusedKey,
      jsonEncode([for (final r in problems.value) r.toJson()]),
    );
  }

  /// Changes the kept answer to GET [path], if one is kept: [change] gets the decoded JSON and returns the new
  /// value. This is how a queued change shows on the screen it belongs to.
  Future<void> patchKept(
    String path,
    Object? Function(Object? json) change,
  ) async {
    final kept = _controller.offline.read(path);
    if (kept == null) return;
    try {
      final next = change(jsonDecode(kept.body));
      await _controller.offline.write(path, jsonEncode(next), at: kept.at);
    } on Object {
      // a copy that cannot be read is left as it is
    }
  }
}
