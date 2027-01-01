# Developing

## Build and test

You need Flutter (the version in [`.github/workflows/ci.yml`](https://github.com/aaronified/tippani-app/blob/main/.github/workflows/ci.yml); CI pins it) and the Android SDK.

```sh
flutter pub get
dart format lib test        # CI fails on unformatted code
flutter analyze
flutter test
flutter build apk --debug
```

`flutter test` needs no device and no network: the HTTP client is injected, and the tests give it a fake.

The README's pictures are made again in two steps. `TIPPANI_SCREENSHOTS=1 flutter test test/screenshots_test.dart` draws the real screens
at phone size, in the app's own fonts, from a demo library into `build/frames/` (it is skipped in a normal run). The demo library is public-domain books
and silent films with their covers and posters in `test/fixtures/covers/` (credited in `docs/screenshots/CREDITS.md`), and each frame carries Android's
status bar and gesture handle, drawn by `test/support/system_bars.dart`. Then `node tools/readme_media/make.mjs <appscreen checkout>` dresses each frame
in a Samsung phone with [appscreen](https://github.com/yuzu-hub/appscreen) in a headless browser and joins the frames with ffmpeg into
`docs/screenshots/*.gif`, and makes `docs/screenshots/hero.jpg` the same way, the phone tilted on a drawn desk (`tools/readme_media/desk.py`).
It needs Node with Playwright and ffmpeg.

The first Android build downloads the sherpa-onnx library (52 MB, pinned, SHA-256 checked) into `android/app/libs/`, which is git-ignored: the Gradle task
`fetchSherpaOnnx` does it before anything that uses the library is built, and a cached copy is reused ([ADR-0052](ADR-0052-Tippanis-Own-Model-Is-Downloaded-From-The-Server-And-Run-By-sherpa-onnx.md)).
`flutter build apk --debug --target-platform android-x64` builds for the emulator only, in a few minutes. The Kotlin unit tests run with a JDK 17 or newer
(`JAVA_HOME`) and `ANDROID_HOME` set: `cd android && ./gradlew :app:testDebugUnitTest` (`flutter build` makes `gradlew` first).

## Layout

| Path | What it is |
| --- | --- |
| `lib/main.dart`, `lib/app.dart` | Opens the stored settings and starts the app; the theme and the four-tab shell (Home, Boards, Listen, Settings). |
| `lib/app_controller.dart` | The state more than one screen needs: which server, whether it answered and is compatible, who the phone is paired as. |
| `lib/api/` | The one way the app speaks to a server (`api_client.dart`), the version handshake (`capabilities.dart`), and what the server last said for the screens that only read (`offline_cache.dart`, [ADR-0022](ADR-0022-Everything-Reads-Offline-And-Changes-Wait-For-The-Server.md)), and the helper every server-backed screen loads through (`cached_read.dart`: the phone's copy first, the server behind it, [ADR-0032](ADR-0032-Every-Server-Screen-Draws-The-Phones-Copy-First.md)). |
| `lib/settings/` | The server address and the device token (`settings_store.dart`), the address a reader types (`server_url.dart`), the settings' backup, and the search of Settings (`settings_search.dart`: FTS5 over the names and `assets/search/settings_synonyms.json`, [ADR-0162](ADR-0162-Settings-Is-Grouped-By-What-A-Reader-Comes-About-And-Searched-In-Both-Languages.md)). |
| `lib/library/` | The phone's own library: models, the SQLite store, the cover cache, bulk operations, Markdown export, the backup contributor. See [The local library](#the-local-library). |
| `lib/sync/` | Push, pull, boards, the fingerprint of what both sides agreed, and the automatic runs. See [Sending the library to the server](#sending-the-library-to-the-server). |
| `lib/anthologies/` | Anthologies on the server (`anthologies.dart`) and with no server (`offline_anthologies.dart`: a kept copy and an ordered queue). |
| `lib/capture/` | Scanning a page (Tesseract), the page adjuster, word selection, and voice. |
| `lib/quiz/`, `lib/search/`, `lib/tags/`, `lib/people/`, `lib/boards/`, `lib/share/`, `lib/speech/` | The daily quiz, search, the tag manager, people and characters, boards, share pictures, reading aloud. |
| `lib/checks/`, `lib/imports/`, `lib/metadata/`, `lib/sources/`, `lib/admin/`, `lib/account/` | What needs a server to change anything: Checks, imports, metadata, source files, administration, the account and its preferences. The exception is `lib/metadata/supplier_keys.dart`: the suppliers' keys, kept on the phone with or without one ([ADR-0155](ADR-0155-The-Suppliers-Keys-Are-Kept-On-The-Phone-And-An-Admins-Are-Kept-In-Step-With-The-Servers.md)). `lib/metadata/date_sweep.dart` starts and reads the server's date sweep ([ADR-0160](ADR-0160-Find-Dates-Is-Started-From-The-Phone-And-Its-Days-Are-Pulled-When-It-Ends.md)). |
| `lib/koreader/` | Opening a book in KOReader and reading the folder its plugin writes ([ADR-0099](ADR-0099-A-Book-Opens-In-KOReader-And-A-KOReader-Folder-Is-Read-On-A-Press.md)); the native half is `KoreaderChannel.kt`. |
| `lib/pairing/` | The pairing code, the claim, and the device list. |
| `lib/screens/` | Every screen. What the Audiobookshelf page and the Grimmory page both do with a connection is `gateway_page.dart` (ADR-0169). |
| `lib/tour/` | The first-run tour: a hand-built overlay, its stops, and the phone's note of whether it was seen. See [ADR-0027](ADR-0027-The-App-Offers-Its-Own-Tour-And-Keeps-Whether-It-Was-Seen-On-The-Phone.md). |
| `lib/harness/` | The base every feature stands on: version, update check and installer, the log, backup and restore, the changelog. See [The harness](#the-harness). |
| `lib/lookup/` | The lookups the phone makes itself when no server can, for works, covers, casts and people: one HTTP door, a file for each group of suppliers, the field-by-field check, what was found about people until the server has it, which person a shared name means where the phone has to ask, and the doors that ask the server first ([ADR-0156](ADR-0156-The-Phone-Looks-Up-Works-And-Covers-Itself-When-No-Server-Can.md), [ADR-0157](ADR-0157-The-Phone-Looks-Up-People-And-Casts-Itself-When-No-Server-Can.md), [ADR-0164](ADR-0164-The-Reader-Says-Which-Person-A-Shared-Name-Means.md)). |
| `lib/l10n/`, `lib/theme/`, `lib/widgets/`, `lib/tools/` | The words (generated from `assets/l10n`), the theme, shared widgets, and the server tools (contexts, details, lookups). |
| `test/` | Tests by area, `test/support/` for the fakes (a server, a library, files), and `test/live/` against a real server. |

## What CI runs

`.github/workflows/ci.yml`, on every pull request and push to `main`: the release tools' tests and the wiki check (Python), `flutter pub get`,
`dart format --set-exit-if-changed lib test`, `flutter analyze`, `flutter test`, a debug build and the Kotlin unit tests (`:app:testDebugUnitTest`). `release.yml` runs the same checks before it builds and
signs the APK ([Releasing](Releasing.md)); `wiki.yml` mirrors this folder to the GitHub wiki.

## The harness

`lib/harness/` is what every screen of the app can rely on, built once in `main` and handed down as a `Harness`. A new feature screen
gets a log line, a backup section and an update toast without writing any of them.

| Part | What it does |
| --- | --- |
| `version.dart`, `update_check.dart` | `appVersion` (a test fails if it differs from `pubspec.yaml`). On open the app asks GitHub for the latest release of this repository; only a tag `app-vX.Y.Z` counts, so the server's tags are never mistaken for an app release. A release whose APK is not uploaded yet reads as up to date. |
| `update_controller.dart`, `update_ui.dart` | A newer version shows a toast with **Download**; one press downloads, with progress and Cancel, then opens Android's installer. A check that cannot reach GitHub on open is silent; one the reader asks for in Settings says what happened. Nothing downloads until Download is pressed. |
| `apk_install.dart` | The download and the installer, through `ota_update`, into the app's own storage (no storage permission). A download whose SHA-256 differs from the release's is refused; one already on the phone with the right checksum is installed without downloading again. |
| `changelog.dart`, `changelog_screen.dart` | `CHANGELOG.md` is bundled as an asset. After an update the entry for the new version appears once; **What's new** in Settings lists every version, each on a card, the dates in words; a "not released yet" heading with nothing under it is left out. A first install shows nothing: there is nothing to be new since. |
| `app_log.dart`, `log_screen.dart` | A log of what the app did, written to its own storage, readable, copyable, shareable and clearable (at the foot) in Settings. Credentials are redacted before a line is kept, and callers pass what happened, never what was said. |
| `backup.dart`, `backup_screen.dart` | A backup is a JSON file of sections, one per `BackupContributor`. It is written to the app's storage and to Downloads, restored from either or from a file, and refused with a sentence if it is not ours, too big or from a newer app. **The device token is never in it.** |
| `files.dart`, `MainActivity.kt` | One narrow interface over one native channel: backups, the log, the Downloads copy (MediaStore, no permission) and the installer. Tests use `MemoryAppFiles`. |
| `KeyboardInsets.kt`, `MainActivity.kt` | On Android 11 and newer, asks for the window insets again after the keyboard moves and when the app comes back, because Flutter can send its view old ones and leave pages cut off where the keyboard was (#433). |

**Adding a feature to the harness.** A feature with data worth keeping (the offline capture queue) implements `BackupContributor` and
adds itself to the list in `Harness.open`; it is then backed up and restored with no change to the backup code. A feature that wants
a changelog line adds one to `CHANGELOG.md` under Unreleased.

**Releasing.** You do not edit the version by hand: run the Release workflow with the version, and it bumps `pubspec.yaml` and
`appVersion`, dates the Unreleased entries, tags `app-vX.Y.Z` and attaches `tippani-app-vX.Y.Z.apk`. The update check reads exactly
those names. [Releasing](Releasing.md) has the secrets it needs and the steps; it has cut every release since `app-v0.2.0`.

## Decisions and the wiki

Every decision that a later change could undo is a page, `ADR-NNNN-Title.md`, in `docs/wiki/`, listed in
[ADR-Index](ADR-Index.md) with the template to copy. `.github/workflows/wiki.yml` mirrors the folder to the GitHub wiki when it changes
on `main`. `tools/check_wiki.py` runs in CI and fails on a dead link, a page nothing links to, an ADR missing from the index, a gap
or repeat in the numbers, or an ADR with no `Status`. The wiki is published flat, so link to another page by its file name, never to a
repository path.

## The release tools

`tools/` is Python with only the standard library (apart from `tools/readme_media`, a Node script for the README GIFs), tested by `python3 -m unittest discover -s tools -p 'test_*.py'` (also in CI):
`check_release_version.py` (tag against `pubspec.yaml` and `appVersion`), `prepare_release.py` (the version bump and the dated
changelog), `check_wiki.py`, and `sync_server_words.py` (the server's changed wording, below).

## The local library

The app works with no server, so the quotes live on the phone (`lib/library/`). `LibraryStore` is the one interface every screen
reads and writes; `SqliteLibraryStore` is SQLite through `sqflite`, with the database in the app's own storage.

- **Works and quotes.** A work is a book, film, show, game or other, with a title, a creator and a year. A quote has its words, a
  translation, language, who said it, chapter, location, a note, a colour, a favourite flag, when it was met, and where it came from
  (`manual`, `capture`, `import`). A quote with no work is a standalone one. Deleting a work deletes its quotes (foreign keys are on).
- **Tags** are case-insensitive and shared; a tag nothing uses is dropped.
- **Search** reads FTS5 trigram indexes in the SQLite bundled with the app ([ADR-0061](ADR-0061-The-Phones-Search-Reads-An-FTS5-Index-In-A-SQLite-Bundled-With-The-App.md)), with `LIKE` for a term too short for a trigram. "Did you mean" reads the library's own words from two word indexes (`quote_words`, `work_words`) through `fts5vocab` tables, and checks only the words that share a piece with the typed one, so it reads a few hundred words, not every quote. The box is read word by word (every word must match, a quoted run is a phrase, [ADR-0043](ADR-0043-The-Phone-Search-Does-What-The-Servers-Does.md)). A `%` or `_` typed in
  a search is the character, not a wildcard. It matches the words, translation, note, speaker, the work's title and creator, and tags.
- **No list is cut short.** `quotes()` and `works()` return everything unless a page is asked for (`limit`, `offset`); a screen that pages asks `countQuotes()` with the same filters for the whole count. A quote is found by its server id with `quotesByServerId`, never by searching the newest few. Home's figures are queries of their own (`kindCounts`, `countQuotes(onThisDay:)`, `countQuotes(favouritesOnly:)`), and the works are read once into a `WorksIndex` (`worksIndex()`) that every screen and the search share until a work is written.
- **Two streams, and `bulk`.** `changes` fires for the reader's own edits and is what the automatic sync counts; `updates` fires for any write at all, and is what the screens follow. A sync, a mirror or a fill that writes many rows wraps them in `bulk(() async { ... })`: one transaction, no `changes`, and one `updates` at the end. `bulk(..., edit: true)` is for the reader's own changes made at once (the selection bar, a retag): one `changes` and one `updates`. Fetch from the network before a bulk, not inside it: the database waits for the transaction.
- **The log mode.** The database runs in WAL with `synchronous = NORMAL`, and the log is folded into the file (`checkpoint()`) after every bulk that wrote, after a restore and on close, so a copy of the file alone (Android's own backup) is the whole library.
- **Every id also has a `server_id`**, empty until a paired server has the row. That is where sync will hang.
- **Backup.** `LibraryBackup` is a `BackupContributor`. Restoring REPLACES the library. Every section of a backup is checked before
  any is written (`BackupContributor.check`), so a backup with a damaged library changes nothing, settings included.
- **Testing.** The store is tested against real SQLite (`sqflite_common_ffi`, in memory, `singleInstance: false` so two stores in a
  test are two databases). Widget tests cannot drive real SQLite I/O (their fake clock never completes it), so screen tests use an
  in-memory `LibraryStore` and the store has its own file.

### The library screens

`lib/screens/library_screen.dart` is the first tab (the app opens on it; the server screens are the second tab, called Server). It
reads only a `LibraryStore`, so it works with no server. `quote_form_screen.dart` and `work_form_screen.dart` add and change a quote
or a work; `work_screen.dart` is one work with its quotes; `library_widgets.dart` holds the quote tile; `quote_menu.dart` holds the one menu every quote card has ([ADR-0029](ADR-0029-A-Quotes-Menu-Holds-Every-Action-Its-Card-Does-Not-Show.md)), and `shareLibrary` opens the share screen for the library or a work.

- **One load at a time, and a late one never wins.** A screen that shows the library mixes in `FollowsLibrary`
  (`lib/library/follow_library.dart`): it reloads on `updates`, runs at most one load with one more queued however many notices arrive,
  and waits while it is out of sight. The search box searches 250 ms after the last key. A long list is read a page of 60 at a time as
  it scrolls, and Select all reads the rest first.
- **Errors sit at the top of a form**, not under the last field, where a phone's keyboard would hide them.
- **Export is Tippani's own Markdown** (`markdown_export.dart`, modelled on the server's `export_handlers.go` and `export_quotes.go`):
  a book is `type: book` with quotes under `## chapter` headings, a film, show or game says `type: movie|show|game`, quotes with no
  work are one `type: quotes` block, a work with no quotes is left out, and yellow (the default colour) is never written. The server
  imports these files, so a library made on the phone can be moved to a server. Share is the share screen (its Markdown format for several quotes
  is this file); Save uses the file picker (no storage permission).
- **Tests.** The screens are tested against `test/support/memory_library.dart`, a `LibraryStore` with no I/O, because a widget test's
  fake clock cannot drive real SQLite. The store itself is tested against real SQLite in `library_store_test.dart`.

## Sending the library to the server

`lib/sync/push_sync.dart` (`PushSync`, one per app, held by the harness) and `lib/screens/sync_screen.dart` (Settings > Connections > Server and sync > Send what is only on this phone,
shown when paired). The design and what it deliberately does not do are [ADR-0015](ADR-0015-Sync-Starts-As-A-Push-That-Only-Adds.md);
the sync that reads the server back is [ADR-0016](ADR-0016-Conflicts-Are-Chosen-Per-Item-Never-By-A-Rule.md), below.

- **The log gets counts and item numbers**, never a title or the words of a quote, like every other line the app logs.
- **A standalone quote moved onto a work** (`lib/sync/quote_attach.dart`, [ADR-0165](ADR-0165-A-Standalone-Quote-Can-Be-Attached-To-A-Work-And-The-Phone-Maps-It-As-The-Server-Does.md)) is asked of the server through the queue of offline changes, and while it waits the push skips the quote and the pull skips the server's standalone row.
- **`ApiException.body`** keeps the server's JSON for a refused request: a 409 on a quote carries `{"existing": {...}}`, and the push links
  to that row instead of creating a copy.
- **The fake server** (`test/support/fake_server.dart`) answers the five create routes with the validation that matters here (colour,
  source, media type, a title it can refuse, duplicate quotes with the existing row, a network that drops after N creates), so the push is
  tested over the wire shape and not against its own assumptions. If the server's create routes change, change the fake with them.
- **`setWorkServerId` and `setQuoteServerId` do not touch `updated_at`.** Being on the server is not an edit; if it were, every push would
  make every item look changed to the pull.

## The Share screen

`lib/screens/share_screen.dart` (`ShareScreen`, opened with `openShare`), `lib/share/share_subject.dart` (`ShareSubject`: `QuoteShare`,
`QuotesShare`, `AnthologyShare`), `lib/share/sharer.dart` (`Sharer`, `ShareScope`), `lib/library/share_format.dart` (`ShareFormat`,
`shareFieldsOf`, `shareDefaults`, `buildShareText`, `buildQuotesText`, `shareCredit`) and `lib/share/share_picture.dart` (`SharePicture`).
**Every share in the app is this one screen** ([ADR-0031](ADR-0031-Every-Share-Is-One-Screen-With-A-Subject.md)); no other screen calls Android's share sheet. The subject says what the
formats are, what the parts are and how each format is written; the screen is the same for all. It mirrors the web dialog
(`web/frontend/src/share.jsx` in the Tippani repository) for one quote: the same five formats, the same parts, the same parts off by default.
Keep the two in step when one changes. The picture is the card with only the switched-on parts drawn; the text formats are the same parts as
text, regenerated on every change. The picture ignores the phone's and the app's text size and bold text (`SharePicture` sets that
itself), so the preview and the file do not change with them; the screen around it follows them as usual.

The **context viewer** (`lib/screens/quote_context_screen.dart`) with nothing stored for a quote draws `EmptyState` with a way to Source
files, which reaches it through `SourcesScope` (`lib/sources/sources_service.dart`), filled in by the app from the harness.

- **One sender.** `Sharer` has `text`, `image` and `file`; `SheetSharer` is the only code that calls `SharePlus`, and a test puts
  `FakeSharer` (`test/support/fake_sharer.dart`) in a `ShareScope` above the screen. No screen takes a `share:` function.
- **The logs are not a share of a quote, a work or an anthology** and keep their own sheet call (`harness/log_screen.dart`).
- **A quote shared is a quote seen.** As the web dialog does, the screen sends `POST /review/seen` (`book`, `screen` or `utterance`, and the
  server's id) once each time it is opened, after the first share, copy or save that went: a sheet closed without choosing, a save backed out
  of and a failed copy do not count, nor do several quotes, an anthology, a quote not yet on the server, or the copy button on a quote.
  `ShareSeenScope` (`lib/share/share_seen.dart`) carries it from the harness; with no server it waits in `OfflineWrites`.

## Reading aloud

`lib/speech/speaker.dart` speaks through Android's TTS service. `chooseVoice` is a plain function (tested): the reader's own pick for its
language, else the best installed voice (quality first, then online before on-phone). `lib/speech/speech_settings.dart` keeps the choices in
SharedPreferences. Screens take a `Speaker`, so tests use a fake.

## The quote screen, sharing and saving

`lib/screens/quote_screen.dart` (`QuoteScreen`) and `lib/library/quote_text.dart` (`quoteAttribution`, `quoteShareText`). A quote in the
library or on a work's page opens here, not in the editor; Edit is in its app bar.

- **The picture is `SharePicture`, not the quote screen.** The Share screen draws it inside a `RepaintBoundary` and `captureCard`
  (`lib/screens/quote_card.dart`) turns that into a PNG `shareWidth * shareScale` pixels wide. `QuoteCard`, in the same file, is an older
  card that no screen draws; only tests use it.
- **Sharing and saving go through objects the screen is given** (`Sharer`, from `ShareScope`, and `BackupPicker.save`), so a test stands in for
  the share sheet and the file picker. Nothing here reaches a server.
- **Testing a picture needs real time.** Drawing an image is not driven by the widget test's clock: draw it inside `tester.runAsync` (see
  `test/share/share_text_size_test.dart`). One message per test: a snackbar made while a picture is drawing gets a real timer, and two of
  them in one test fire after it ends.

## Syncing with the server (the pull)

`lib/sync/pull_sync.dart` (`PullSync`, held by the harness as `harness.pull`), `lib/sync/fingerprint.dart` and `lib/screens/settings/server_page.dart`
(Settings > Connections > Server and sync, shown when paired). The design is [ADR-0016](ADR-0016-Conflicts-Are-Chosen-Per-Item-Never-By-A-Rule.md); read it first.

- **Who moved is read from `synced_hash`, never from `updated_at`.** The server does not give a work's `updated_at`. `fingerprint.dart` turns
  the fields that sync into a canonical form on both sides (`quoteFields` and `serverQuoteFields`, `workFields` and `serverWorkFields`) and
  hashes it. If you add a synced field, add it to **both** forms, or the two sides will never compare equal, and add a test in
  `test/sync/fingerprint_test.dart`. A field the server cannot keep must be left out of the compared form (a film quote's chapter is).
- **Ids mean nothing without the table.** Book 5 and film 5 both exist, and so do annotation 5, dialogue 5 and quote 5. Every lookup is by
  `(Realm, id)`; `test/sync/pull_sync_test.dart` has a test with colliding ids.
- **Everything is read before anything changes**, so a connection that fails half way changes nothing. The library is read once a sync (the
  works index, then every quote), and the rows are written a page at a time (`pagedWrites` in `paged_writes.dart`, 500 a page), each page one
  `bulk` that is not the reader's edit: no `changes`, so the automatic sync never starts a second run for what it wrote itself. A row that has to
  talk to the server hands that back to run after its page is written, so no transaction is held across a request. A refused write (400, 409)
  is reported and the sync goes on, a 404 counts the item as gone on the server, anything else stops it.
- **Twins are found by lookup, not by comparing every pair.** `WorkTwins` and `QuoteTwins` in `fingerprint.dart` index the candidates once by
  realm (or work) and squashed title (or words) and give exactly the first match a pairwise scan would; `test/sync/twin_matching_test.dart`
  keeps the pairwise rule as its oracle. The push hands the `/books` and `/movies` lists it read (with what it made) to the pull that follows,
  so a run reads them once, unless a work's delete goes first.
- **A long answer is read off the screens' isolate.** `ApiClient` decodes an answer of `readAwayFrom` (256 KB) or more with `Isolate.run`.
- **A write to the server is the server's own row with the phone's fields over it** (`_putQuote`, `_putWork`). The server's update replaces
  the whole record, and the phone holds only some of it, so building a body from the phone alone would wipe a sticker or a description.
- **With a server that has the change feed** (`incremental-sync`, [ADR-0073](ADR-0073-A-Sync-Reads-What-Changed-Since-The-Last-One.md)) the
  lists are not read: `GET /sync/changes` is read a page at a time from the cursor kept in the library's file (`syncCursor`, per server and
  account), each page written through the same per-row steps before the next is asked for. No cursor (a first sync, a reset) reads the whole
  library and applies what is missing under the wipe guard; a linked row changed here that no page brought is compared with its own row read
  alone. `FakeServer.offerChangeFeed` makes the fake speak the feed, from its own rows as a test changes them.
- **Conflicts are never stored.** `AutoSync` holds them in memory; closing the app forgets them, and the next sync finds them again.
- **`setWorkServerId` and `markWorkSynced` do not touch `updated_at`.** Being linked or agreed is not an edit.
- **The fake server** answers the list routes (`/books`, `/movies`, `/annotations`, `/dialogues`, `/quotes`, whose key is `utterances`),
  `GET /books/{id}` and `PUT /{route}/{id}`, and has `seed`, `edit` and `remove` so a test can do what the web would.

## Pairing and the account

- **Pairing is a typed code.** Tippani's web Settings > Devices > Pair a device shows an 8-character code, good for five minutes
  and once. `normalisePairingCode` ignores case, spaces and dashes and reads `O`, `I` and `L` as the server's alphabet does. The
  claim (`POST /auth/devices/claim`) carries no credential; the token it returns goes to secure storage and never to the log.
- **401 and 403 are different.** 401 means the server no longer accepts the token (the phone was unpaired on the web): the app
  forgets it and Home says so. 403 means the token is good but not allowed (an admin-only route asked by a non-admin): it never
  unpairs the phone.
- **`isAdmin` is asked, not stored.** `GET /auth/me` on open and after pairing; a demoted admin loses the admin screens the next
  time the app opens.
- **Unpairing** asks the server to forget this phone (the row `GET /auth/devices` marks `current`, server API revision 9) and then
  forgets the token here whether or not the server could be reached. On an older server the device list says it cannot tell which
  row is this phone.

## The two logs

**This phone's log** (the app log) is this phone's own record (`lib/harness/app_log.dart`). **Server log** is the Tippani server's, read from
`GET /admin/logs` by an admin (`server_log.dart`, `server_log_screen.dart`): levels, a window set by the server's clock, a keyword,
paging with the first answer's window sent back so lines logged meanwhile are in neither page. They are never mixed on a screen,
in Copy or in Share, and the server's lines are redacted on the way out like the app's. On the screen a line is stamped with the
phone's clock under its day's heading, and a warning stands in a band; Copy and Share keep the full UTC stamps.

## Decisions made in the scaffold

- **Package id** `io.github.aaronified.tippani`, as the plan suggested.
- **Cleartext http is allowed** (`android:usesCleartextTraffic`), because a self-hosted server on the home network is usually plain
  http and Android blocks it by default. The connect screen warns before it keeps an http address that is not on a private network.
- **The app refuses a server outside its range.** `builtForRevision` and `minServerRevision` in `lib/api/capabilities.dart` are the
  contract with [Tippani](https://github.com/aaronified/tippani): raise `minServerRevision` when a screen starts to need something a
  later server revision added, and the app will say "update the server" instead of calling a route that is not there.
  A server's `min_app_version` above `appVersion` is the app too old. A screen that needs one server feature asks `ServerFeature` in
  `lib/api/server_standing.dart` (whether the server's `features` name it, and which release brought it, for "Update your Tippani server to
  {version} or newer."): a new server-backed row adds its feature there, and `AppController.status` is the one answer to "how is the server"
  ([ADR-0123](ADR-0123-Where-The-Phone-Stands-With-Its-Server-Is-Answered-In-One-Place.md)).
- **The log is written a moment after each line**, not on every line, and a test turns that timer off (a pending timer fails a widget
  test); the Share button writes it first.
- **`dynamic_color` is pinned to 1.8.x.** From 2.x it builds on the separate `material_ui` package, whose `ColorScheme` is not the one
  in Flutter's own material library, so the two cannot be mixed in one app yet.

## Not built

What is left is the open tasks in the [plan](Plan.md)'s Tasks list, which also holds the owner's 13 November 2026 asks (everything available offline and
synced, including anthologies and contexts, and a Server tab that holds all server management).

## Sync, in four parts

`lib/sync/`: `push_sync.dart` (sends what is only on the phone, linking a twin the server already has), `pull_sync.dart` (reads the server, applies
changes both ways, deletes, conflicts), `fingerprint.dart` (what counts as the same item and as a change), and `auto_sync.dart` (when to run). The
decisions are ADR-0015 to ADR-0018. Tests drive the first three against `test/support/fake_server.dart`; `auto_sync_test.dart` drives the timers
with the test clock and a settable clock for the back-off. A widget test that starts an `AutoSync` must dispose it before it ends (see `testAuto`),
and the harness leaves it unstarted in tests (`Harness.runAutoSync`).

## The share picture

`lib/share/share_picture.dart` is one widget, `SharePicture`, at its own width (`shareWidth` 640). The Share screen shows it scaled down in a
`FittedBox` and makes the file from the unscaled `RepaintBoundary` at `shareScale` (2), so the file is 1280 wide and as tall as the content. The
constants (paddings, type sizes and line heights, gaps, palettes, grain sizes and strengths) are the web's from `web/frontend/src/quoteImage.js`
and `theme.js`, under the same names where there is one. The grain tiles are in `assets/share`, the fonts (Newsreader, Noto Serif Bengali and
Devanagari, IBM Plex Mono, Caveat) in `assets/fonts/share` with their licences. Each passage on it is bounded by `cutForPicture`
(`lib/share/picture_cut.dart`: 1,200 letters or 30 lines, then "…" and a line saying it continues); the text shared with it is whole
([ADR-0125](ADR-0125-A-Share-Picture-Prints-About-1200-Letters-Of-A-Passage-And-Says-It-Continues.md)).

A one-word token drawn on screen (a long tag, a username, an address) is a `BreakableText` (`lib/text/soft_breaks.dart`), which offers
line breaks at its separators in what is drawn only
([ADR-0126](ADR-0126-A-Long-Unbroken-Word-Breaks-At-Its-Separators-On-Screen-Only.md)).

## The words: tokens, in English and Bengali

Nothing a reader sees is written in the code. Every string is a **token**, and the words for it are in two languages.

- The tokens are the server's own. `assets/l10n/en.txt` and `bn.txt` began as copies of the files the server embeds, and are no
  longer copied whole: the server's web strip took out some two thousand tokens only its web pages used, and the app still asks for
  many of them. When the server's text changes, `python3 tools/sync_server_words.py <server>/internal/i18n` carries over the changed
  words of every token both files carry and lists the ones the server dropped, which stay until `tokens_test.dart` shows the app no
  longer asks for them (then remove them by hand); `dart run tool/gen_l10n.dart` after either. What the web has no line for is an `app.<screen>.<name>` token in
  `assets/l10n/app.en.txt`, with its Bengali in `assets/l10n/app.bn.txt` (that file may also carry Bengali for a web token whose own `bn.txt` has none, or says it
  with টি where the app counts with টা).
  Prefer a web token whenever one says the same thing.
- In a widget: `context.tr('token')`, with values for `{place}`s: `context.tr('token', {'n': 3})`. It follows a change of language while
  the screen is open. Where there is no `BuildContext` (a service wording an error), `tx('token')`. A phrase that depends on a number is
  `trn('base', n)` (the tokens `base.one` and `base.other`, with `{n}`); "5 quotes" is `countWords('quote', 5)`; a list is `andList([...])`.
  `tx` and `tr` never go in a `const`; an enum or a const table holds the token as a plain string and the widget that shows it wraps it in `context.tr`.
- Flutter's own words (the selection menu, tooltips, the date picker) come from `flutter_localizations`, in the app's language with Western
  figures (`lib/l10n/flutter_words.dart`, [ADR-0154](ADR-0154-Flutters-Own-Words-Follow-The-Apps-Language-And-Their-Figures-Stay-Western.md)).
- English is compiled in (`lib/l10n/english.g.dart`, written by `dart run tool/gen_l10n.dart` from the two English files; a test fails when it is
  stale), so it is there with nothing to load. Bengali loads from the bundled files. The server's own `/locales` files override per token, and a
  token with no Bengali shows its English, never blank.
- `test/l10n/tokens_test.dart` keeps this true: every token the code asks for has English and Bengali, the two app files agree, a `{place}` in English is in
  the Bengali, and no widget is handed English words directly.
- A count is written once: `countText(n)` puts a comma every three digits, and `{n}`, `{count}`, `{total}` and the other count places get it
  from `fill()` by themselves. A year or a port is not a count and is left alone.
- The server writes why something failed as finished English. `serverWords()` (`lib/l10n/server_words.dart`) says the
  sentences it knows in the app's language and leaves the rest
  ([ADR-0153](ADR-0153-The-Servers-Own-Sentences-Are-Said-In-The-Readers-Language-By-Matching-Their-Words.md)). A screen
  that shows the server's words passes them through it. A new or reworded server sentence needs a token whose English
  is the sentence exactly.

### The Bengali words

`app.bn.txt` follows the server's Bengali style sheet (`docs/wiki/Bengali-style.md` in the server repo) and its owner's rulings. The
ones a reader meets most, one word each, and `test/l10n/bengali_words_test.dart` turns the retired word away:

| Thing | Bengali | Not |
| --- | --- | --- |
| a number | Western digits, `12`, `3.12` | ০-৯ |
| a count | `12টা`, people `3 জন` | `12টি` |
| a file's size | `12 MB` | এমবি |
| work (what a quote came from) | উৎস | রচনা, কাজ |
| quote (all kinds) / book line | উদ্ধৃতি | হাইলাইট, টীকা |
| a quote on its own, the Quotes tab, a board | উক্তি | উক্তি for a quote of any kind |
| film, show or game line | সংলাপ | |
| show / game / cover | শো / গেম / কভার | ধারাবাহিক / খেলা / প্রচ্ছদ |
| Library (the tab) / the whole collection | গ্রন্থাগার / লাইব্রেরি | |
| import / export | ইমপোর্ট / এক্সপোর্ট | আমদানি / রপ্তানি |
| Pending imports | যাচাই বাকি ইমপোর্ট | অপেক্ষমাণ আমদানি |
| waiting (a thing, not a person) | বাকি | অপেক্ষা |
| Daily quiz / review / Practice | দৈনিক অনুশীলনী / অনুশীলন / ঝালাই | কুইজ, পর্যালোচনা |
| save / update / user / key | সেভ / আপডেট / ইউজার / চাবি | সংরক্ষণ / হালনাগাদ / ব্যবহারকারী / কী |
| bin | ডাস্টবিন | বিন, ঝুড়ি |
| a, any, each | একটা, কোনও, প্রতিটা | একটি, কোনো, প্রতিটি |
| the app's name | টিপ্পনী (Latin only where KOReader's plugin shows it) | Tippani |

## The look

`lib/theme/app_theme.dart` (`buildTheme`) is the one place that sets shape, type and spacing over the phone's Material You colours: Inter for the
interface and Source Serif 4 for the words of a quote (`quoteStyle`), both bundled as variable fonts in `assets/fonts` with their SIL OFL licences.
Colours are never picked there, only taken from the scheme. `materials.dart` is the web's material table (sets, tiles, dials) and `material_surface.dart` paints a surface from it (`MaterialSurface`, `ShellAppBar`, `SurfaceCard`); the 27 tiles are in `assets/textures`. `QuoteTile`, `WorkTile`, `MonogramCover` and `EmptyState` are in `library_widgets.dart`.

**Shadows and edge fades** (ADR-0118). `lib/theme/elevation.dart` is the one source of shadows: `Lift.raised` (cards, chips and pills, the
search bar, tiles), `Lift.floating` (tab bar, mini-player, add button, snack bars, bottom bars) and `Lift.overlay` (dialogs, sheets, menus,
popups). A `Material` takes `Elevation.of(context, lift)` and `Elevation.shadowOf(context)`; a surface drawn by hand wears `Raised` or
`Elevation.boxShadowsOf`. A row that scrolls sideways is an `EdgeFadeRow` (or a lazy list inside an `EdgeFade`), from
`lib/widgets/edge_fade_row.dart`, which fades measured, side-aware and 26 px wide as the server's `useEdgeScroll` does; give it
`padding: Elevation.room` when its children are raised pills shorter than a chip. `test/widgets/edge_fade_rule_test.dart` fails on a bare
sideways scroller. Chips that wrap onto rows are a `ChipWrap` (`lib/widgets/chip_wrap.dart`), not a `Wrap`: a chip keeps air round its pill
for the finger, and a plain `Wrap` stands the rows 16 or more apart where the chips in a row are 8 apart.

**The top of a page floats, as one surface** (ADR-0119, after Lexodle's; ADR-0121). The bar has no background: `ShellAppBar` puts its back
button, its title, its actions and its tab row in one `TopBarUnit` in the tab bar's dress, and casts `TopEdgeShadow` (`Elevation.topEdge`)
from the top of the screen; the page fades out under the unit's foot by `Elevation.edgeEase`, as it does under the tabs (`FadeUnderTheBar`).
A screen with a `ShellAppBar` sets `extendBodyBehindAppBar: true` and builds its body in `UnderTheBar`; a tab with a top of its own (Home,
the boards) floats it over its page with `UnderTopBar`. The Boards tab's header is one `TopBarUnit` holding the board's name, the search all
boards share (`TopBarSearch`) and what the board on screen adds through its `BoardTopSlot` (`lib/screens/board_top.dart`), in a `SearchTop`, which holds its text on a short phone (ADR-0143). The Quotes board's filters are not in it while quotes are shown: they are the list's first row (ADR-0171). Either way the list starts at `PageHead.of(context)` (or
`PageHead.under(context, padding)`), the top's twin of `PageFoot`, and nothing is drawn behind the status bar. Every floating add button is a
`FloatingButton` (`lib/widgets/floating_button.dart`), which `test/widgets/floating_button_rule_test.dart` holds to: a small round one,
placed with `FloatingButton.location`, while a list whose rows carry buttons at their end adds from its top bar (ADR-0128, and a board's list
of quotes, ADR-0144). What a fetch, a lookup or a sync came to is worded and raised by `lib/widgets/outcome.dart` and nowhere else
(ADR-0159). A message that takes the place of the last one is raised by `sayMessage` (`lib/widgets/message_bar.dart`, ADR-0168), one that queues with `ScaffoldMessenger` as anywhere; `AppMessenger` (the same file) times it and tells the pages the room it takes, and a page with its
own `Scaffold` and neither `UnderTheBar` nor `DetailFrame` puts its body in `AboveTheMessage` (ADR-0141). While the server cannot be
reached or answers with errors (`OfflineCache.link`, told by every paired request), Home and the shelves carry `OfflineStrip` as the top's
last row, or as a top of its own on Home (ADR-0122), and a popup (`DetailFrame`) carries it under its header (ADR-0138).

**A dialog is drawn one way** (ADR-0132). `buildTheme` sets every dialog's width and title; stacked fields go in `DialogFields` and a password or
key in `PasswordField` (`lib/widgets/dialogs.dart`); a dialog that lays itself out (a date picker, a page opened as a card) takes
`ownDialogWidth` or `ownWidthDialog`. It ends in words: a text button to leave, a filled button naming the act. The exception is a
dialog that asks for one typed value (`askText`), which ends in `EditKeys`, the tick and the cross of an inline edit, as the quote,
work and work details forms end their bar (`FormKeys`, ADR-0170). A cast member, the IMDb link, a board, a password and the date
wheel end in it too; all of them draw it with `DialogKeys` (`lib/widgets/form_keys.dart`). A page or a sheet takes the same `PasswordField` for a password or a key.

**A date or a year is taken by one field** (ADR-0158, `lib/widgets/date_field.dart`): `DateBox` with a `DateController` in a form or a
dialog, `InlineDate` in a page's row. Where one field differs from another (how fine, BCE, Circa, the range) it is a `DateSpec`, never a second
widget; `test/widgets/one_date_field_test.dart` fails on a date asked for any other way. The value itself is a `PartialDate`
(`lib/text/partial_date.dart`), and `lib/text/human_date.dart` says it in words.

**A list under a bar searches and switches in the bar** (ADR-0137): the search is a `BarSearch` (`lib/widgets/bar_search.dart`), tabs whose names
must be read whole are `SharingTabs` (`lib/widgets/sharing_tabs.dart`), a figure is kept with its noun by `unbroken` (`lib/l10n/l10n.dart`), and
deleting one thing for good is in the row's menu.

**A list row on the listening screens is a `RowCard`** (`lib/widgets/row_card.dart`), with `RowGroupHeading` over a group, so a heading, a
total and the rows' pictures share one edge; **how a download stands is text, and what stops or deletes it is a red button apart from it**
(ADR-0134).

**A settings page is groups of rows on cards**: `PrefPage` and `PrefGroup` (`lib/screens/prefs_widgets.dart`); a card built some other
way wraps its rows in `CardRows`, so each keeps the same room above and below. A row carries one short line, with no full stop, and
a status or a count is said once (ADR-0136).

**A colour is chosen with `ColourSwatch`** (`lib/widgets/colour_swatch.dart`), a round dot that gets a ring and a tick, and a tag's colour and
style are drawn as one small `TagMark` (`lib/widgets/tag_mark.dart`). Every popup menu opens under what was pressed (`popupMenuTheme` in
`buildTheme`), and a menu of choices is made of `CheckItem`s with no `initialValue`, so the tint on the chosen row is the only mark.

**Chips that wrap go in `ChipWrap`** (`lib/widgets/chip_wrap.dart`), which keeps the rows as far apart as the chips in a row. A pill the app
draws itself goes in it as a `BarePill`, so it gets the air a Material chip already has; without that the rows overlap.

**A text box of several lines that can scroll goes in `FieldEdgeFade`** (`lib/widgets/field_edge_fade.dart`), which fades the words at the
end that holds more. **One choice of a few is a `FittingSegments`** (`lib/widgets/fitting_segments.dart`): one joined button at any size.
**A name the reader is there to read is said whole above normal text size** (ADR-0142): its `maxLines` and `overflow` come from
`nameLines` and `nameOverflow`, a search field's `hintMaxLines` from `hintLines` (`lib/widgets/large_text.dart`). A shelf's titles
(a card, a cover, a pile) have no line limit at any size (ADR-0151).
A language is shown in a form by its name (`languageName`) and stored through `languageStored` (`lib/text/language_names.dart`). A dictionary
word takes its language from `wordLanguage` there, which reads the script where the quote names none (ADR-0135).

**A details card folds its empty rows with `EmptyFold`** (`lib/detail/empty_fold.dart`), on a work's, a person's and a character's page alike
(ADR-0131).

**A page with its own large name hands `DetailFrame` its key as `bigTitle`**, as a person's and a character's page do: the header stays
blank until that name has scrolled away, so it is not printed twice. On those pages Reframe is offered only once `canReframe`
(`lib/people/frame_dialog.dart`) has drawn the kept picture.

**A settings page is drawn one way** (`lib/screens/prefs_widgets.dart`). `PrefPage` is the page, `PrefGroup` a titled card of rows (its
heading is the one heading style on a settings page), and a setting with a few named values is a `ChoiceTile`, which says the value in force under
its name and opens a sheet of choices; a dropdown at the end of a settings row is not used. The name above a slider takes `settingTitleStyle`, the
style of a row's title, so a slider and a row on one card read alike. Every row built by hand on a card keeps a list tile's inner margin (`prefInset`), and a
slider there is wrapped in `CardSliders`, so its track ends on that margin too. A form's pick-one field (a quote's Kind, From and Board) is a
`DropdownButtonFormField` with its label; the buttons of a screen are one filled button for the press it is for and outlined ones beside it.
Where a row is filed follows what a reader comes about, and a new one is added to the search's catalogue too
([ADR-0162](ADR-0162-Settings-Is-Grouped-By-What-A-Reader-Comes-About-And-Searched-In-Both-Languages.md)): Look and language holds App colours and Surfaces and light; how long the Bin keeps things is chosen on the Bin.

To see every screen without a phone, build the browser preview and open it in a phone-sized window (an iPhone user agent shows how the page
transitions and scrolling feel on iOS):

    flutter create --platforms=web .        # once; web/ is not committed
    flutter build web -t tool/preview/main.dart

`tool/preview/main.dart` runs the real app over made-up books, films, boards and quotes held in memory, and a made-up server (the tests' `FakeServer`, `FakeAnthologies` and `FakeTools`, already paired), so the screens that need a server have something to show. `flutter build web` adds
`web/**` to `analysis_options.yaml`: restore the file before committing.

## The sections

`Shell` (`lib/app.dart`) builds Library, Catalogue and Quotes from one `LibraryScreen` with a `LibrarySection` each, then Anthologies where the harness has an
`AnthologyService`, then Settings. The icons are the web app's four SVGs in `NavSection` (`nav_icons.dart`), tinted by the icon theme of the bar. The
screens sit in an `IndexedStack`, built the first time each is opened and kept from then on (a board of the Boards tab likewise, in `SwipePager`),
and each follows `LibraryStore.updates` while it is in sight and reloads once when it comes back. A harness with no library (a test of the server screens alone) shows a Home tab instead.

## The changelog in the app

`CHANGELOG.md` is bundled into the app and parsed by `parseChangelog`. The app shows each change by `changeHeader` only (the text before a colon if it is
at most 70 characters, else the whole line if it is short, else the first sentence cut at 100), and `ChangelogScreen` (Settings > What's new) ends with
a link to `changelogUrl` on GitHub, opened through an injectable `OpenLink`. So **start every changelog entry with a short title and a colon**; the
details go after it and are read on GitHub.

## Choosing words on the picture

`CaptureScreen` asks the recogniser for hOCR first. `parseHocr` is lenient (it never throws; a word with no box or no text is skipped) and gives a
`RecognisedPage`; `PageSelection` holds the chosen word indexes and builds the text. `PageSelector` uses one `ImmediateMultiDragGestureRecognizer`
for everything on the picture: a finger that lands and lifts without moving far is a tap, one that moves draws a box. That recogniser is deliberate:
the picture sits in a scrolling page, and an ordinary tap-and-pan recogniser loses to the page's scroll on any mostly vertical drag. The same is
true of the crop handles in `AdjustScreen`. If hOCR is empty or throws, the screen falls back to `TextRecogniser.read`.

## Straighten and crop

`page_geometry.dart` is plain Dart over a `Luma` (brightness bytes), so it is tested with drawn pages: `estimateSkewDegrees` projects the ink onto rows for each
angle and takes the angle that piles it up most (coarse at a degree, then a tenth), and `textBounds` is the ink's 1st to 99th percentile box once
turned. `PageAdjuster` is the seam to the picture work: `DevicePageAdjuster` decodes at 480 px to look and at up to 3000 px to make the picture
(`dart:ui` canvas: white ground, turn about the centre, draw, cut), and `AdjustScreen` previews with Flutter's own rotation so what is shown is what is made.
The preview rotates about the picture's centre and the crop is in fractions of the picture's own box, which is exactly how `render` draws it.

## Capture

`CaptureScreen` (a photographed page, read by Tesseract) and `VoiceScreen` (speech to text through the phone's recogniser) each pop a `CapturedText`;
`QuoteFormScreen` puts it in the words (`_put`) and is the only place a quote is made from them. They take a `PhotoSource`, a `TextRecogniser` and a
`VoiceListener`, so a test stands in for the camera, Tesseract and the microphone.

## Boards

A board (`Board` in `models.dart`, table `boards`, `quotes.board_id` with `ON DELETE SET NULL`) is a shelf for standalone quotes, mirroring the server's.
The store forces `board_id` to null for a quote that has a work. Names are unique in any letter case. `quotes()` takes `boardId` and `unfiled`;
the Library filters with them and groups client-side (`_groupedQuotes`). They are not synced yet: when they are, the quote fingerprint must
carry the board by its server id, and a board needs a `server_id` and a pending-deletion route like works and quotes have.

## Work details

`PairedWorkDetails` (`lib/tools/work_details_source.dart`) reads a work's own record and its cast when a work's page opens, and the page keeps
the answer in `works.details` as JSON (`WorkDetails` in `models.dart`, tolerant of anything: it never throws on a record it does not
understand). It is read-only metadata, kept out of the sync fingerprint, so it can never be a conflict. A page asks once per visit, and only
when the details were never fetched or are over a day old; if the server does not answer, what was kept stays on show.

## Covers

`CoverCache` (`lib/library/cover_cache.dart`) fetches `GET /covers/{name}` once into `<app support>/covers/` and answers from disk after. The server
names a cover file once and never reuses the name, so nothing is ever refreshed: a changed cover is a new name, which the pull stores on the work
(`Work.cover`). Names are checked against the server's own pattern before any fetch or file path is built. A failed fetch is not retried for two
minutes. `CoverScope` hands the source to every screen from above the navigator, and `WorkCover` draws a work's picture or a fallback.

## Testing against a real server

`test/live/live_sync_test.dart` runs the real push and pull code against a real Tippani server (it checks what the server really holds
after each step: a book and its quote, a loose quote, a film and its dialogue, an edit each way, and a conflict resolved). It is skipped
unless two variables are set, so `flutter test` stays offline.

1. Build and start a server on an empty data folder (from the Tippani repository; `go build -o tippani-local ./cmd/tippani`), for example
   `TIPPANI_BIND=127.0.0.1:18080 TIPPANI_DATA=./livedata ./tippani-local`.
2. Make the first account: `POST /api/auth/signup` with `{"username":"tester","password":"correct-horse-9"}` (the password may be at most
   20 characters), keeping the session cookie. Then `POST /api/auth/devices/pair` with that cookie answers with a pairing code.
3. `TIPPANI_LIVE_URL=http://127.0.0.1:18080 TIPPANI_LIVE_CODE=<code> flutter test test/live/live_sync_test.dart`.

Start from an empty data folder each time: the two tests share the server, and anything left from an earlier run comes down on the next.
The first run of this test (7 November 2026) found that the server's own names differ from the guesses the fake server was built on in only
small ways (`quote` for a quote's words; case in tags is kept), and that the bodies the sync sends are accepted.

## Listening (Audiobookshelf)

The plan is [Plan: listen, read and bookmark](Plan-Listen.md); the decision is [ADR-0036](ADR-0036-Listening-Is-Native-And-The-Audiobookshelf-Sign-In-Lives-In-The-Keystore-Vault.md). Every folder has a README that names its files; this is the map.

| Where | What |
|---|---|
| `lib/listen/abs/` | The Audiobookshelf client, models, `AbsAccount` (is it available now), and `GatewayAbsClient`/`AbsGateway` (every call goes through the Tippani server, ADR-0053, ADR-0059) |
| `lib/listen/player/` | The Dart side of the native player: snapshots, controller, settings, downloads, bookmark clips and their pipeline into the annotations |
| `lib/listen/mirror/` | Making the books of a library into works with audio editions (matching, `editions.db`, undo) |
| `lib/screens/listen/` | The screens: browse, a book, the player, the sheets, the mini player, the Listen tab, the Bookmarks list (a tab of Import and checks, beside Imports), Listening settings, the mirror section |
| `android/app/src/main/kotlin/.../listen/` | The service, the chapter player, Audiobookshelf over HTTP with the one token refresh, downloads, the Android Auto tree, clips (`clips/`) and widgets (`widget/`) |
| `android/app/src/main/kotlin/.../AbsVault.kt` | The Keystore vault (the server address and device token; it deletes the old Audiobookshelf sign-ins) |
| `android/app/src/main/kotlin/.../TippaniServer.kt` | The player's own encrypted copy of the Tippani server address and device token, set and cleared by Dart's `SettingsStore` through `lib/settings/server_mirror.dart` (ADR-0056) |

**Running it.** `flutter test` covers the Dart side against `test/support/fake_abs.dart` (an in-memory Audiobookshelf) behind `test/support/fake_tippani.dart` (the Tippani gateway in front of it) and `test/support/fake_listen.dart` (an in-memory native player). The Kotlin side has JVM tests: `gradle -p android :app:testDebugUnitTest` (`flutter build apk --debug` makes `android/gradlew`; `JAVA_HOME` must be the Android Studio JDK). Nothing here is tested on a device by CI: the owner-run checks are listed in the pull requests (head unit, Keystore, download job, speech service, widgets).

**When something does not work.**

| Sign | Likely cause |
|---|---|
| "Sign in again" | The server's Audiobookshelf connection needs the password again: Settings > Connections > Audiobookshelf |
| Nothing mirrors | No library is ticked on the Audiobookshelf page: nothing mirrors by default |
| Downloads wait | Wi-Fi only is on (the default) and the network is metered |
| Bookmarks wait for words | Below 15% battery, a book is playing, or the phone is hot; the work page's bookmarks card says which |
| No notification | The notification permission was refused; playback and Android Auto still work |
