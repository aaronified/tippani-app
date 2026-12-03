# lib/screens/listen

The listening screens, copied from the Audiobookshelf app's layout and drawn in this app's own look (Material You). They talk to the native player only through `ListenController` and read the library through `AbsAccount`'s client; none of them holds playback logic.

- `abs_browse_screen.dart`: the library on the phone, in three tabs: Continue (what is partway through), Library (every book, paged, with search) and Series. Also `AbsBookTile` and `AbsProblem`, the one place a server problem is put in words with Try again.
- `abs_book_screen.dart`: one book. Cover, details, Play or Resume (at the server's position), the bookmarks and the chapters; a chapter or a bookmark starts the book from there.
- `player_screen.dart`: the full-screen player, laid out and sized as the Audiobookshelf app's (its dark theme, value for value): the screen is the cover's average colour under a fade to dark, the cover above the middle with the title and author under it, the whole-book bar when both bars are on, the chapter bar with its times above it, the five controls (first and last chapter, jump back and forward with their labels, the play button in the cover's colour) and the row of bookmark, speed, sleep timer and chapters. The main bar seeks on release, never while dragging. A swipe down closes it to the mini player. Landscape puts the cover on the left half.
- `cover_color.dart`: `CoverColor`, the average colour of a cover and whether it is light, worked the way the Audiobookshelf app's colour library does it by default.
- `player_sheets.dart`: the sheets opened from it: speed (presets and tenths), sleep timer (lengths, end of chapter, custom, plus and minus five, cancel), chapters, bookmarks (list, delete, Create Bookmark with a note that starts as the date and time) and the player's settings.
- `mini_player.dart`: the bar above the tabs while a book is loaded.
- `abs_cover.dart`: a cover from its address, or a plain tile; ABS serves covers with no credential.
- `listen_format.dart`: how times are written (clock, time scaled by speed, jump and speed labels, the default bookmark note, which chapter holds a position). Pure, with tests.

Tests: `test/screens/listen_screens_test.dart` and `test/listen/player_test.dart`, against the in-memory ABS (`test/support/fake_abs.dart`) and the in-memory native player (`test/support/fake_listen.dart`).
- `work_formats.dart`: on a work's page, `WorkFormats` (one small icon tile per form the work is held in, beside the shelf button: audiobook, book file, video, quotes with their count; a tick in the corner when it is on this phone, a cloud when it needs the server; press and hold for the name and state) and `WorkPlayButton` (the floating Listen button above Add a quote, for a work with an audiobook on Audiobookshelf).
- `abs_look.dart`: the Audiobookshelf app's black theme as constants, `AbsBar` (its rounded bar with the ready and played stretches and the round thumb) and `AbsMarquee` (a line that scrolls when it is too long), used by the player and the mini player.
- `mini_player.dart`: the bar above the tabs, that app's minimised player: cover, scrolling title, author, jump and play buttons, times and a thin bar.
- `progress_actions.dart`: Remove from currently playing and Reset progress, done on the Audiobookshelf server (reset asks first).
- `history_screen.dart`: the play history the server keeps, newest first, a page at a time.
- `speech_check_screen.dart`: Settings > Bookmarks > Speech check ([ADR-0050](../../../docs/wiki/ADR-0050-The-Speech-Check-Screen-Tests-Each-Route-With-A-Saved-Sample.md)). Three rows (this phone, online through the phone, Tippani's own model), each with a status pill, words, one fix button and its own Test button, and a Will use line worked from the last test of each. Opened from `listen_settings_screen.dart`. Tests: `test/screens/speech_check_test.dart`.
