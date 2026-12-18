<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/img/wordmark-dark.png">
    <img src="docs/img/wordmark-light.png" width="402" alt="tippani · টিপ্পনী — ṭippaṇī · टिप्पणी, a note in the margin">
  </picture>
</p>

<p align="center">
  Tippani for Android: your book highlights, film lines and favourite quotes on your phone.<br>
  It works on its own, and it pairs with your own Tippani server when you have one.
</p>

<p align="center">
  <a href="https://github.com/aaronified/tippani-app/releases/latest"><img alt="Release" src="https://img.shields.io/github/v/release/aaronified/tippani-app?filter=app-v*&sort=semver&color=blue"></a>
  <a href="https://github.com/aaronified/tippani-app/releases"><img alt="Downloads" src="https://img.shields.io/github/downloads/aaronified/tippani-app/total?color=2e8b57&label=downloads"></a>
  <a href="https://github.com/aaronified/tippani-app/actions/workflows/ci.yml"><img alt="Build" src="https://img.shields.io/github/actions/workflow/status/aaronified/tippani-app/ci.yml?branch=main&label=build"></a>
  <img alt="Platform" src="https://img.shields.io/badge/platform-Android-3DDC84?logo=android&logoColor=white">
  <img alt="Flutter" src="https://img.shields.io/badge/Flutter-02569B?logo=flutter&logoColor=white">
  <a href="LICENSE"><img alt="License" src="https://img.shields.io/github/license/aaronified/tippani-app?color=blue&cacheSeconds=86400"></a>
</p>

<p align="center">
  <a href="https://github.com/aaronified/tippani-app/releases/latest"><strong>Download the app</strong></a> ·
  <a href="https://github.com/aaronified/tippani">The Tippani server</a> ·
  <a href="CHANGELOG.md">What's new</a> ·
  <a href="docs/wiki/Home.md">Wiki</a>
</p>

---

## What it does

- **Quotes without a server.** Books, films, shows and games, with quotes, speakers, chapters, tags and colours, kept in a database on the phone.
  Import a Kindle `My Clippings` file or a Markdown export; export as Markdown.
- **Find and organise.** One search box for works, quotes and notes. Filter and group the Library by form, state, era, rating, author, series and more; sort by series order; eras follow your library
  (centuries joined or split to decades as the counts ask, [ADR-0110](docs/wiki/ADR-0110-Eras-Follow-The-Library-Centuries-Joined-Up-To-Four-Eras-And-Split-To-Decades.md))
  ([ADR-0090](docs/wiki/ADR-0090-Each-Filter-Button-Opens-Its-Own-Dropdown-And-Works-Can-Be-Stacked-By-More.md)); Checks finds duplicates and suggests
  series.
- **Read books in the app.** A downloaded EPUB opens in the built-in reader; a highlight becomes a quote. Other formats open but are untested
  ([ADR-0089](docs/wiki/ADR-0089-The-App-Has-Its-Own-Ebook-Reader-And-A-Highlight-Is-A-Quote.md); what is missing is on
  [Plan: reader](https://github.com/aaronified/tippani-app/wiki/Plan-Reader)).
- **Listen to audiobooks.** Through a Tippani server that holds an Audiobookshelf library: chapters, sleep timer, bookmarks transcribed on the phone,
  offline downloads, a widget and Android Auto, whose two buttons and seek bar you choose
  ([ADR-0109](docs/wiki/ADR-0109-The-Android-Auto-Buttons-And-Seek-Bar-Are-The-Readers-Choice.md)).
- **Everything offline.** Every cover and each work's details are kept on the phone at the next sync, unless you switch it off
  ([ADR-0111](docs/wiki/ADR-0111-Every-Cover-And-Detail-Is-Kept-On-The-Phone-Unless-The-Reader-Turns-It-Off.md)).
- **Share and remember.** Share a picture of a quote; Daily Quiz, statistics, anthologies and boards.
- **English or Bengali, Material You colours.**

With a [Tippani server](https://github.com/aaronified/tippani) the library, tags and people sync both ways and a connected Grimmory's book files can be
downloaded. The server is optional ([ADR-0003](docs/wiki/ADR-0003-The-App-Works-On-Its-Own.md)).

<p align="center">
  <img src="docs/screenshots/hero.jpg" alt="An Android phone lying on a desk, showing the Tippani Library: a work per card with its cover, its quotes count and where you are" width="720">
</p>

## Screenshots

<table>
  <tr>
    <td align="center"><img src="docs/screenshots/library.gif" alt="The Library scrolling, the books and then the films: a cover or poster, title, creator and year, quotes count and status for each work" width="230"></td>
    <td align="center"><img src="docs/screenshots/listen.gif" alt="The audiobook player: cover, chapter, the progress bar moving, and the jump, play and chapter controls" width="230"></td>
    <td align="center"><img src="docs/screenshots/quotes.gif" alt="A work's page, then its quotes: every highlight of A Tale of Two Cities, scrolling" width="230"></td>
  </tr>
</table>

Made from the real screens: `TIPPANI_SCREENSHOTS=1 flutter test test/screenshots_test.dart` writes the frames from a seeded library of
public-domain works, and [`tools/readme_media`](tools/readme_media/make.mjs) dresses them in a phone with
[appscreen](https://github.com/yuzu-hub/appscreen) and joins them into GIFs (no cover pictures are seeded, so a work wears the app's lettered tile).

## Install

1. Open the [latest release](https://github.com/aaronified/tippani-app/releases/latest) on your phone and download `tippani-app-vX.Y.Z.apk`.
2. Open the file and allow your browser to install apps if Android asks.
3. After that the app checks for a newer version when it opens and offers the download itself.

Releases are tagged `app-vX.Y.Z` and cut by a workflow ([Releasing](docs/wiki/Releasing.md)). Every change is listed in the [changelog](CHANGELOG.md).

## Build it

```sh
flutter pub get && flutter run
flutter analyze && flutter test
```

More in [Developing](https://github.com/aaronified/tippani-app/wiki/Developing).

## Sister projects

Tippani is three repositories.

| Repository | What it is |
| --- | --- |
| [tippani](https://github.com/aaronified/tippani) | The server: one Go binary with the web app inside, for your library, search, quizzes and backups. |
| [tippani-app](https://github.com/aaronified/tippani-app) | This repository: the Android app, on its own or paired with the server. |
| [tippani.koreader](https://github.com/aaronified/tippani.koreader) | The KOReader plugin (alpha): syncs a book's place and notes with the server, calmer continuous scrolling, an OPDS catalogue entry and notes into PDFs. |

## Documentation

All of it is in the [wiki](https://github.com/aaronified/tippani-app/wiki/Home):

- [Plan](https://github.com/aaronified/tippani-app/wiki/Plan): what the app does, what it reuses, what is undecided.
- [Plan: listen](https://github.com/aaronified/tippani-app/wiki/Plan-Listen): Audiobookshelf, Grimmory, Jellyfin, bookmarks by voice and the reader's research.
- [Plan: reader](https://github.com/aaronified/tippani-app/wiki/Plan-Reader): what the reader has now and the ranked gaps (proposed, not scheduled).
- [Plan: connected services](https://github.com/aaronified/tippani-app/wiki/Plan-Integrations): Letterboxd, StoryGraph, Steam (planned).
- [Decisions](https://github.com/aaronified/tippani-app/wiki/ADR-Index): every decision with its reason.
- [Developing](https://github.com/aaronified/tippani-app/wiki/Developing) and [Releasing](https://github.com/aaronified/tippani-app/wiki/Releasing): building, testing, the file map, cutting a release.

Android only ([ADR-0001](docs/wiki/ADR-0001-Android-Only.md)); text recognition uses Tesseract, not ML Kit. Server work the app needs is filed on
[Tippani](https://github.com/aaronified/tippani/issues).

## Acknowledgements

- **[Tabler Icons](https://tabler.io/icons)** by Paweł Kuna (MIT): every icon in the app. The licence is in
  [assets/fonts/tabler/LICENSE](assets/fonts/tabler/LICENSE), and the app lists it under Settings, in the version line at the bottom.
  `assets/fonts/tabler/*.ttf` hold only the icons the app draws.
- The marks beside links to IMDb, TMDB, Letterboxd, IGDB, Wikipedia, Fandom, Wikidata, Wikimedia, Open Library and Google Books are from [Simple Icons](https://simpleicons.org) (CC0-1.0). The Amazon mark is the letterform from [Font Awesome Free 6.7.2](https://fontawesome.com) by @fontawesome, [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/), modified: the smile was removed.
- Inter, Source Serif 4, Newsreader and the other faces are under the SIL Open Font Licence, with their licences beside them.
- The covers, posters and the photograph in this page's pictures are in the public domain or under CC0, from Wikimedia Commons: each is listed in [docs/screenshots/CREDITS.md](docs/screenshots/CREDITS.md).
- [Tesseract](https://github.com/tesseract-ocr/tesseract) (Apache-2.0) for text recognition.
- [sherpa-onnx](https://github.com/k2-fsa/sherpa-onnx) (Apache-2.0, with the MIT onnxruntime inside it) runs Tippani's own speech model, [OpenAI Whisper](https://github.com/openai/whisper) (MIT; its Hugging Face card says Apache-2.0), with the [Silero VAD](https://github.com/snakers4/silero-vad) voice detector (MIT). The model is downloaded from your Tippani server, not shipped in the app. The licence texts are in [assets/licences](assets/licences) and in Settings.

## Licence

[GPL-3.0](LICENSE). Tippani itself is MIT.
