# lib/listen/mirror

Making the books of an Audiobookshelf library into works on the phone, so a book's quotes and its audiobook sit together.

- `match.dart`: how a source's book is matched to a work the phone has. Titles compare without case, punctuation, accents or a leading article; authors compare by first author with the words in any order. Same title and author is a strong match (linked silently), same title with no author on one side is weak, anything else is none. Pure, with tests.
- `edition_store.dart`: `Edition` (one form of a work on one source: work, type audio/file/video, source, remote id, linked or missing, how it was matched, which run made it), `MirrorBatch` (one run) and the stores. `SqliteEditionStore` keeps them in `editions.db` beside the library, so the library's own tables and migrations are untouched and a source being down never reaches them. `MemoryEditionStore` is for tests.
- `abs_mirror.dart`: `AbsMirror.run` pages through the chosen libraries and makes each unseen book a work (title, author, language, year only: nothing here makes the server look anything up) or joins it to a matching work; an item the source no longer lists is marked `missing` and its work and quotes stay. `undo` removes the works a run made that have no quote and were not edited since, and unlinks the rest, and says which it left. The works are ordinary local works, so the ordinary push sync sends them.
- `mirror_controller.dart`: which libraries are chosen (per account, nothing until ticked) and running. A run happens on events only: a library ticked, the app opening, the Refresh press.

The screens are `lib/screens/listen/mirror_section.dart` (on the Audiobookshelf page) and `lib/screens/listen/edition_strip.dart` (the Listen button on a work's page). Tests: `test/listen/mirror_test.dart`, `test/screens/mirror_ui_test.dart`.
