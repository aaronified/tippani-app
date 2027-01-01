import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../settings/settings_store.dart';

/// How the server answered the last request this phone made to it (ADR-0122): it answered, it could not be reached
/// (no network, or too slow), or it answered with a failure of its own (a 5xx). Learnt only from the app's own
/// requests and the reader's Try again; nothing asks on a clock.
enum ServerLink { answering, unreachable, failing }

/// What the server last said, kept on the phone so a screen that only reads still has something to show when
/// the server cannot be reached (ADR-0022).
///
/// WHAT IS KEPT. The answer to a GET, by its path and query, for the paths [isCacheablePath] allows: the screens
/// that display what the server holds (anthologies, contexts, statistics, tags, the people records, Checks, the
/// bin, the metadata console, and the quiz's deck, whose answers have a queue of their own). Not the routes sync reads, because sync treats "the server answered" as fact and an
/// old answer served in its place would look like a server that had lost everything; and not `/auth/me`, whose
/// failure is how the app learns it was unpaired.
///
/// WHERE. [SettingsStore]'s own text storage, one entry per path, so a test needs nothing but mocked preferences.
/// The total is bounded: past [maxBytes] or [maxEntries] the oldest-written entries go, except the pinned
/// ones (anthologies), which are the reader's own work.
class OfflineCache {
  OfflineCache(this._store, {this.maxBytes = 3000000, this.maxEntries = 400});

  final SettingsStore _store;
  final int maxBytes;
  final int maxEntries;

  static const _prefix = 'offline.';
  static const _indexKey = 'offline.index';

  /// When the last answer served from the phone was saved, or null while the last read came from the server.
  /// A screen can say "from this phone, as of …" while it holds a date.
  final ValueNotifier<DateTime?> servedFrom = ValueNotifier(null);

  /// What the server said when it answered a refresh with a refusal while the screen drew the phone's copy (its own
  /// words, possibly empty), or null. The note says "did not accept" rather than "cannot be reached" while it holds
  /// a value, because the server was reached.
  final ValueNotifier<String?> refusal = ValueNotifier(null);

  /// How the server answered the last request made to it (ADR-0122). Every request through a paired client reports
  /// here, so a screen that reads nothing of its own (Home, the shelves) still knows the server is gone.
  final ValueNotifier<ServerLink> link = ValueNotifier(ServerLink.answering);

  /// Whether the reader put the offline strip away. It stays away until the server is answering again and is lost
  /// once more: one dismissal per outage, not one for good.
  final ValueNotifier<bool> stripHidden = ValueNotifier(false);

  /// What became of a request ([now]): a server that was answering and is lost again brings the strip back.
  void noteLink(ServerLink now) {
    if (now != ServerLink.answering && link.value == ServerLink.answering) {
      stripHidden.value = false;
    }
    link.value = now;
    // the server answered: a copy drawn because it could not be reached is no longer the state of the link
    // (ADR-0033's "a read that succeeded is proof the link is up"); a refusal stays, it was the server's word
    if (now == ServerLink.answering &&
        servedFrom.value != null &&
        refusal.value == null) {
      servedFrom.value = null;
    }
  }

  /// The reader put the strip away.
  void hideStrip() => stripHidden.value = true;

  /// The last read was answered from the phone because the server could not be reached.
  void markServed(DateTime at) {
    refusal.value = null;
    servedFrom.value = at;
  }

  /// The server answered a refresh with a refusal ([detail] its words) while the phone's copy is on screen.
  void markRefused(DateTime at, String detail) {
    refusal.value = detail;
    servedFrom.value = at;
  }

  /// The server answered; nothing on screen is the phone's.
  void markFresh() {
    refusal.value = null;
    servedFrom.value = null;
  }

  /// Things to forget along with the cache (a queue of changes made under the pairing that is ending).
  final List<Future<void> Function()> whenCleared = [];

  List<List<Object?>>? _index;

  List<List<Object?>> get _entries {
    final cached = _index;
    if (cached != null) return cached;
    final raw = _store.read(_indexKey);
    var parsed = <List<Object?>>[];
    if (raw != null && raw.isNotEmpty) {
      try {
        final j = jsonDecode(raw);
        if (j is List) {
          parsed = [
            for (final e in j)
              if (e is List && e.length == 2 && e[0] is String && e[1] is int)
                [e[0], e[1]],
          ];
        }
      } on FormatException {
        parsed = [];
      }
    }
    return _index = parsed;
  }

  /// Whether the answer to a GET of [path] is worth keeping.
  static bool isCacheablePath(String path) {
    final p = Uri.parse(path).path;
    // the supplier keys themselves: secrets, which are never kept in the plain preferences (ADR-0155)
    if (p == '/admin/metadata-keys/values') return false;
    for (final prefix in _prefixes) {
      if (p == prefix || p.startsWith('$prefix/')) return true;
    }
    return _context.hasMatch(p);
  }

  static final _context = RegExp(
    r'^/quotes/(annotation|dialogue|utterance)/\d+/context$',
  );

  static const _prefixes = [
    '/anthologies',
    '/stats',
    '/tags',
    '/stickers',
    '/trash',
    '/search/vocabulary',
    '/people',
    '/characters',
    '/cleanup',
    '/corrections',
    '/locators/proposals',
    '/metadata/library',
    '/metadata/duplicates',
    '/metadata/status',
    '/context-rules',
    '/sources/all',
    '/sources/mounts',
    '/admin/users',
    '/admin/mounts',
    '/admin/metadata-keys',
    '/admin/update/check',
    '/admin/backup',
    '/jobs/common',
    '/review/daily',
    '/review/practice',
    '/review/scores',
    '/import/staged',
    '/auth/devices',
    '/admin/maintenance/sources',
    '/quotes/starters',
    '/locales',
  ];

  static bool _pinned(String key) => key.startsWith('/anthologies');

  /// The saved answer for [key] and when it was saved, or null.
  ({String body, DateTime at})? read(String key) {
    final raw = _store.read('$_prefix$key');
    if (raw == null) return null;
    try {
      final j = jsonDecode(raw);
      if (j is Map && j['b'] is String && j['t'] is int) {
        return (
          body: j['b'] as String,
          at: DateTime.fromMillisecondsSinceEpoch(j['t'] as int),
        );
      }
    } on FormatException {
      // fall through: a damaged entry is a missing one
    }
    return null;
  }

  /// When the last change was made through the app to each part of the server (by the first segment of the path),
  /// so a screen does not draw a copy older than a change the reader just made (ADR-0032). Kept in memory: it
  /// matters for the session that made the change.
  final Map<String, DateTime> _wrote = {};

  /// The parts of the server a change to the key also changes the answers of.
  static const _alsoChanges = {
    '/quotes': ['/stats', '/tags', '/people', '/characters', '/search'],
    '/books': ['/stats', '/people', '/characters', '/metadata', '/search'],
    '/movies': ['/stats', '/people', '/characters', '/metadata', '/search'],
    '/people': ['/stats', '/characters', '/search'],
    '/characters': ['/stats', '/people', '/search'],
    '/tags': ['/stats', '/search'],
    '/metadata': ['/stats', '/people', '/characters'],
    '/cleanup': ['/stats', '/corrections', '/locators'],
    '/corrections': ['/stats', '/cleanup', '/locators'],
    '/locators': ['/cleanup', '/corrections'],
  };

  static String _head(String path) {
    final p = Uri.parse(path).path;
    final i = p.indexOf('/', 1);
    return i < 0 ? p : p.substring(0, i);
  }

  /// Records that the app changed something on the server at [path].
  void noteWrite(String path, {DateTime? at}) {
    final when = at ?? DateTime.now();
    final head = _head(path);
    for (final h in [head, ...?_alsoChanges[head]]) {
      _wrote[h] = when;
    }
  }

  /// [read] for a screen that draws the copy first: null when a change made through the app since the copy was
  /// saved means it is no longer the latest word. [read] itself still serves it when the server cannot be reached.
  ({String body, DateTime at})? readForDraw(String key) {
    final kept = read(key);
    if (kept == null) return null;
    final w = _wrote[_head(key)];
    if (w != null && kept.at.isBefore(w)) return null;
    return kept;
  }

  /// Keeps [body] as the answer for [key], and drops the oldest entries if the cache is over its bounds. An answer
  /// larger than the whole cache is not kept (it would push out everything else and then itself).
  Future<void> write(String key, String body, {DateTime? at}) async {
    final entry = jsonEncode({
      'b': body,
      't': (at ?? DateTime.now()).millisecondsSinceEpoch,
    });
    if (entry.length > (_pinned(key) ? maxPinnedBytes : maxBytes)) return;
    final entries = _entries;
    final i = entries.indexWhere((e) => e[0] == key);
    if (i >= 0) entries.removeAt(i);
    entries.add([key, entry.length]);
    await _trim(entries);
    // the index first: an entry the index does not name could never be found again to be forgotten
    await _store.write(_indexKey, jsonEncode(entries));
    await _store.write('$_prefix$key', entry);
  }

  /// The share of the cache the reader's own work (anthologies) may fill, so it cannot starve the rest.
  int get maxPinnedBytes => maxBytes * 2 ~/ 3;

  Future<void> _trim(List<List<Object?>> entries) async {
    int total(bool pinned) => entries
        .where((e) => _pinned(e[0] as String) == pinned)
        .fold<int>(0, (n, e) => n + (e[1] as int));
    // pinned entries keep to their own share: past it the oldest of them go
    while (total(true) > maxPinnedBytes) {
      final victim = entries.indexWhere((e) => _pinned(e[0] as String));
      final key = entries.removeAt(victim)[0] as String;
      await _store.remove('$_prefix$key');
    }
    while (entries.length > maxEntries ||
        total(true) + total(false) > maxBytes) {
      final victim = entries.indexWhere((e) => !_pinned(e[0] as String));
      if (victim < 0) return;
      final key = entries.removeAt(victim)[0] as String;
      await _store.remove('$_prefix$key');
    }
  }

  /// Forgets one answer.
  Future<void> remove(String key) async {
    final entries = _entries;
    entries.removeWhere((e) => e[0] == key);
    await _store.remove('$_prefix$key');
    await _store.write(_indexKey, jsonEncode(entries));
  }

  static const _ownerKey = 'offline.owner';

  /// Says whose answers are kept ([owner]: the server and the account on it). When they were kept for another
  /// server or another account, they are forgotten first, so a copy is never drawn under a pairing it was not
  /// written for (ADR-0032). Nothing recorded yet (a phone that kept answers before owners were recorded) is
  /// adopted, not cleared: clearing would also forget the changes waiting in a queue.
  Future<void> ownedBy(String owner) async {
    final was = _store.read(_ownerKey);
    if (was != null && was != owner) await clear();
    await _store.write(_ownerKey, owner);
  }

  /// Forgets everything kept (the phone was unpaired from this server: another account's answers must not
  /// show under the next one).
  Future<void> clear() async {
    // every key of the family, not only those the index names: an entry written just before the app stopped
    // may not be in it
    for (final k in _store.keys.where((k) => k.startsWith(_prefix)).toList()) {
      await _store.remove(k);
    }
    _index = [];
    _wrote.clear();
    markFresh();
    link.value = ServerLink.answering;
    for (final forget in List.of(whenCleared)) {
      // one that fails must not leave the rest undone: the queues that must not outlive the pairing are among them
      try {
        await forget();
      } on Object {
        // carried on
      }
    }
  }
}
