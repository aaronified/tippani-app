# lib/screens/listen

The listening screens, copied from the Audiobookshelf app's layout and drawn in this app's own look (Material You). They talk to the native player only through `ListenController` and read the library through `AbsAccount`'s client; none of them holds playback logic.

- `abs_browse_screen.dart`: the library on the phone, in three tabs: Continue (what is partway through), Library (every book, paged, with search) and Series. Also `AbsBookTile` and `AbsProblem`, the one place a server problem is put in words with Try again.
- `abs_book_screen.dart`: one book. Cover, details, Play or Resume (at the server's position), the bookmarks and the chapters; a chapter or a bookmark starts the book from there.
- `player_screen.dart`: the full-screen player: chevron, play method, settings, cover (with the red sync-failed icon), chapter title, the whole-book bar when both bars are on, the main bar (seeks on release, never while dragging), the five controls and the bottom row (bookmark, speed, sleep timer, chapters). A swipe down closes it to the mini player.
- `player_sheets.dart`: the sheets opened from it: speed (presets and tenths), sleep timer (lengths, end of chapter, custom, plus and minus five, cancel), chapters, bookmarks (list, delete, Create Bookmark with a note that starts as the date and time) and the player's settings.
- `mini_player.dart`: the bar above the tabs while a book is loaded.
- `abs_cover.dart`: a cover from its address, or a plain tile; ABS serves covers with no credential.
- `listen_format.dart`: how times are written (clock, time scaled by speed, jump and speed labels, the default bookmark note, which chapter holds a position). Pure, with tests.

Tests: `test/screens/listen_screens_test.dart` and `test/listen/player_test.dart`, against the in-memory ABS (`test/support/fake_abs.dart`) and the in-memory native player (`test/support/fake_listen.dart`).
