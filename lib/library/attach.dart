/// Attaching a standalone quote to a work (ADR-0165): what becomes of each thing the quote holds.
///
/// THE SAME MAPPING AS THE SERVER'S (`planAttach`, Tippani ADR-0996), for what the phone holds, so a quote reads the
/// same whether the server moved it or the phone did. A change to one is a change to the other. The phone holds no
/// medium, category or person link for a standalone quote and no actor for a line, so those are the server's alone.
library;

import '../share/share_people.dart' show splitCredits;
import 'kind_fields.dart';
import 'models.dart';

/// Typographic punctuation written the plain way, as the server's dedupe hash reads it.
const _plain = {
  '‘': "'", '’': "'", '‚': "'", '‛': "'", //
  '“': '"', '”': '"', '„': '"', '‟': '"', '«': '"', '»': '"',
  '‐': '-', '‑': '-', '‒': '-', '–': '-', '—': '-', '−': '-',
  '…': '...',
};
final _typographic = RegExp('[${_plain.keys.join()}]');
final _spaces = RegExp(r'\s+');

/// What "the same words" means to the server (`normalizeQuoteText`): punctuation folded, case dropped, spacing
/// collapsed. Two quotes of one work whose folds are equal are one quote; names are compared the same way.
String foldWords(String s) => s
    .replaceAllMapped(_typographic, (m) => _plain[m[0]]!)
    .split(_spaces)
    .where((w) => w.isNotEmpty)
    .join(' ')
    .toLowerCase();

/// What reads as a time in a locator put on a film or a show: 12:04, 1:02:33, with or without a fraction.
final _clock = RegExp(r'^(?:\d+:)?\d{1,2}:\d{2}(?:[.,]\d+)?$');

/// The longest a character field takes.
const _nameMost = 128;

bool _onScreen(WorkKind k) =>
    k == WorkKind.film || k == WorkKind.show || k == WorkKind.game;

/// A stored partial date (YYYY[-MM[-DD]], "-" for before the common era) as it is written into a note.
String attachDate(String date, bool circa) {
  if (date.isEmpty) return '';
  final bce = date.startsWith('-');
  var d = (bce ? date.substring(1) : date).replaceFirst(RegExp('^0+'), '');
  if (bce) d = '$d BCE';
  if (circa) d = 'c. $d';
  return d;
}

/// The cast's own spelling of [names] when EVERY one is a character of the work and they fit the field; else null.
String? _characters(List<CastMember> cast, List<String> names) {
  final out = <String>[];
  for (final n in names) {
    final key = foldWords(n);
    final hit = cast
        .where((c) => key.isNotEmpty && foldWords(c.character) == key)
        .firstOrNull;
    if (hit == null) return null;
    out.add(hit.character);
  }
  final joined = out.join(', ');
  return out.isEmpty || joined.runes.length > _nameMost ? null : joined;
}

/// The characters of the performers in [names], when every name is a performer in the cast and each plays exactly
/// one part; else null. The phone has no field for an actor, so a performer it cannot turn into a part stays in the
/// note, where nothing is lost.
String? _partsOf(List<CastMember> cast, List<String> names) {
  final parts = <String>[];
  for (final n in names) {
    final key = foldWords(n);
    final played = <String, String>{
      for (final c in cast)
        if (key.isNotEmpty &&
            foldWords(c.actor) == key &&
            c.character.isNotEmpty)
          foldWords(c.character): c.character,
    };
    if (played.length != 1) return null;
    parts.add(played.values.single);
  }
  final joined = parts.join(', ');
  return parts.isEmpty || joined.runes.length > _nameMost ? null : joined;
}

/// The standalone quote [q] as it is once it is on [work]. [board] is the name of the board it was filed on, ''
/// for none or for the usual one.
QuoteDraft attachedDraft(Quote q, Work work, {String board = ''}) {
  final k = q.kindFields;
  final screen = _onScreen(work.kind);
  final by = {for (final n in splitCredits(work.creator)) foldWords(n)};
  // every name in [s] is one the work is by
  bool madeBy(String s) {
    final names = splitCredits(s);
    return names.isNotEmpty && names.every((n) => by.contains(foldWords(n)));
  }

  var location = '', speaker = '';
  final extra = <String>[];
  void add(String v) {
    if (v.trim().isNotEmpty) extra.add(v.trim());
  }

  final locator = k.locator.trim();
  if (locator.isNotEmpty) {
    if (!screen || (work.kind != WorkKind.game && _clock.hasMatch(locator))) {
      location = locator;
    } else {
      add(locator);
    }
  }

  final said = q.speaker.trim();
  if (said.isNotEmpty && !(!screen && madeBy(said))) {
    final names = splitCredits(said);
    final cast = work.details.cast;
    final part =
        _characters(cast, names) ?? (screen ? _partsOf(cast, names) : null);
    if (part == null) {
      add(said);
    } else {
      speaker = part;
    }
  }

  // a standalone quote's occasion is its chapter here, and its place the location
  add(q.chapter);
  add(attachDate(k.occasionDate, k.occasionCirca));
  add(q.location);
  add(k.recipient);
  add(k.region);
  if (foldWords(k.workTitle) != foldWords(work.title)) add(k.workTitle);
  if (!madeBy(k.sourceAuthor)) add(k.sourceAuthor);
  if (k.kind != 'other') add(k.kind);
  add(board);

  return QuoteDraft(
    text: q.text,
    workId: work.id,
    translation: q.translation,
    language: q.language,
    speaker: speaker,
    location: location,
    // with nothing to add, the note is left exactly as it was
    note: extra.isEmpty ? q.note : '${q.note} ${extra.join(' ')}'.trim(),
    color: q.color,
    favorite: q.favorite,
    notedAt: q.notedAt,
    source: q.source,
    tags: q.tags,
    kindFields: KindFields.none,
  );
}

/// The board the server files a quote on when none is named, among [boards]: the one the account's preference
/// [wanted] names, else the first by its place in the reader's order. Only a board the server holds can be it: with
/// no server there is no usual board, and any board a quote is on was the reader's own choice.
Board? usualBoard(List<Board> boards, int? wanted) {
  final theirs = [
    for (final b in boards)
      if (b.serverId != null) b,
  ];
  if (theirs.isEmpty) return null;
  for (final b in theirs) {
    if (b.serverId == wanted) return b;
  }
  theirs.sort((a, b) {
    final p = (a.pos ?? 1 << 30).compareTo(b.pos ?? 1 << 30);
    return p != 0 ? p : a.serverId!.compareTo(b.serverId!);
  });
  return theirs.first;
}

/// A quote as [Quote.toJson] wrote it, for a change that waits to be sent. It holds no audio.
Quote quoteFromJson(Map<String, Object?> j) {
  String s(String key) => j[key] is String ? j[key] as String : '';
  DateTime at(String key) => DateTime.tryParse(s(key)) ?? DateTime.utc(1970);
  final kind = j['kind_fields'];
  return Quote(
    id: (j['id'] as num?)?.toInt() ?? 0,
    workId: (j['work_id'] as num?)?.toInt(),
    text: s('text'),
    translation: s('translation'),
    language: s('language'),
    speaker: s('speaker'),
    chapter: s('chapter'),
    location: s('location'),
    note: s('note'),
    color: s('color'),
    favorite: j['favorite'] == true,
    notedAt: at('noted_at'),
    source: s('source'),
    createdAt: at('created_at'),
    updatedAt: at('updated_at'),
    tags: [
      if (j['tags'] is List)
        for (final t in j['tags'] as List)
          if (t is String) t,
    ],
    serverId: (j['server_id'] as num?)?.toInt(),
    syncedHash: j['synced_hash'] as String?,
    boardId: (j['board_id'] as num?)?.toInt(),
    kindFields: kind is Map ? KindFields.fromServer(kind) : KindFields.none,
  );
}
