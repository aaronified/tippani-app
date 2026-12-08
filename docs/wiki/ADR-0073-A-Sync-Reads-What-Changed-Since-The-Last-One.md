# ADR-0073: A sync reads what changed since the last one, and a shelf draws a small copy of each cover

- **Status:** Accepted. The owner's request, 8 December 2026, after the server built the change feed (Tippani ADR-0950) and small
  covers (Tippani ADR-0951). It makes the two decisions [ADR-0072](ADR-0072-A-Library-Of-Ten-Thousand-Works-Is-Read-Once-And-Written-In-Pages.md)
  left to the owner, and refines ADR-0016 to ADR-0019 (how a sync decides and deletes) and ADR-0072 (how it writes). None of their rules change
  for a server without the feed.

## Incremental sync

**Decided.**

- **The feed, when the server offers the version this app reads.** `/capabilities` naming `incremental-sync` AND `incremental_sync: 1`:
  the sync reads `GET /sync/changes?since=<cursor>&limit=500` a page at a time and no list. Anything else (an older server, a feed of
  another version, capabilities not asked yet) is the full read, exactly as before.
- **Each page is written before the next is asked for**, in `bulk` pages of 500 (`pagedWrites`), never across a network call: works,
  then boards, then quotes (a quote's work and board ride on its page), then what the page says was deleted, then where its standalone
  quotes are filed. Every row is an upsert through the same per-row step as the full read (fingerprint, twin, verdict, cover, shelf), so a
  row that comes twice (a work with each of its quotes, a row changed while the phone pages) is written once: the sync reads back what it
  wrote, so the second time sees the first.
- **The cursor is kept after its page is written**, in the library's own SQLite file (`sync_cursor`, schema 12) with the owner it
  belongs to (server address and account, `AppController.owner`). A crash replays the page; a page that stops (the network, a send
  refused) keeps the cursor of the page before. A cursor kept for another owner is never read. It is dropped when the pairing ends
  (unpair, forget, another server: `offline.whenCleared`) and by `replaceAll` (a restore of the app's own backup).
- **No cursor means the whole library, and it is kept only at the end.** A first sync, or a `reset`, reads the feed from nothing; what
  the phone holds that no page named is then gone, and goes as after a full read, **under the same wipe guard** (ten or more and over half
  of everything linked: nothing removed, counted as held back), boards with theirs. Until that end the cursor is not kept, so a bootstrap
  that stops starts again from nothing rather than continuing and never reaching the absence step. **A bootstrap the guard held back keeps
  no cursor either**: a cursor would make every later sync read only what changed after it, and the rows held back would never be looked
  at again. Each sync then reads the whole library and decides afresh, until the server holds what the phone holds or the reader settles it. A reset is obeyed once per sync; a
  bootstrap told to reset stops as a bad answer rather than looping.
- **A deletion the feed names is applied without the wipe guard**, by the rule the full read uses for a missing row: gone here if
  unchanged since the last agreement, otherwise unlinked and sent again as new. A deleted work takes its linked unchanged quotes with it
  (the server's cascade), whichever page their own deletions come on; a work still holding a quote is unlinked, not removed. An id the
  phone never held is passed over.
- **What changed here and no page brought** (a linked work or quote whose fingerprint differs from its agreement, or that never agreed) is
  compared with the server's row: sent, marked agreed, or offered as a conflict. A conflict is therefore found again every sync until it is
  settled, as before. Up to eight rows of a kind are read one call each (`GET /books/{id}`, `GET /annotations?id=`: the server's `?id=`
  takes one id, and its `onlyIDs` filter is the feed's own, not a list parameter); past that, when it takes under a third as many calls, the
  list is read a page of 1,000 at a time (`?limit=1000&offset=`) and the rows picked out. A row the pages did not carry is read on its own
  before it is called gone: the lists are newest first, and a row deleted on the web while the phone pages moves every later row up a place.
- **An audio time only the phone holds goes up on the next sync** (ADR-0057's rule: the server's time is never overwritten). Whether the
  server holds a quote's time is kept with the quote (`audio_on_server`, schema 12), set from every row the sync reads. A linked book quote
  holding a time the server is not known to hold is read with the edits above and its time sent; one whose send failed is tried again the
  next sync. Nothing is marked when the send succeeds: the write puts the row in the change log, and the next sync reads it back with the
  time in it. A board renamed here is sent over the row kept at its last
  agreement; a quote moved to another board here is sent.
- **The push reads no list.** With the feed, the automatic run reads the feed first when a work waits to be sent (`PullSync.catchUp`), so a
  work the web made since is linked as a twin in the page; the push then sends without reading `/books` and `/movies`, and the sync after it
  reads only the rows the push made, which come back as the same rows.

**Measured** (the fake server, 2,000 books and 8,000 highlights): a sync with nothing changed but one note read 2,095,110 bytes in 6
requests the old way and 494 bytes in 1 with the feed; the first sync with the feed read 2,310,705 bytes in 20 pages (a quote's work
rides along), taking about 26 seconds in the test with the event loop never held more than about 150 ms.

The bound on the event loop is asserted at 600 ms; the same sync with SQLite on the thread that draws (`databaseFactoryFfiNoIsolate`, a
page's writes back to back with no turn between them) measured 855 ms to 1,045 ms and fails it.

**Not done.** The credit-separator setting the server cannot follow (Tippani ADR-0950) is the server's limit and stays one.

## Cover thumbnails

**Decided.**

- **A tile asks for a small copy; the work page and the full-screen view ask for the original.** `CoverSource.tileFor(name, pixels)` takes
  the device pixels the tile decodes at (`posterPixels`); the cache asks `GET /covers/{file}?w=` the narrowest of 120, 240 and 480 that
  covers it (56 points at one pixel a point: 120; at 2.75: 240), and the original past 480. `fileFor` is always the original. The work
  page's cover is `WorkCover(original: true)`, the owner's: the original square picture there.
- **Only a server that names `cover-thumbnails` is asked with `w`**; an older one ignores it and would send the original anyway, so the
  cache asks for the original without it. A cover kept on the phone (Audiobookshelf's, a picture chosen here) is drawn from the phone and
  never asked of the server.
- **Two kinds of file.** Originals stay in `covers/`; small copies go to `cover_thumbs/<width>/<name>`, beside it, with the extension of
  what the server sent (its `Content-Type`): the server makes a GIF's copy as a PNG, so `x.gif`'s copy is kept as `x.png`. A WebP or an SVG
  the server cannot shrink comes whole and keeps its own. A small copy is never
  answered for the original. A tile is answered from the original when it is on the phone, else from the narrowest copy at least as wide;
  a tile that grows asks again and keeps drawing what it has until the wider picture comes. The ADR-0072 rules hold for both kinds: four
  fetches at once, the newest asked first, an ask nobody waits for dropped, the known files answered in the first frame, a failed one tried
  again after two minutes.
- **The shelf kept for reading offline is the small copy** (`keepWorkExtras`, 240 wide), not the original.
- **Every other picture the server keeps in `/covers/` is asked for the same way when it is drawn small**: portraits and character
  pictures (`StoredPicture` with a size, `PersonFace`, `FileArt`), boards' pictures, anthologies' covers and posters, and the account's
  avatar. Each asks at its box's longer side in device pixels (`boxPixels`), so a picture of another shape than its box still fills it. A
  picture with no size of its own is the original: the image viewer, and the portrait framing editor, which reads `PeopleDirectory.file`.
  Pictures made into a shared image (`share_people.dart`) are read whole.
- **Small copies are derived data.** Android's backup leaves `cover_thumbs` out (`backup_rules.xml`, `data_extraction_rules.xml`); the
  app's own backup never held pictures. A cover discarded takes its copies; after a sync, copies of covers no work uses any more go.

**Measured** (the fake server): a 1,500 by 2,250 cover drawn in a 56-point tile downloads a 120 by 180 copy, under a fiftieth of the
original's bytes.

**Why.** A sync that reads every list moves the whole library every time, and a shelf that downloads every original moves gigabytes to
draw tiles 56 points wide; the server now answers both questions cheaply.

**Instead of.** A cursor kept in the settings (a restore of the library would keep a cursor its rows do not match, and Android's own backup
would restore the two apart); keeping the cursor after every bootstrap page (a bootstrap that stopped would never reach the step that finds
what the server lost); trusting the absence of rows after a reset with no guard (a server restored from an old backup would empty the
phone); one cache directory with the width in the file name (the original's name is the server's key, and a copy could then be taken for
it).

**Consequences.** A test of the sync with the feed needs the fake server's feed (`FakeServer.offerChangeFeed`, `test/sync/
incremental_sync_test.dart`); a test of covers at a size, `FakeServer.coverPicture` with `cover-thumbnails` in its features
(`test/library/cover_thumbnails_test.dart`). A new synced kind on the server needs a new key in the page reader, which refuses a page
missing any of the seven lists rather than reading it as nothing changed.
