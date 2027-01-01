# ADR-0135: A word not found says where else to look, and its script can say its language

Source of truth: this wiki page.

- **Area:** [Later decisions, in the order they were made](ADR-Index.md#later-decisions)
- **Status:** Accepted and built. **Not verified on a phone.** Comes from the screenshot review in issue #334. Adds to
  [ADR-0094](ADR-0094-The-Reader-Has-A-Dictionary-And-Keeps-The-Words-You-Save.md) and
  [ADR-0097](ADR-0097-The-Lookup-Sheet-Has-Wikipedia-And-Fandom-Beside-The-Dictionary.md).

**What was decided.**

1. **A missing word names the language searched and offers what the app has:** each other dictionary on the phone (English is always
   one), looked up in the same sheet with Back to return; the Wikipedia tab when the phone is paired; and Settings > Dictionaries. The
   download card stays where the language has one to download.
2. **A word's script can say its language.** Where a quote and its book name no language, or name one written in Latin letters, a word
   wholly in a script only one of the app's languages uses (Bengali, Greek, Hebrew, Tamil and so on) is looked up and kept as that
   language (`wordLanguage`, `lib/text/language_names.dart`). Devanagari, Arabic and Cyrillic are shared by several languages and decide
   nothing.
3. **Saved words are headed by the language's name**, and filed by the same rule, so a word kept earlier as English in another script
   stands under its own language. Nothing stored is rewritten.

**Why.** A quote with no language is looked up as English, so পথ was searched in the English dictionary and kept among the English words.
"No entry for this word." left the reader with nothing to press.

**Rejected.** Spelling suggestions and a web search: the app has no source for either. Guessing a language for a shared script: a
reader's Marathi word would be called Hindi.

**Consequences.** A word saved before this under `en` keeps that language on the server and on the web, which list it where they did.
