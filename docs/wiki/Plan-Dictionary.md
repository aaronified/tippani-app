# Plan: a dictionary in the reader, and saved words

**Status:** plan only, nothing built. Written 11 December 2026 from the owner's ask: *"add a dictionary (English inbuilt, and for other dictionaries, use Wiktionary and if the user wants to download, then the fluenough repo's decks-live branch). Users can save words they like in some place, with the Wiktionary details and languages (model it after the Lexodle saved words page)."*

## What exists to build on

| Source | What it holds | Checked |
|---|---|---|
| `aaronified/fluenough`, branch `decks-live`, `dictionaries/<lang>/` | One pack per language, about 70 languages, CC BY-SA 4.0, Wiktionary through kaikki.org. German is 17 MB: `manifest.json`, entry shards `e0000.jsonl.gz` (1000 entries each), a search index `i*.tsv.gz` (key to entry numbers), an English-gloss index `g*.tsv.gz`, `NOTICE.md`, `LICENSE.txt`. Each shard has a sha256 in the manifest. | read at `cb72c2f` |
| the same branch | **No English pack.** English is the one language that is missing. | listing |
| `aaronified/lexodle`, `app/lib/saved_words.dart`, `words_page.dart`, `word_info.dart` | A saved word is language, word, day saved, the player's note and a copy of its Wiktionary entry kept so it opens offline; the key is language plus word. | read |
| kaikki.org English dump | 3.4 GB of JSON lines; too big to ship whole. | `Content-Length` |

## Decisions proposed

1. **English is bundled, trimmed.** Same pack format as the others, built from the kaikki English dump and cut to the words a book is likely to hold (headwords with a sense, no obscure inflections as their own entries; inflected forms resolve through the index). Target under 25 MB in the APK. The builder is a tool in fluenough (its dictionary tools are not on `decks-live`; the pack is published there like the others), so the app has one reader for every language.
2. **Every other language is a download, on demand.** The first lookup in another language shows the Wiktionary page content live when online (the entry fetched from the Wiktionary REST API) and offers "Download the French dictionary (N MB)". The download fetches `manifest.json` then its shards from `raw.githubusercontent.com/aaronified/fluenough/decks-live/dictionaries/<lang>/`, checks each sha256 against the manifest, and keeps them in app storage. Deleted from Downloads like any file.
3. **The book's language picks the dictionary.** The EPUB's `dc:language`, else the last choice; the lookup sheet has a language chip to change it.
4. **The lookup sits in the selection bar** as a "Define" action beside Note, Copy, Share and Search; the sheet shows headword, part of speech, IPA, senses with examples, etymology and the Wiktionary credit with a link (CC BY-SA needs it).
5. **Saved words are their own place** under Library, modelled on Lexodle's page: the list grouped by language, a note per word, the day saved, the entry kept with the word so it opens offline, and the book it came from. A star on the lookup sheet saves it.
6. **Synced like everything else.** *Open question for the owner:* saved words need a server table (`saved_words`: user, language, word, note, entry JSON, work id, created) and an API revision, the same shape as fonts; until then they would live on the phone only, which breaks the rule that there is no difference between added on the server or the phone. Recommended: build the server half with the app half.

## Order of work

1. Pack reader in Dart (manifest, shard, index lookup, gloss index) with a fixture pack in the tests.
2. English pack builder and the pack itself, in fluenough.
3. Lookup sheet and the Define action in the reader.
4. Download manager and the live Wiktionary fallback.
5. Saved words screen, then the server table and web page.

## Risks

* English trimming is a judgement; a word missing from the bundle falls back to live Wiktionary when online.
* Licence: the packs are CC BY-SA 4.0, a separate work from the app (GPL-3.0); credit and link shown with every entry, as the pack's `NOTICE.md` asks.
* The pack format is `format: 1`, `min_app` 0.14.0 (fluenough's number); the reader must check `format` and refuse a newer one.

## What Kobalt does (read from its `doc/reader/dictionaries.md`, 11 December 2026)

Kobalt is `nicoverbruggen/kobalt`, an EPUB reader (MIT, Blaze/CREngine renderer) by the author of Libron. Its dictionary behaviour, worth matching where it fits a phone reader:

* Hold a word about 500 ms to look it up; the definition sheet opens on the half of the screen away from the word.
* Hold a word inside a definition to look that up in the same sheet, with Back to return.
* A pencil beside the looked-up word edits the word or phrase; a magnifier closes the sheet and searches the book for it.
* A language button in the header switches dictionary; the list overlays the definition without reflowing it.
* **My Words** saves lookups that have a definition, optionally automatically, and shows them in the reading typeface.
* Dictionaries are installed and removed from one list under Settings, downloads run in the background and can be cancelled.
