/// THE SERVER'S OWN SENTENCES IN THE READER'S LANGUAGE (ADR-0153). The server writes why something failed, and what a
/// Grimmory run did, as finished English. The app tells the sentences it knows by their words, as the web does
/// (`LOOKUP_SENTENCES` and `inReadersWords` in its `api.js`). Words it does not know come back as they are.
///
/// Each token here is one sentence: its English is the sentence exactly as the server writes it, and a `{name}` in it
/// stands for whatever the server put there. A sentence the server rewords is shown in the server's English until its
/// token's English follows.
library;

import 'english.g.dart';
import 'l10n.dart';

/// The places that hold a count, written as every count is.
const _counts = {
  'n',
  'made',
  'joined',
  'missing',
  'covers',
  'sets',
  'formats',
  'taken',
  'sent',
  'ratings',
  'got',
  'size',
};

/// The places that hold a number that is not a count (an error number, a rating), written as the server wrote it.
const _numbers = {'code', 'rating', 'answer', 'scale'};

/// The places that hold another of the server's sentences, said in the reader's language too.
const _within = {'why', 'what'};

final _place = RegExp(r'\{([a-z]+)\}');

class _Line {
  _Line(this.token, {required String end}) {
    final english = englishTokens[token]!;
    final shape = StringBuffer('^');
    var at = 0;
    for (final m in _place.allMatches(english)) {
      shape.write(RegExp.escape(english.substring(at, m.start)));
      final name = m[1]!;
      places.add(name);
      shape.write(
        _counts.contains(name) || _numbers.contains(name) ? r'(\d+)' : '(.+?)',
      );
      at = m.end;
    }
    final tail = english.substring(at);
    shape
      ..write(RegExp.escape(tail))
      ..write(end);
    this.shape = RegExp(shape.toString(), dotAll: true);
    fixed = english.replaceAll(_place, '').length;
  }

  final String token;
  final places = <String>[];
  late final RegExp shape;

  /// How much of the sentence is the server's own words: the more, the surer a match.
  late final int fixed;

  /// The sentence in the reader's language, with what the server put in its places.
  String say(Match m) => tx(token, {
    for (var i = 0; i < places.length; i++)
      places[i]: _value(places[i], m[i + 1]!),
  });

  static String _value(String place, String words) {
    if (_within.contains(place)) return serverWords(words);
    final count = _counts.contains(place) ? int.tryParse(words) : null;
    return count == null ? words : countText(count);
  }
}

/// Every whole sentence, the ones with nothing to fill first and then the surest.
final List<_Line> _lines =
    [for (final t in serverSentences) _Line(t, end: r'$')]..sort((a, b) {
      final filled = (a.places.isEmpty ? 0 : 1) - (b.places.isEmpty ? 0 : 1);
      return filled != 0 ? filled : b.fixed - a.fixed;
    });

/// The clauses of a run's summary, each with the parts that may follow it after a comma.
final List<(_Line, List<_Line>)> _clauses = [
  for (final c in serverRunClauses)
    (
      _Line(c.first, end: r'(?=$|; |, )'),
      [for (final t in c.skip(1)) _Line(t, end: r'(?=$|; |, )')],
    ),
];

/// The pages the server's sentences send a reader to are the web's. For each, what it may be called there and the
/// app's token for where the same thing is kept here. The web's keys moved from Metadata to Settings (tippani#268), so
/// a server says either.
const _places = {
  'app.server.keys_place': [
    'Metadata › Sources',
    'Settings › Connections',
    'মেটাডেটা › সূত্র',
    'সেটিংস › সংযোগ',
  ],
  'app.server.jobs_place': ['Settings > Jobs', 'সেটিংস > কাজ'],
};

/// [said] with each of the web's pages named as the app's. A name already followed by a step further is the app's own.
String _inApp(String said) {
  for (final MapEntry(key: token, value: theirs) in _places.entries) {
    final names = theirs.map(RegExp.escape).join('|');
    said = said.replaceAll(RegExp('(?:$names)(?! [›>])'), tx(token));
  }
  return said;
}

/// One of the server's sentences in the reader's language, or [words] as they are when the app does not know them,
/// either way naming the app's pages rather than the web's.
String serverWords(String words) =>
    // the tokens carry the keys' older place, which is what a sentence is told by
    _inApp(
      _known(words.replaceAll('Settings › Connections', 'Metadata › Sources')),
    );

String _known(String words) {
  for (final line in _lines) {
    final m = line.shape.firstMatch(words);
    if (m != null) return line.say(m);
  }
  // a new database login that failed is written after the sentence about the one that still works
  final next = words.indexOf(' A new database setup did not work: ');
  if (next < 0) return words;
  return '${serverWords(words.substring(0, next))} '
      '${serverWords(words.substring(next + 1))}';
}

/// A sync run's summary in the reader's language: clauses joined with "; ", each said on its own, so one the app does
/// not know stays in the server's words and the rest do not. A clause that is a whole sentence is followed by a space
/// alone.
String serverRunSummary(String words) {
  var rest = words;
  var lead = '';
  final stopped = '${englishTokens['app.server.run.stopped']!} ';
  if (rest.startsWith(stopped)) {
    lead = '${tx('app.server.run.stopped')} ';
    rest = rest.substring(stopped.length);
  }
  final said = <String>[];
  while (rest.isNotEmpty) {
    final clause = StringBuffer();
    for (final (head, tails) in _clauses) {
      final m = head.shape.firstMatch(rest);
      if (m == null) continue;
      clause.write(head.say(m));
      rest = rest.substring(m.end);
      for (final tail in tails) {
        final t = tail.shape.firstMatch(rest);
        if (t == null) continue;
        clause.write(tail.say(t));
        rest = rest.substring(t.end);
      }
      break;
    }
    // what is left before the next clause is not known: as written
    final end = rest.indexOf('; ');
    clause.write(end < 0 ? rest : rest.substring(0, end));
    said.add(clause.toString());
    rest = end < 0 ? '' : rest.substring(end + 2);
  }
  final joined = StringBuffer(lead);
  String? before;
  for (final clause in said) {
    if (before != null) {
      joined.write(before.endsWith('.') || before.endsWith('।') ? ' ' : '; ');
    }
    joined.write(clause);
    before = clause;
  }
  return joined.toString();
}

/// The words the server's note lists a changed field by, where they are not the field's own name.
const _notedAs = {
  'year': 'published_year',
  'month and day': 'published_md',
  'series number': 'series_index',
  'ISBN': 'isbn',
  'TMDB id': 'tmdb_id',
  'TheTVDB id': 'tvdb_id',
  'igdb id': 'igdb_id',
};

/// What applying a work's changes noted, its parts joined with "; ". [fieldName] says what a field is called.
String serverNote(String note, String Function(String field) fieldName) {
  const changed = 'reverify.note.changed';
  final shape = _Line(changed, end: r'$').shape;
  return note
      .split('; ')
      .map((part) {
        final m = shape.firstMatch(part);
        if (m == null) return serverWords(part);
        final fields = [
          for (final f in m[1]!.split(', ')) fieldName(_notedAs[f] ?? f),
        ];
        return tx(changed, {'fields': fields.join(', ')});
      })
      .join('; ');
}

/// The whole sentences the server writes that the app knows: the web's tokens for lookups and checks, then the app's.
const serverSentences = <String>[
  'reverify.why.choose',
  'reverify.why.none-of-these',
  'people.choice.error.one-answer',
  'people.choice.error.link-kind',
  'people.choice.error.not-a-person',
  'people.choice.error.link-kind-company',
  'people.choice.error.not-a-company',
  'error.busy',
  'error.lookup.retry',
  'error.lookup.book',
  'error.lookup.movie',
  'error.lookup.game',
  'error.lookup.quota',
  'error.lookup.books-quota',
  'error.lookup.books-key',
  'error.lookup.show',
  'error.lookup.tmdb',
  'error.lookup.tvdb',
  'error.lookup.igdb',
  'error.lookup.wikidata-record',
  'error.lookup.igdb-id',
  'error.lookup.tmdb-rejected.token',
  'error.lookup.tmdb-rejected',
  'error.lookup.tmdb-rejected.stop',
  'error.lookup.tvdb-rejected',
  'error.lookup.tvdb-rejected.stop',
  'error.lookup.tvdb-warning',
  'error.lookup.igdb-rejected.twitch',
  'error.lookup.igdb-rejected',
  'error.lookup.no-movie-source',
  'error.lookup.no-tmdb-key',
  'error.lookup.no-tvdb-key',
  'error.lookup.no-tvdb-key.cast',
  'error.lookup.no-tvdb-id',
  'error.lookup.no-igdb-key',
  'error.lookup.company-links',
  'error.lookup.people-links',
  'reverify.why.game-key',
  'reverify.why.game-none',
  'reverify.why.game-several',
  'reverify.why.game-id',
  'reverify.why.game-taken',
  'reverify.why.pinned-key',
  'reverify.why.unpinned',
  'reverify.why.unread.book',
  'reverify.why.unread.title',
  'reverify.why.book-unpinned',
  'reverify.why.asin-cookie',
  'reverify.why.gone',
  'reverify.why.unsaved',
  'reverify.why.no-match',
  'reverify.why.unread.stored',
  'reverify.note.cover',
  'reverify.note.poster',
  'reverify.note.portrait',
  'app.server.note_month_day',
  'app.server.grimmory.network',
  'app.server.grimmory.timeout',
  'app.server.grimmory.unauthorised',
  'app.server.grimmory.forbidden',
  'app.server.grimmory.rate_limited',
  'app.server.grimmory.failed',
  'app.server.grimmory.bad_why',
  'app.server.grimmory.bad',
  'app.server.grimmory.not_found',
  'app.server.grimmory.offline',
  'app.server.grimmory.rejected_why',
  'app.server.grimmory.rejected',
  'app.server.grimmory.unreachable',
  'app.server.grimmory.not_grimmory',
  'app.server.grimmory.health',
  'app.server.redirected',
  'app.server.status',
  // what a server older than tippani#256 says for error.lookup.no-tvdb-key
  'app.server.no_tvdb_key_env',
  'app.server.abs.network',
  'app.server.abs.timeout',
  'app.server.abs.unauthorised',
  'app.server.abs.forbidden',
  'app.server.abs.rate_limited',
  'app.server.abs.failed',
  'app.server.abs.bad',
  'app.server.abs.not_found',
  'app.server.abs.offline',
  'app.server.abs.unreachable',
  'app.server.grimmory.enter_login',
  'app.server.grimmory.bad_address',
  'app.server.cleartext',
  'app.server.grimmory.not_connected',
  'app.server.grimmory.no_such_library',
  'app.server.grimmory.choose_library',
  'app.server.sync_busy',
  'app.server.grimmory.run_not_connected',
  'app.server.grimmory.run_no_library',
  'app.server.sign_in_replaced',
  'app.server.abs.enter_login',
  'app.server.abs.bad_address',
  'app.server.abs.no_password_sign_in',
  'app.server.abs.not_connected',
  'app.server.abs.no_such_library',
  'app.server.abs.choose_library',
  'app.server.abs.run_not_connected',
  'app.server.abs.run_no_library',
  'app.server.connection_unread',
  'app.server.library_unread',
  'app.server.db.connect_first',
  'app.server.db.enter_host',
  'app.server.db.enter_admin',
  'app.server.db.not_a_port',
  'app.server.db.ready',
  'app.server.db.retry_failed',
  'app.server.db.setup_failed',
  'app.server.db.user_left_behind',
  'app.server.db.kept',
  'app.server.db.kept_offline',
  'app.server.db.not_removed',
  'app.server.db.removed',
  'app.server.db.unreachable_why',
  'app.server.db.unreachable',
  'app.server.db.layout_why',
  'app.server.db.layout',
  'app.server.db.no_user_why',
  'app.server.db.no_user',
  'app.server.db.unread_why',
  'app.server.db.unread',
  'app.server.db.login_refused',
  'app.server.db.may_not_make_users',
  'app.server.db.no_such_database',
  'app.server.db.error_number',
  'app.server.db.too_slow',
  'app.server.db.refused',
  'app.server.db.no_host',
  'app.server.db.silent',
  'app.server.db.not_a_name',
  'app.server.db.needs_both',
  'app.server.db.too_much_access',
  'app.server.db.address_unread',
  'app.server.push.refused',
  'app.server.push.reading_state',
  'app.server.push.rating',
  'app.server.push.book_details',
  'app.server.push.status_differs',
  'app.server.push.rating_differs',
  'app.server.speech.offline',
  'app.server.speech.interrupted',
  'app.server.speech.unfinished',
  'app.server.speech.wrong_file',
  'app.server.speech.busy',
  'app.server.speech.downloading',
  'app.server.speech.stalled',
  'app.server.speech.cut_short',
  'app.server.speech.answered',
  'app.server.speech.not_given',
  'app.server.apply.duplicate_isbn',
  'app.server.apply.invalid_isbn',
  'app.server.apply.write_failed',
  'app.server.apply.not_found',
];

/// A run summary's clauses: the clause, then the parts that may follow it.
const serverRunClauses = <List<String>>[
  ['app.server.run.books', 'app.server.run.books_missing'],
  ['app.server.run.database_until'],
  ['app.server.run.database'],
  ['app.server.run.api'],
  ['app.server.run.filled'],
  ['app.server.run.series'],
  ['app.server.run.provider_ratings'],
  ['app.server.run.no_library'],
  ['app.server.run.state'],
  [
    'app.server.run.details',
    'app.server.run.details_nearest',
    'app.server.run.details_taken',
  ],
  ['app.server.run.audiobooks.one'],
  ['app.server.run.audiobooks.other'],
  [
    'app.server.run.annotations.one',
    'app.server.run.annotations_changed',
    'app.server.run.annotations_left_out',
  ],
  [
    'app.server.run.annotations.other',
    'app.server.run.annotations_changed',
    'app.server.run.annotations_left_out',
  ],
  ['app.server.run.annotations_unread'],
  ['app.server.run.not_done'],
  ['app.server.push.refused'],
  ['app.server.push.status_differs'],
  ['app.server.push.rating_differs'],
];
