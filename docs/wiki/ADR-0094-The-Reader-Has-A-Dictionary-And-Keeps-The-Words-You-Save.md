# ADR-0094: The reader has a dictionary and keeps the words you save

Source of truth: this wiki page.

- **Area:** [Later decisions, in the order they were made](ADR-Index.md#later-decisions)
- **Status:** Accepted; the lookup, the downloads and the saved-words list are built. English is bundled once its pack lands (see Not verified), and saved words sync through the server's `/saved-words` API (Tippani ADR-0970, API revision 27). The owner, 11 December 2026: *"add a dictionary (English inbuilt, and for other dictionaries, use wiktionary and if user wants to download, then the fluenough repo's decks-live branch). Users can save words they like in some place, with the wiktionary details and languages (model it after the lexodle saved words page)."*

**What was decided.**

1. **One reader for every pack** (`lib/dictionary/pack.dart`): the fluenough format 1 (`manifest.json`, `eNNNN.jsonl.gz` entry shards, `iNNNN.tsv.gz` search index). A word is found by its search key (lower case, Latin marks removed), headwords first and then words it is an inflected form of ("ging" finds "gehen"). The same code reads the bundled English pack from the app's assets and a downloaded one from the app's folder.
2. **The book's language picks the dictionary.** The reader selects a word and presses **Define**; the sheet looks it up in the book's language, English when the book names none. With no pack for that language the sheet asks Wiktionary's REST definition API while the phone is online and offers "Download the <language> dictionary (N MB)".
3. **Downloads come from `aaronified/fluenough`, branch `decks-live`** (`dictionaries/index.json` lists the languages and each file's sha256). They run through `Transfers` and `withRespite` like every other download (ADR-0092): in the background, resumed per file, retried while the connection is away, failed only after ten minutes with no bytes. A file whose checksum does not match is refused and nothing is marked ready. Settings > Dictionaries lists, downloads and removes them.
4. **The sheet** shows the headword, part of speech, IPA, numbered senses with examples and synonyms, the etymology and the Wiktionary credit (CC BY-SA) as a link. A word inside a meaning is a tap: it is looked up in the same sheet and Back returns to the last one. A language chip opens Dictionaries; the search icon closes the sheet and searches the book for the word.
5. **A star keeps the word** with the entry it was looking at (so it reads offline with no pack), the language, the day, the book it came from and a note of the reader's own. The key is language plus word, so one word in two languages is two saved words. Settings > Saved words lists them by language, edits the note and removes one after a confirmation. The list is a file on the phone and is pushed to the server's `/saved-words` API when the server has it (`ServerSavedWords`), so a word saved on the phone is on the web and the reverse.

**Rejected.** Shipping every language in the APK: German alone is 17 MB. Wiktionary alone: no definition offline, and a rate limit that a reading session meets. A bundled dictionary in a format of its own: a second reader for the same data.

**Not verified.** No real phone has opened the sheet. The English pack is built by a separate change and bundled when it lands; until then English falls back to Wiktionary live. The saved-words sync is tested against a stand-in server only; the server change (tippani PR 138) is not yet released.
