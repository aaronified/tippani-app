import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tippani/l10n/l10n.dart';
import 'package:tippani/l10n/server_words.dart';

/// The server's sentences in the reader's language (A-257). Every sentence here is copied from the server's source
/// (aaronified/tippani), with its placeholders filled as it fills them.

/// Lookups and checks: the keys of the web's `LOOKUP_SENTENCES`, which its tests hold to the Go.
const lookups = [
  'Tippani is busy saving other changes and could not finish this. Try again in a minute.',
  'lookup failed — try again in a moment',
  'more than one person has this name: choose in Checks',
  'you answered None of these for this name',
  'answer with exactly one of option, none or link',
  'paste a Wikipedia, Wikidata, Open Library or TMDB link',
  'that link does not lead to a person',
  'paste a Wikipedia or Wikidata link',
  'that link does not lead to a company',
  'book lookup failed',
  'movie lookup failed',
  'game lookup failed',
  "Google Books' shared quota is used up — add a free key in Metadata › Sources",
  "Google Books' free shared quota is used up for today, and Open Library had no match. Add your own free Google Books API key in Metadata › Sources — it's instant and gives you a private quota.",
  'Your Google Books API key was rejected or is out of quota, and Open Library had no match. Check the key in Metadata › Sources.',
  'show lookup failed',
  'TMDB lookup failed',
  'TheTVDB lookup failed',
  'IGDB lookup failed',
  'that Wikidata record could not be read',
  'that IGDB id did not resolve to a game',
  "TMDB rejected the key. A v4 token starts with 'ey' — paste the v3 API key (not the account username) in Metadata › Sources, or re-check the token.",
  'TMDB rejected the key — re-check it in Metadata › Sources',
  'TMDB rejected the key — re-check it in Metadata › Sources.',
  'TheTVDB rejected the key — re-check it in Metadata › Sources',
  'TheTVDB rejected the key — re-check it in Metadata › Sources.',
  "TheTVDB rejected the key, so these results are TMDB's. A free (user-supported) TheTVDB key also needs your subscriber PIN — add it in Metadata › Sources.",
  'IGDB rejected the credentials. Twitch answers a wrong client id OR secret the same way, so re-check both in Metadata › Sources.',
  'IGDB rejected the credentials — re-check BOTH the client id and the secret in Metadata › Sources',
  'No film/show source is configured — add a TheTVDB key (the default) or a TMDB key in Metadata › Sources',
  'TMDB API key not configured (add one in Metadata › Sources)',
  'TheTVDB API key not configured (set TIPPANI_TVDB_API_KEY or save a key in Metadata › Sources)',
  'TheTVDB API key not configured (save a key in Metadata › Sources)',
  'no TheTVDB key configured',
  'this title has no TheTVDB id — set one, or use Look up to match it first',
  'IGDB needs a Twitch client id AND secret (add both in Metadata › Sources)',
  'company links come from IGDB — add the IGDB client id and secret in Metadata › Sources first',
  'these links come from TMDB — add a TMDB key in Metadata › Sources first',
  'games are looked up in IGDB, which needs its client id and secret — add them in Metadata › Sources',
  'IGDB has no game called exactly this — use Look up to pin it',
  'IGDB has several games called exactly this — use Look up to choose one',
  'IGDB answered with an id this app cannot read — use Look up to pin it',
  "IGDB's game by this title is already «Half-Life» in your library — use Look up to choose another",
  'the pinned source needs its key — add it in Metadata › Sources',
  'no pinned identity (TMDB/TheTVDB id) — use Look up to pin this title first',
  'could not read this book — try again',
  'could not read this title — try again',
  'no re-checkable identity (isbn, asin or google id) — use Look up to re-pin this book first',
  'this book is pinned by ASIN — Amazon lookups need the cookie in Metadata › Sources',
  'the source no longer returns this identity',
  'nothing saved for this name yet — fetch it from the People console first',
  'no confident match found',
  'could not read what is stored now — try again',
  'cover: fetch failed — other fields applied',
  'poster: fetch failed — other fields applied',
  'portrait: fetch failed — other fields applied',
  'month and day left: the year kept is another, or the date is already there',
  'duplicate — another book already carries that isbn',
  'invalid isbn',
  'write failed',
  'not found',
];

/// Grimmory and Audiobookshelf: connecting, syncing, and why one failed.
const gateways = [
  'Grimmory did not answer. Check the address and that the server is running',
  'Grimmory took too long to answer',
  "Grimmory did not accept the sign-in. Tippani signs in to Grimmory with a Grimmory username and password, so an account that only has single sign-on in Grimmory needs a password set in Grimmory's own user settings first. Signing in to Tippani with Authelia does not change that. Connect again with your Grimmory password",
  'Grimmory says this account may not do that',
  'Grimmory has refused too many attempts. Wait a few minutes and try once more',
  'Grimmory failed on its side',
  'That server did not answer the way Grimmory does',
  'That server did not answer the way Grimmory does: not a Grimmory server',
  'That server did not answer the way Grimmory does: the health check did not say it is running',
  'That server did not answer the way Grimmory does: the server redirected; use the address it redirects to',
  'That server did not answer the way Grimmory does: status 404',
  'Grimmory does not have that',
  'This server is switched to offline mode, so it cannot reach Grimmory',
  'Grimmory did not accept that',
  'Grimmory could not be reached',
  'Audiobookshelf did not answer. Check the address and that the server is running',
  'Audiobookshelf took too long to answer',
  'Audiobookshelf did not accept the sign-in. Tippani signs in to Audiobookshelf with an Audiobookshelf username and password, so an account that only has single sign-on there needs a password set in Audiobookshelf first. Signing in to Tippani with Authelia does not change that. Connect again with your Audiobookshelf password',
  'Audiobookshelf says this account may not do that',
  'Audiobookshelf has refused too many sign-in attempts. Wait a few minutes and try once more',
  'Audiobookshelf failed on its side',
  'That server did not answer the way Audiobookshelf does',
  'Audiobookshelf does not have that',
  'This server is switched to offline mode, so it cannot reach Audiobookshelf',
  'Audiobookshelf could not be reached',
  'Enter the Grimmory username and password.',
  'That is not a server address. Use something like https://grimmory.example.org or http://192.168.1.20:6060.',
  'that address is plain http and not on a private network, so a password would cross the internet unprotected; use https',
  'Grimmory is not connected.',
  'Grimmory has no library with that id.',
  'Choose at least one Grimmory library first.',
  'The server is busy and could not start the sync. Try again in a minute.',
  'Grimmory is not connected',
  'no Grimmory library is chosen yet',
  'the sign-in was replaced while this ran',
  'Enter the Audiobookshelf username and password.',
  'That is not a server address. Use something like https://abs.example.org or http://192.168.1.20:13378.',
  'That Audiobookshelf does not take a username and password sign-in.',
  'Audiobookshelf is not connected.',
  'Audiobookshelf has no library of books with that id.',
  'Choose at least one Audiobookshelf library first.',
  'Audiobookshelf is not connected',
  'no Audiobookshelf library is chosen yet',
  'the connection could not be read: database is locked',
  'the library could not be read: database is locked',
];

/// Grimmory's database: setting it up, reading it, turning it off.
const database = [
  'Connect Grimmory first, then set up its database.',
  'Enter the database host, for example mariadb or 192.168.1.20.',
  'Enter a database administrator login: it is used once to make a read-only user and is not kept.',
  'That is not a port number.',
  "Grimmory's database at mariadb:3306 is read as the read-only user tippani_ro. Anything sent back to Grimmory still goes through its API.",
  "Grimmory's database at mariadb:3306 is read as the read-only user tippani_ro. Anything sent back to Grimmory still goes through its API. A new database setup did not work: Grimmory's database could not be reached (mariadb:3306: it did not answer). The earlier one still works; you can try again whenever you want.",
  "A new database setup did not work: Grimmory's database could not be read. The earlier one still works; you can try again whenever you want.",
  "The database setup did not work: Grimmory's database could not be reached (mariadb:3306: it refused that login (check the name and the password)). Grimmory's API is being used instead. You can try the database setup again whenever you want; it needs the administrator login again.",
  "The database setup did not work: Grimmory's database could not be read; the user Tippani made could not be removed again, so remove tippani_ro@% yourself. Grimmory's API is being used instead. You can try the database setup again whenever you want; it needs the administrator login again.",
  "Tippani no longer uses a database login. The read-only user tippani_ro@% is still in your database; remove it with DROP USER 'tippani_ro'@'%';",
  "Offline mode is on, so the database was not reached. The read-only user tippani_ro@% is still in your database; remove it with DROP USER 'tippani_ro'@'%';",
  "The read-only user tippani_ro@% could not be removed: Grimmory's database could not be reached. It is still in your database; remove it with DROP USER 'tippani_ro'@'%';",
  'The read-only user tippani_ro@% was removed from your database.',
  "Grimmory's database could not be reached",
  "Grimmory's database could not be reached (mariadb:3306: that login is not allowed to make users, so a login with that right is needed (the database's root user, for example))",
  "Grimmory's database could not be reached (mariadb:3306: there is no database of that name)",
  "Grimmory's database could not be reached (mariadb:3306: it answered with error 1045)",
  "Grimmory's database could not be reached (mariadb:3306: it took too long to answer)",
  "Grimmory's database could not be reached (mariadb:3306: the connection was refused)",
  "Grimmory's database could not be reached (mariadb:3306: that host name was not found)",
  "Grimmory's database could not be reached (a database host and an administrative login are needed)",
  "Grimmory's database could not be reached (the database address could not be read)",
  "Grimmory's database is not laid out the way this version of Tippani knows",
  "Grimmory's database is not laid out the way this version of Tippani knows (that is not a database name)",
  "Grimmory's database has no user by the name you connected with",
  "Grimmory's database has no user by the name you connected with (reader)",
  "Grimmory's database could not be read",
  "Grimmory's database could not be read (the new user would have had more than read access, so it was removed again)",
];

/// A speech model's download.
const speech = [
  'This server is switched to offline mode, so it cannot download the speech model.',
  'The download was interrupted. Fetch it again to carry on from where it stopped.',
  'The download did not finish: the download stalled. What arrived is kept; fetch again to carry on.',
  'The download did not finish: the connection ended early at 1200000 of 41000000 bytes. What arrived is kept; fetch again to carry on.',
  'The download did not finish: Hugging Face answered 503 for encoder.int8.onnx. What arrived is kept; fetch again to carry on.',
  'The download did not finish: Hugging Face does not give out encoder.int8.onnx (it answered 404). What arrived is kept; fetch again to carry on.',
  'The file encoder.int8.onnx from Hugging Face is not the file this version of Tippani expects, so nothing was kept. Hugging Face may have changed it. Update Tippani and try again.',
  'The server is busy and could not start the download. Try again in a minute.',
  'That model is being downloaded. Stop the download in Settings > Jobs first.',
];

/// A run's summary, clause by clause as `grimResult.summary` writes each.
const clauses = [
  '3 books made, 2 joined to books you had, 37 missing from Grimmory',
  '3 books made, 2 joined to books you had',
  "read from Grimmory's database until it stopped answering (Grimmory's database could not be read), then through its API",
  "read from Grimmory's database",
  "read through Grimmory's API (Grimmory's database could not be reached (mariadb:3306: it did not answer))",
  '5 covers and 4 sets of details filled in, file types set on 12',
  'series set on 3',
  'provider ratings set on 7',
  '2 skipped because they carry no library',
  'reading state: 2 taken from Grimmory, 1 sent to it; 4 ratings sent',
  'details: 9 fields sent to Grimmory',
  'details: 9 fields sent to Grimmory, 2 of them held there in a nearest form, 1 taken from Grimmory after an edit there',
  '1 audiobook left to Audiobookshelf, which holds them too',
  '2 audiobooks left to Audiobookshelf, which holds them too',
  '1 annotation waiting in the import queue',
  '3 annotations waiting in the import queue, 2 changed there after an edit in Grimmory, 1 left out',
  'annotations of 2 books could not be read',
  'Grimmory did not take a reading state (Grimmory failed on its side), so nothing more is sent. Sending is switched off; turn it on again once that is sorted out.',
  'Grimmory did not take a rating (Grimmory did not accept that: rating must be between 1 and 10), so nothing more is sent. Sending is switched off; turn it on again once that is sorted out.',
  "Grimmory did not take a book's details (Grimmory could not be reached), so nothing more is sent. Sending is switched off; turn it on again once that is sorted out.",
  'Tippani sent the read status READ and Grimmory answered that the book is UNREAD, so the words are not being understood the same way. Nothing more is sent. Sending is switched off; turn it on again once that is sorted out.',
  'Tippani sent the rating 8 and Grimmory answered that the book is rated 4, so its stars may count to a different number than 10. Nothing more is sent. Sending is switched off; check the stars setting and turn it on again.',
  '2 could not be done',
];

final _bengali = RegExp('[\u0980-\u09FF]');

/// The words of the server's own that a Bengali line still holds: any run of three English words.
final _english = RegExp('[a-z]{2,} [a-z]{2,} [a-z]{2,}');

void main() {
  Future<L10n> bengali() async {
    final l = L10n(deviceLanguage: 'bn')..use('bn');
    await l.loaded;
    Tr.current = l;
    addTearDown(() => Tr.current = null);
    return l;
  }

  setUpAll(TestWidgetsFlutterBinding.ensureInitialized);

  final whole = [...lookups, ...gateways, ...database, ...speech];

  test('every sentence a reader meets is said in Bengali', () async {
    await bengali();
    // what stays English inside: the database's own error, and the reader's words and Grimmory's
    const carried = ['database is locked', 'rating must be between'];
    final left = [
      for (final s in [...whole, ...clauses])
        if (!carried.any(s.contains))
          if (!_bengali.hasMatch(
                clauses.contains(s) ? serverRunSummary(s) : serverWords(s),
              ) ||
              _english.hasMatch(
                clauses.contains(s) ? serverRunSummary(s) : serverWords(s),
              ))
            '$s -> ${clauses.contains(s) ? serverRunSummary(s) : serverWords(s)}',
    ];
    expect(left, isEmpty);
    expect(
      serverWords('the library could not be read: database is locked'),
      'লাইব্রেরি পড়া যায়নি: database is locked',
    );
    expect(
      serverRunSummary(
        clauses.firstWhere((c) => c.contains('rating must be between')),
      ),
      startsWith(
        'Grimmory রেটিং নেয়নি (Grimmory এটা নেয়নি: rating must be between 1 and 10), ',
      ),
    );
  });

  test('in English every sentence reads as the server wrote it, its counts '
      'grouped', () {
    final comma = RegExp(r'(?<=\d),(?=\d{3})');
    for (final s in whole) {
      // the web's pages are said as the app's
      expect(
        serverWords(s).replaceAll(comma, ''),
        s
            .replaceAll(
              'Metadata › Sources',
              'Settings › Connections › Book and film lookups',
            )
            .replaceAll('Settings > Jobs', 'Settings › Library tools › Jobs'),
      );
    }
    for (final s in clauses) {
      expect(serverRunSummary(s).replaceAll(comma, ''), s);
    }
    expect(
      serverWords(
        'The download did not finish: the connection ended early at 1200000 of 41000000 bytes. What arrived is kept; fetch again to carry on.',
      ),
      contains('at 1,200,000 of 41,000,000 bytes'),
    );
  });

  test('each sentence the app knows has one of these from the server', () {
    Map<String, String> read(String p) =>
        parseLocale(File(p).readAsStringSync().replaceAll('\r\n', '\n')).keys;
    final english = {
      ...read('assets/l10n/en.txt'),
      ...read('assets/l10n/app.en.txt'),
    };
    final bn = {
      ...read('assets/l10n/bn.txt'),
      ...read('assets/l10n/app.bn.txt'),
    };
    final samples = [...whole, ...clauses];
    for (final token in [
      ...serverSentences,
      for (final c in serverRunClauses) ...c,
    ]) {
      expect(bn[token], isNotNull, reason: 'no Bengali for $token');
      final shape = english[token]!
          .split(RegExp(r'\{[a-z]+\}'))
          .map(RegExp.escape)
          .join('.+?');
      expect(
        samples.any(RegExp(shape).hasMatch),
        isTrue,
        reason: 'no sentence copied from the server is $token',
      );
    }
  });

  test(
    'a server that says the keys are under Settings is told apart too',
    () async {
      const said =
          'TMDB rejected the key — re-check it in Settings › Connections.';
      expect(
        serverWords(said),
        'TMDB rejected the key — re-check it in Settings › Connections › Book and film lookups.',
      );
      expect(
        serverWords('no key is saved in Settings › Connections'),
        'no key is saved in Settings › Connections › Book and film lookups',
      );
      await bengali();
      expect(
        serverWords(said),
        'TMDB চাবিটা নেয়নি — সেটিংস › সংযোগ › “বই ও সিনেমার তথ্য খোঁজা”-এ আবার দেখে নিন।',
      );
    },
  );

  test('a sentence the app does not know stays as it is', () async {
    await bengali();
    for (final s in [
      'the source answered 503',
      'Grimmory did something new',
      '',
    ]) {
      expect(serverWords(s), s);
      expect(serverRunSummary(s), s);
    }
    // one clause the app does not know keeps its words, and the ones around it are still said
    expect(
      serverRunSummary(
        '1204 books made, 2 joined to books you had; 5 shelves renamed; 2 could not be done',
      ),
      '1,204টা বই বানানো হয়েছে, 2টা আগের বইয়ের সঙ্গে জোড়া হয়েছে; 5 shelves renamed; 2টা করা গেল না',
    );
    // and so does a part after a comma it does not know
    expect(
      serverRunSummary('details: 9 fields sent to Grimmory, 3 held back'),
      'বিবরণ: Grimmory-তে 9টা ফিল্ড পাঠানো হয়েছে, 3 held back',
    );
  });

  test('a stopped run says so, and its counts are grouped', () async {
    await bengali();
    expect(
      serverRunSummary(
        'Stopped. 1500 covers and 4000 sets of details filled in, file types set on 1200',
      ),
      'থামানো হয়েছে। 1,500টা কভার আর 4,000টার বিবরণ ভরা হয়েছে, ফাইলের ধরন বসেছে 1,200টায়',
    );
    // an error number is not a count
    expect(
      serverWords(
        "Grimmory's database could not be reached (mariadb:3306: it answered with error 1045)",
      ),
      contains('সে 1045 নম্বর ত্রুটি'),
    );
  });

  test(
    'a changed field and a picture that did not come are noted in Bengali',
    () async {
      await bengali();
      expect(
        serverNote(
          'changed since the check, so left as it is: year, author; cover: fetch failed — other fields applied',
          (f) => '<$f>',
        ),
        'মিলিয়ে দেখার পরে বদলে গেছে, তাই যেমন ছিল রাখা হল: <published_year>, <author>; কভার আনা গেল না — বাকি ফিল্ডগুলো বসেছে',
      );
    },
  );

  test('a clause that ends its sentence takes a space before the next, not a '
      'semicolon', () async {
    const run =
        'Grimmory did not take a rating (rating must be between 1 and 10), so nothing more is sent. '
        'Sending is switched off; turn it on again once that is sorted out.; 2 could not be done';
    expect(serverRunSummary(run), contains('sorted out. 2 could not be done'));
    await bengali();
    expect(serverRunSummary(run), endsWith('আবার চালু করুন। 2টা করা গেল না'));
    // one that does not end its sentence still takes the semicolon
    expect(
      serverRunSummary('series set on 3; 2 could not be done'),
      'সিরিজ বসেছে 3টায়; 2টা করা গেল না',
    );
  });
}
