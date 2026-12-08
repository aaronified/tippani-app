import 'package:sqflite/sqflite.dart';

/// What form of a work a source holds.
enum EditionType { audio, file, video }

/// Whether the source still has it.
enum EditionState { linked, missing }

/// One form of a work on one source: the audiobook of a book on Audiobookshelf, say. A work can have several;
/// a work with none is "quotes only", as every book was before sources.
class Edition {
  const Edition({
    required this.workId,
    required this.type,
    required this.sourceId,
    required this.remoteId,
    this.state = EditionState.linked,
    this.matchedBy = 'created',
    this.batchId = 0,
  });

  final int workId;
  final EditionType type;

  /// Which source, for the account in use (`abs` for Audiobookshelf).
  final String sourceId;

  /// The item's id on that source.
  final String remoteId;
  final EditionState state;

  /// `created` (the mirror made the work), `title_creator` (matched silently) or `user` (linked by hand).
  final String matchedBy;

  /// The mirror run that made this edition, so the run can be undone.
  final int batchId;

  Edition copyWith({int? workId, EditionState? state, String? matchedBy}) =>
      Edition(
        workId: workId ?? this.workId,
        type: type,
        sourceId: sourceId,
        remoteId: remoteId,
        state: state ?? this.state,
        matchedBy: matchedBy ?? this.matchedBy,
        batchId: batchId,
      );
}

/// One run of the mirror: when, which source, what it did. Kept so a run can be reported and undone.
class MirrorBatch {
  const MirrorBatch({
    required this.id,
    required this.sourceId,
    required this.started,
    this.finished,
    this.created = 0,
    this.linked = 0,
    this.undone = false,
  });

  final int id;
  final String sourceId;
  final DateTime started;
  final DateTime? finished;
  final int created, linked;
  final bool undone;
}

/// Where editions and mirror runs are kept.
abstract interface class EditionStore {
  Future<List<Edition>> editionsOf(int workId);
  Future<Edition?> byRemote(String sourceId, String remoteId);
  Future<List<Edition>> forSource(String sourceId);
  Future<void> put(Edition e);

  /// [put] for many, as one write: a mirror run's page of books.
  Future<void> putAll(List<Edition> all);
  Future<void> remove(String sourceId, String remoteId);

  /// [remove] for many, as one write.
  Future<void> removeAll(List<Edition> all);

  /// Every work that has at least one edition of [type].
  Future<Set<int>> workIdsWith(EditionType type);

  Future<int> startBatch(String sourceId, DateTime now);
  Future<void> finishBatch(
    int id, {
    required DateTime now,
    required int created,
    required int linked,
  });
  Future<MirrorBatch?> batch(int id);
  Future<MirrorBatch?> lastBatch(String sourceId);
  Future<void> markUndone(int id);
  Future<List<Edition>> inBatch(int id);
}

class MemoryEditionStore implements EditionStore {
  final _editions = <String, Edition>{};
  final _batches = <int, MirrorBatch>{};
  var _next = 0;

  String _key(String s, String r) => '$s\u0000$r';

  @override
  Future<List<Edition>> editionsOf(int workId) async => [
    for (final e in _editions.values)
      if (e.workId == workId) e,
  ];

  @override
  Future<Edition?> byRemote(String sourceId, String remoteId) async =>
      _editions[_key(sourceId, remoteId)];

  @override
  Future<List<Edition>> forSource(String sourceId) async => [
    for (final e in _editions.values)
      if (e.sourceId == sourceId) e,
  ];

  @override
  Future<void> put(Edition e) async =>
      _editions[_key(e.sourceId, e.remoteId)] = e;

  @override
  Future<void> putAll(List<Edition> all) async {
    for (final e in all) {
      await put(e);
    }
  }

  @override
  Future<void> remove(String sourceId, String remoteId) async =>
      _editions.remove(_key(sourceId, remoteId));

  @override
  Future<void> removeAll(List<Edition> all) async {
    for (final e in all) {
      await remove(e.sourceId, e.remoteId);
    }
  }

  @override
  Future<Set<int>> workIdsWith(EditionType type) async => {
    for (final e in _editions.values)
      if (e.type == type) e.workId,
  };

  @override
  Future<int> startBatch(String sourceId, DateTime now) async {
    final id = ++_next;
    _batches[id] = MirrorBatch(id: id, sourceId: sourceId, started: now);
    return id;
  }

  @override
  Future<void> finishBatch(
    int id, {
    required DateTime now,
    required int created,
    required int linked,
  }) async {
    final b = _batches[id]!;
    _batches[id] = MirrorBatch(
      id: id,
      sourceId: b.sourceId,
      started: b.started,
      finished: now,
      created: created,
      linked: linked,
    );
  }

  @override
  Future<MirrorBatch?> batch(int id) async => _batches[id];

  @override
  Future<MirrorBatch?> lastBatch(String sourceId) async {
    MirrorBatch? last;
    for (final b in _batches.values) {
      if (b.sourceId == sourceId && !b.undone && b.finished != null) last = b;
    }
    return last;
  }

  @override
  Future<void> markUndone(int id) async {
    final b = _batches[id];
    if (b == null) return;
    _batches[id] = MirrorBatch(
      id: id,
      sourceId: b.sourceId,
      started: b.started,
      finished: b.finished,
      created: b.created,
      linked: b.linked,
      undone: true,
    );
  }

  @override
  Future<List<Edition>> inBatch(int id) async => [
    for (final e in _editions.values)
      if (e.batchId == id) e,
  ];
}

/// Editions in a SQLite file of their own, beside the library. A source being down or removed never touches the
/// library's own tables, and the library's migrations stay as they were.
class SqliteEditionStore implements EditionStore {
  SqliteEditionStore(this._db);

  final Database _db;

  static Future<SqliteEditionStore> open(
    String path, {
    bool singleInstance = true,
  }) async {
    final db = await openDatabase(
      path,
      version: 1,
      singleInstance: singleInstance,
      onCreate: (db, v) async {
        await db.execute('''
          CREATE TABLE editions (
            source_id TEXT NOT NULL,
            remote_id TEXT NOT NULL,
            work_id INTEGER NOT NULL,
            type TEXT NOT NULL,
            state TEXT NOT NULL,
            matched_by TEXT NOT NULL,
            batch_id INTEGER NOT NULL,
            PRIMARY KEY (source_id, remote_id)
          )''');
        await db.execute('CREATE INDEX editions_work ON editions(work_id)');
        await db.execute('''
          CREATE TABLE mirror_batches (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            source_id TEXT NOT NULL,
            started INTEGER NOT NULL,
            finished INTEGER,
            created INTEGER NOT NULL DEFAULT 0,
            linked INTEGER NOT NULL DEFAULT 0,
            undone INTEGER NOT NULL DEFAULT 0
          )''');
      },
    );
    return SqliteEditionStore(db);
  }

  static Edition _edition(Map<String, Object?> r) => Edition(
    workId: r['work_id'] as int,
    type: EditionType.values.firstWhere(
      (t) => t.name == r['type'],
      orElse: () => EditionType.audio,
    ),
    sourceId: r['source_id'] as String,
    remoteId: r['remote_id'] as String,
    state: r['state'] == 'missing' ? EditionState.missing : EditionState.linked,
    matchedBy: r['matched_by'] as String,
    batchId: r['batch_id'] as int,
  );

  static MirrorBatch _batchOf(Map<String, Object?> r) => MirrorBatch(
    id: r['id'] as int,
    sourceId: r['source_id'] as String,
    started: DateTime.fromMillisecondsSinceEpoch(r['started'] as int),
    finished: r['finished'] == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(r['finished'] as int),
    created: r['created'] as int,
    linked: r['linked'] as int,
    undone: r['undone'] == 1,
  );

  @override
  Future<List<Edition>> editionsOf(int workId) async => [
    for (final r in await _db.query(
      'editions',
      where: 'work_id = ?',
      whereArgs: [workId],
    ))
      _edition(r),
  ];

  @override
  Future<Edition?> byRemote(String sourceId, String remoteId) async {
    final rows = await _db.query(
      'editions',
      where: 'source_id = ? AND remote_id = ?',
      whereArgs: [sourceId, remoteId],
    );
    return rows.isEmpty ? null : _edition(rows.first);
  }

  @override
  Future<List<Edition>> forSource(String sourceId) async => [
    for (final r in await _db.query(
      'editions',
      where: 'source_id = ?',
      whereArgs: [sourceId],
    ))
      _edition(r),
  ];

  @override
  Future<void> put(Edition e) => _db.insert(
    'editions',
    _row(e),
    conflictAlgorithm: ConflictAlgorithm.replace,
  );

  static Map<String, Object?> _row(Edition e) => {
    'source_id': e.sourceId,
    'remote_id': e.remoteId,
    'work_id': e.workId,
    'type': e.type.name,
    'state': e.state.name,
    'matched_by': e.matchedBy,
    'batch_id': e.batchId,
  };

  @override
  Future<void> putAll(List<Edition> all) async {
    if (all.isEmpty) return;
    final b = _db.batch();
    for (final e in all) {
      b.insert(
        'editions',
        _row(e),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    await b.commit(noResult: true);
  }

  @override
  Future<void> removeAll(List<Edition> all) async {
    if (all.isEmpty) return;
    final b = _db.batch();
    for (final e in all) {
      b.delete(
        'editions',
        where: 'source_id = ? AND remote_id = ?',
        whereArgs: [e.sourceId, e.remoteId],
      );
    }
    await b.commit(noResult: true);
  }

  @override
  Future<void> remove(String sourceId, String remoteId) => _db.delete(
    'editions',
    where: 'source_id = ? AND remote_id = ?',
    whereArgs: [sourceId, remoteId],
  );

  @override
  Future<Set<int>> workIdsWith(EditionType type) async => {
    for (final r in await _db.query(
      'editions',
      columns: ['work_id'],
      where: 'type = ?',
      whereArgs: [type.name],
      distinct: true,
    ))
      r['work_id'] as int,
  };

  @override
  Future<int> startBatch(String sourceId, DateTime now) => _db.insert(
    'mirror_batches',
    {'source_id': sourceId, 'started': now.millisecondsSinceEpoch},
  );

  @override
  Future<void> finishBatch(
    int id, {
    required DateTime now,
    required int created,
    required int linked,
  }) => _db.update(
    'mirror_batches',
    {
      'finished': now.millisecondsSinceEpoch,
      'created': created,
      'linked': linked,
    },
    where: 'id = ?',
    whereArgs: [id],
  );

  @override
  Future<MirrorBatch?> batch(int id) async {
    final rows = await _db.query(
      'mirror_batches',
      where: 'id = ?',
      whereArgs: [id],
    );
    return rows.isEmpty ? null : _batchOf(rows.first);
  }

  @override
  Future<MirrorBatch?> lastBatch(String sourceId) async {
    final rows = await _db.query(
      'mirror_batches',
      where: 'source_id = ? AND undone = 0 AND finished IS NOT NULL',
      whereArgs: [sourceId],
      orderBy: 'id DESC',
      limit: 1,
    );
    return rows.isEmpty ? null : _batchOf(rows.first);
  }

  @override
  Future<void> markUndone(int id) => _db.update(
    'mirror_batches',
    {'undone': 1},
    where: 'id = ?',
    whereArgs: [id],
  );

  @override
  Future<List<Edition>> inBatch(int id) async => [
    for (final r in await _db.query(
      'editions',
      where: 'batch_id = ?',
      whereArgs: [id],
    ))
      _edition(r),
  ];
}
