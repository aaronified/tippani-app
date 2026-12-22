# ADR-0093: The reader's fonts are the same on the server and every phone

Source of truth: this wiki page.

- **Area:** [Later decisions, in the order they were made](ADR-Index.md#later-decisions)
- **Status:** Accepted and built. The owner, 11 December 2026: *"add atkinson hyperlegible and other typefaces made for ebooks"*, *"libron"*, *"all these fonts will be available throughout the app and server"*, and on the mockups: *"what is book's own? say the font name"*, *"let people use other uploaded fonts and font management in looks settings"*, *"there should be no difference between added in server or app, both should be synced seamlessly upon connection"*. The server half is Tippani ADR-0969 (family, style, weight and a checksum on the existing uploaded fonts; `GET /fonts`, `POST /fonts`, `GET /fonts/{id}/file`, `DELETE /fonts/{id}`; feature `fonts`). **Superseded by [ADR-0101](ADR-0101-The-App-Has-No-Reader-Of-Its-Own-And-KOReader-Reads.md): the reader was removed.**

**What was decided.**

1. **Three faces come with the app**: Libron (Nico Verbruggen, tuned for e-readers), Atkinson Hyperlegible (Braille Institute) and Literata (TypeTogether), regular, bold and both italics, SIL Open Font Licence (`assets/reader/fonts/LICENSE.md`). One set of TTF files serves both halves: the book page asks the loopback server for them (`/fonts/…`, `@font-face` rules the engine adds) and Flutter registers them in `pubspec.yaml`, so each name can be printed in its own face on the app's screens.
2. **The reader's own fonts are the server's list.** `FontLibrary` reads `GET /fonts` when the reader opens and when the Fonts screen does, fetches each file it lacks into the app's folder, removes a file the server no longer lists, and keeps an index so the list is there with no connection. It registers each family with Flutter as `user:<family>` and offers the files to the page at `/ufont/<id>.<ext>`. A font added on the web is on the phone at the next refresh, and a font added on the phone is uploaded and appears on the web.
3. **The font list prints each name in its face** and names the book's own font ("Book's own · Garamond") from the page's computed style, read only while the reader's own choice is not painted over it. A reader's font is chosen as `f:<family>`; an unknown key falls back to the book's own.
4. **Settings > Fonts** lists the built-in faces and the reader's own, adds one through the file picker (ttf, otf, woff, woff2; the server checks the file and guesses family, style and weight from the name) and removes one after a confirmation.

**Rejected.** Fonts kept on the phone only: they would not be on the web or another phone. Flutter's `google_fonts` package: a network fetch of a font the app can carry, and a dependency for nothing the owner asked.

**Not verified.** No real phone has drawn a font in the WebView; the page test uses a desktop Chromium. woff and woff2 files are for the book page only: Flutter reads ttf and otf, so on the app's own screens such a family is named in the default face.
