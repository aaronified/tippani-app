import 'dart:convert';

import '../library/kind_fields.dart';
import '../library/models.dart';

/// Which of the server's tables an item lives in. Their ids overlap (book 5 and film 5 both exist), so an id
/// means nothing without it.
enum Realm { book, screen, loose }

Realm realmOfKind(WorkKind k) =>
    k == WorkKind.film || k == WorkKind.show || k == WorkKind.game
    ? Realm.screen
    : Realm.book;

/// The realm a quote belongs to on the server, given its work (null for a standalone quote).
Realm realmOfQuote(Work? w) => w == null ? Realm.loose : realmOfKind(w.kind);

/// The server's route for a work in [r] and for a quote in it.
String workRoute(Realm r) => r == Realm.screen ? '/movies' : '/books';
String quoteRoute(Realm r) => switch (r) {
  Realm.book => '/annotations',
  Realm.screen => '/dialogues',
  Realm.loose => '/quotes',
};

typedef Fields = Map<String, Object?>;

String _s(Object? v) => v is String ? v.trim() : '';

List<String> _tags(Object? v) {
  final seen = <String>{};
  final out = <String>[];
  if (v is List) {
    for (final t in v) {
      final name = _s(t);
      if (name.isNotEmpty && seen.add(name.toLowerCase())) {
        out.add(name.toLowerCase());
      }
    }
  }
  return out..sort();
}

/// What a work says, in a shape both sides can be compared in: only what the server also holds, so a field the
/// server cannot keep never makes the two look different. (A work's language is not held by the server's list,
/// so it is not compared; a book and an "other" are one thing to the server.) [monthDay] is false against an older
/// server, which keeps no month and day beside a year.
Fields workFields(Work w, {bool monthDay = true}) => {
  'kind': realmOfKind(w.kind) == Realm.screen ? w.kind.name : 'book',
  'title': w.title.trim(),
  'creator': w.creator.trim(),
  'year': w.year == null || w.year == 0 ? null : w.year,
  // only said when it is, so a work that never had it keeps the fingerprint it was last agreed under
  if (w.year != null && w.year != 0 && w.yearCirca) 'circa': true,
  if (monthDay && w.year != null && w.year != 0 && w.monthDay.isNotEmpty)
    'month_day': w.monthDay,
};

/// The server's name for a work's month and day.
String monthDayKey(Realm r) =>
    r == Realm.screen ? 'release_md' : 'published_md';

/// The same shape, read from a row of the server's `/books` or `/movies` list.
Fields serverWorkFields(Map row, Realm realm) {
  final year = realm == Realm.screen
      ? row['release_year']
      : row['published_year'];
  final media = _s(row['media_type']);
  return {
    'kind': realm == Realm.screen
        ? (media == 'movie' || media.isEmpty ? 'film' : media)
        : 'book',
    'title': _s(row['title']),
    'creator': _s(realm == Realm.screen ? row['director'] : row['author']),
    'year': year is int && year != 0 ? year : null,
    if (year is int &&
        year != 0 &&
        row[realm == Realm.screen ? 'release_circa' : 'published_circa'] ==
            true)
      'circa': true,
    if (year is int && year != 0 && _s(row[monthDayKey(realm)]).isNotEmpty)
      'month_day': _s(row[monthDayKey(realm)]),
  };
}

/// What a quote says, in the same comparable shape. A film's chapter has nowhere to live on the server, so it
/// is left out for a quote in [realm] screen.
Fields quoteFields(Quote q, Realm realm) => {
  'text': q.text.trim(),
  'translation': q.translation.trim(),
  'language': q.language.trim(),
  'speaker': q.speaker.trim(),
  'chapter': realm == Realm.screen ? '' : q.chapter.trim(),
  'location': q.location.trim(),
  'note': q.note.trim(),
  'color': quoteColors.contains(q.color) ? q.color : 'yellow',
  'favorite': q.favorite,
  'tags': _tags(q.tags),
  ..._kindKeys(realm == Realm.loose ? q.kindFields.toServer() : const {}),
};

/// The same shape, read from a row of the server's `/annotations`, `/dialogues` or `/quotes` list.
Fields serverQuoteFields(Map row, Realm realm) {
  final color = _s(row['color']);
  return {
    'text': _s(row['quote']),
    'translation': _s(row['translation']),
    'language': _s(row['language']),
    'speaker': _s(realm == Realm.loose ? row['speaker'] : row['character']),
    'chapter': switch (realm) {
      Realm.book => _s(row['chapter']),
      Realm.screen => '',
      Realm.loose => _s(row['occasion']),
    },
    'location': _s(switch (realm) {
      Realm.book => row['location'],
      Realm.screen => row['timestamp'],
      Realm.loose => row['place'],
    }),
    'note': _s(row['note']),
    'color': quoteColors.contains(color) ? color : 'yellow',
    'favorite': row['favorite'] == true,
    'tags': _tags(row['tags']),
    ..._kindKeys(
      realm == Realm.loose ? KindFields.fromServer(row).toServer() : const {},
    ),
  };
}

/// A standalone quote's kind fields, and only the ones that say something. A fingerprint written before these
/// existed had no such keys, so leaving the empty ones out keeps every quote's agreement with the server intact
/// instead of marking the whole library changed on the first sync after the upgrade.
Map<String, Object?> _kindKeys(Map<String, Object?> all) => {
  for (final e in all.entries)
    if (e.value != '' && e.value != false) 'kf_${e.key}': e.value,
};

/// A short, stable fingerprint of [fields] (FNV-1a over their canonical JSON). It is only ever compared with
/// another fingerprint made the same way, so a collision would need two different quotes to agree on 64 bits.
String fingerprint(Fields fields) {
  final keys = fields.keys.toList()..sort();
  final text = jsonEncode({for (final k in keys) k: fields[k]});
  // The FNV offset basis, written so it also compiles for the browser preview (a 64-bit literal does not); on the
  // phone it is the same 64 bits as 0xcbf29ce484222325, so every stored fingerprint still matches.
  var h = BigInt.parse('cbf29ce484222325', radix: 16).toSigned(64).toInt();
  for (final b in utf8.encode(text)) {
    h ^= b;
    h *= 0x100000001b3;
  }
  return h.toRadixString(16).padLeft(16, '0');
}

final _spaces = RegExp(r'\s+');

/// [s] case and spacing aside: what [sameWork] and [sameWords] compare, and so the key a list of candidates is
/// indexed by ([WorkTwins], [QuoteTwins]) to find the same matches without comparing every pair.
String squash(String s) => s.trim().toLowerCase().replaceAll(_spaces, ' ');

String _squash(String s) => squash(s);

/// Two works (in the same realm) are taken for one when their titles read alike, case and spacing aside, and
/// their creators agree or one side has none. Used to link a phone work that was never sent to the server's copy
/// instead of bringing that copy down as a second one.
bool sameWork(String titleA, String creatorA, String titleB, String creatorB) {
  final t = _squash(titleA);
  if (t.isEmpty || t != _squash(titleB)) {
    return false;
  }
  final a = _squash(creatorA), b = _squash(creatorB);
  return a.isEmpty || b.isEmpty || a == b;
}

/// Two quotes' words are the same, case and spacing aside.
bool sameWords(String a, String b) {
  final s = _squash(a);
  return s.isNotEmpty && s == _squash(b);
}

/// A short key for a quote's words, case and spacing aside, so a list can remember which words it means without
/// keeping them.
String wordsKey(String text) => fingerprint({'words': _squash(text)});

/// Candidates for [sameWork], indexed once by realm and squashed title, so finding the one that matches is a lookup
/// instead of a scan of every candidate: a thousand works never sent against a server of ten thousand is a thousand
/// lookups, not ten million comparisons. [claim] gives exactly what scanning the candidates in [add]'s order for the
/// first [sameWork] would, and takes it, so each candidate is matched once.
class WorkTwins<T> {
  final _by = <(Realm, String), List<(T, String)>>{};

  /// Adds [item] (in the order a scan would meet it) with its realm, title and creator.
  void add(T item, Realm realm, String title, String creator) {
    final t = squash(title);
    // a title that squashes to nothing matches nothing (see sameWork)
    if (t.isEmpty) return;
    _by.putIfAbsent((realm, t), () => []).add((item, squash(creator)));
  }

  /// The first candidate in [realm] that [sameWork] takes for the work called [title] by [creator], taken out of the
  /// candidates; null when there is none.
  T? claim(Realm realm, String title, String creator) {
    final list = _by[(realm, squash(title))];
    if (list == null) return null;
    final c = squash(creator);
    for (var i = 0; i < list.length; i++) {
      final theirs = list[i].$2;
      if (c.isEmpty || theirs.isEmpty || c == theirs) {
        return list.removeAt(i).$1;
      }
    }
    return null;
  }
}

/// Candidates for [sameWords], indexed once by their work and squashed words (see [WorkTwins]).
class QuoteTwins<T> {
  final _by = <(int?, String), List<T>>{};

  /// Adds [item] (in the order a scan would meet it) with its work and its words.
  void add(T item, int? workId, String text) {
    final s = squash(text);
    if (s.isEmpty) return;
    _by.putIfAbsent((workId, s), () => []).add(item);
  }

  /// The first candidate of [workId] whose words [sameWords] takes for [text], taken out of the candidates; null
  /// when there is none.
  T? claim(int? workId, String text) {
    final list = _by[(workId, squash(text))];
    return list == null || list.isEmpty ? null : list.removeAt(0);
  }
}
