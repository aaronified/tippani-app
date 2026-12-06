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

- **Keep quotes without a server.** Add books, films, shows and games, and save quotes with the speaker, chapter, tags and colour. Everything is in a
  database on the phone. Import a Kindle `My Clippings` file or a Markdown export, and export your library as Markdown.
- **See who said it.** Each quote shows round portraits for its author, speaker, character and the actor behind the character. Press one to open that
  person's or character's page.
- **Share a picture of a quote.** The same picture the server makes: the quote, who said it, the signature, and the backdrop. Share it, save it, or copy it.
- **Find a quote fast.** One search box finds works, quotes and notes, forgives a typo, and offers the people and tags your words name. Filter by tag,
  person or colour, sort and group works, and select many quotes at once.
- **Listen to audiobooks.** With a Tippani server that holds an Audiobookshelf library, play it in the app with chapters, a sleep timer, bookmarks that
  are transcribed on the phone, a home-screen widget and Android Auto. Download a book to listen offline; its poster and details come with it, and
  tapping it in Downloads opens the player, paused. The mini player takes its colours from the poster.
- **Remember them.** A Daily Quiz and Practice on Home, statistics with a calendar of what you saved and recalled, anthologies you can order, annotate and
  practise, and boards.
- **Keep the shelf.** Mark a book, film or game as reading, paused, abandoned or finished, with progress and each time you read it.
- **Read it in English or Bengali.** The words come from the same language files as the server, so a correction there reaches your phone.
- **Use Material You.** The app takes its colours from your wallpaper and has no theme of its own to configure.

### With a Tippani server

Pair the phone with a code from the server's Settings, then your library, tags, people and shelf stay in step both ways. It syncs by itself, never stops
for a conflict, and a delete on one side is checked before it reaches the other. With an admin account the app can also run the server: readers, backups,
sources, metadata, cover search and the people console. The server is optional ([ADR-0003](docs/wiki/ADR-0003-The-App-Works-On-Its-Own.md)).

## Install

1. Open the [latest release](https://github.com/aaronified/tippani-app/releases/latest) on your phone and download `tippani-app-vX.Y.Z.apk`.
2. Open the file and allow your browser to install apps if Android asks.
3. After that the app checks for a newer version when it opens and offers the download itself.

Releases are tagged `app-vX.Y.Z` and cut by a workflow ([Releasing](docs/wiki/Releasing.md)). Every change is listed in the [changelog](CHANGELOG.md).

## Build it

```sh
flutter pub get
flutter run            # a phone or emulator
flutter analyze && flutter test
```

[Developing](docs/wiki/Developing.md) covers the rest: the token system for the app's words, the test support, and previewing every screen without a
phone.

## Sister projects

Tippani is three repositories.

| Repository | What it is |
| --- | --- |
| [tippani](https://github.com/aaronified/tippani) | The server: one Go binary with the web app inside, for your library, search, quizzes and backups. |
| [tippani-app](https://github.com/aaronified/tippani-app) | This repository: the Android app, on its own or paired with the server. |
| [tippani.koreader](https://github.com/aaronified/tippani.koreader) | The KOReader plugin that syncs progress and notes and delivers books. Planned; the repository is private until the first version works. |

## About the project

- **Android only.** No `ios/` directory will ship ([ADR-0001](docs/wiki/ADR-0001-Android-Only.md)).
- **Flutter**, with the Dart kept platform-neutral.
- **Nothing proprietary.** Text recognition uses Tesseract (Apache-2.0), not Google's ML Kit.
- **Plan and decisions.** [docs/wiki/Plan.md](docs/wiki/Plan.md) says what the app does and why; each decision has its own page, listed in
  [ADR-Index.md](docs/wiki/ADR-Index.md).
- **Server work the app needs** is filed as issues on [Tippani](https://github.com/aaronified/tippani/issues); this repository's issues are the app's.

## Acknowledgements

- **[Tabler Icons](https://tabler.io/icons)** by Paweł Kuna (MIT): every icon in the app. The licence is in
  [assets/fonts/tabler/LICENSE](assets/fonts/tabler/LICENSE), and the app lists it under Settings, in the version line at the bottom.
  `assets/fonts/tabler/*.ttf` hold only the icons the app draws.
- The marks beside links to IMDb, TMDB, Letterboxd, IGDB, Wikipedia, Fandom, Wikidata, Wikimedia, Open Library and Google Books are from [Simple Icons](https://simpleicons.org) (CC0-1.0). The Amazon mark is the letterform from [Font Awesome Free 6.7.2](https://fontawesome.com) by @fontawesome, [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/), modified: the smile was removed.
- Inter, Source Serif 4, Newsreader and the other faces are under the SIL Open Font Licence, with their licences beside them.
- [Tesseract](https://github.com/tesseract-ocr/tesseract) (Apache-2.0) for text recognition.
- [sherpa-onnx](https://github.com/k2-fsa/sherpa-onnx) (Apache-2.0, with the MIT onnxruntime inside it) runs Tippani's own speech model, [OpenAI Whisper](https://github.com/openai/whisper) (MIT; its Hugging Face card says Apache-2.0), with the [Silero VAD](https://github.com/snakers4/silero-vad) voice detector (MIT). The model is downloaded from your Tippani server, not shipped in the app. The licence texts are in [assets/licences](assets/licences) and in Settings.

## Licence

[GPL-3.0](LICENSE). Tippani itself is MIT.
