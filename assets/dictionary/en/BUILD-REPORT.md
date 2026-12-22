# Build report: English dictionary, version 2026-10-30

Format 1, licence CC BY-SA 4.0, `min_app` 0.21.0, reviewed: not yet. Written by `tools/build_english_dictionary.py build`.

## Sources

* Wiktionary through kaikki.org: `https://kaikki.org/dictionary/English/kaikki.org-dictionary-English.jsonl` (dump of 2026-10-30). 1499161 lines read; 769411 became an entry after the filters; skipped: {'no sense left (form-of, obsolete, rare, archaic or misspelling only)': 728879, 'part of speech not kept': 871}.
* A word-frequency list (OpenSubtitles, `hermitdave/FrequencyWords` en_50k) ranked the entries when the size budget forced a cut. It is not in the pack.

## Counts

* Entries kept: 121130 of 769411 (15.7%), chosen by the score in the script (a word on the frequency list first, then fuller entries) until the pack fitted 21.0 MB.
* Forms rows: 208192; tag sets: 364; search keys: 246989; gloss words: 76757.
* Shards: 122 entry, 7 index, 2 gloss.

## Size

* Pack: 20872326 bytes (20.87 MB) estimated at build; `du -sb` of the directory is the figure to quote.
* By part (bytes): {'entries': 17878113, 'index': 1449156, 'gloss': 1507462, 'manifest.json': 33595, 'NOTICE.md and LICENSE.txt': 1722}

## Coverage (entries with the field)

| Field | Entries | Share |
|---|---|---|
| `ipa` | 69261 | 57.2% |
| `fm` | 101244 | 83.6% |
| `ex` | 68815 | 56.8% |
| `ety` | 104769 | 86.5% |
| `rel` | 36270 | 29.9% |
