# English dictionary pack

Source of truth: this page. **Built, not used by the app yet.** The pack is data in `assets/dictionary/en/`; the app's reader of it (for the
reader's dictionary look-up, see [Plan: listen](Plan-Listen.md)) is written separately, and `pubspec.yaml` does not list the folder as an asset
until it is.

## What it is

A compact English-to-English dictionary taken from the English Wiktionary, in the same pack format as the other language packs of the
Fluenough project (format 1: sharded entries, a search index, a gloss index and a `manifest.json` that carries a sha256 for every file).

| | |
|---|---|
| Entries | 121,130 (15.7% of the 769,411 usable English entries; one entry per word, part of speech and etymology) |
| Size on disk | 20.87 MB gzipped in 135 files (entries 17.9 MB, search index 1.4 MB, gloss index 1.5 MB, manifest 34 KB); budget 22 MB |
| Search keys | 246,989 (headwords and forms), 208,192 inflected or variant forms, 364 tag sets, 76,757 gloss words |
| Source | Wiktionary through [kaikki.org](https://kaikki.org/dictionary/English/kaikki.org-dictionary-English.jsonl), dump of 2026-10-30 |
| Licence | CC BY-SA 4.0, credited in the pack's `NOTICE.md`; the app's GPL-3.0 is unaffected |

An entry has the headword `h`, part of speech `p` (`noun`, `verb`, `adj`, `adv`, `prep`, `conj`, `pron`, `intj`, `det`, `num`, `phrase`,
`propn` and a few more), the pronunciation `ipa`, up to six senses `s` (each with a short gloss `g`, labels `t`, up to two examples `ex` and
synonyms `syn`), inflected forms `fm`, a trimmed etymology `ety` (300 characters at most) and related words `rel`. English has no `g`
(gender) or `ph` field.

Looking up a word: lower-case it, strip accents, find the line in the `i*.tsv.gz` shard whose first key range holds it
(`manifest.json` `index[].first`), and read its two columns: entries whose headword it is, then entries that list it as a form. So "ran" finds
`run` (verb) through the second column, and `colour` finds `color` too. The entry number picks the shard (`number / 1000`) and the line in it.
The `g*.tsv.gz` files go the other way, from a word used in a definition to the entries that use it.

## How it was chosen

Everything is done by `tools/build_english_dictionary.py` (standard library only); no entry is written or edited by hand.

1. **Convert.** The dump is streamed once and never stored: only English records are read (1,499,161 lines). A record becomes an entry unless
   it has no sense left after dropping senses tagged obsolete, archaic, rare, misspelling, nonstandard or dialectal and senses that only point
   to another word ("plural of", "alternative form of"); those resolve through the forms index instead (728,879 records fell out here). Symbols,
   characters and punctuation are not kept. Glosses are cut to 170 characters, examples to 150 (a quotation is used only when a sense has no
   plain example), and Wiktionary's "Etymology tree" block of ancestor words is stripped from the etymology.
2. **Choose.** The whole set came to about 65 MB, so entries are ranked and the list is cut to fit. A word on the OpenSubtitles frequency list
   (`hermitdave/FrequencyWords`, top 50,000) comes first, in order of frequency; after those, fuller entries (more senses, examples, a
   pronunciation) come before bare ones; multi-word entries and proper nouns that are not on the list rank last, and a proper noun below rank 30,000
   is dropped. The frequency list is a ranking signal only and none of it is in the pack. The build rebuilds the pack with a count scaled
   to the budget until it fits (21 MB target, 22 MB limit).
3. **Write.** Entries are sorted by search key (lower-case, accents removed) with a lower-case word before a capitalised one and a proper noun last, so
   "water" opens on the liquid. Shards hold 1,000 entries, index shards 40,000 keys, and every file carries its sha256 in the manifest. Gzip is
   written with a zero timestamp, so the same input gives the same bytes.

## Check it

```bash
python3 tools/check_dictionary_pack.py assets/dictionary/en
```

It verifies the byte size and sha256 of every file against the manifest, that no stray shard is present, that the counts agree, and that
twenty sample words resolve to the right entry (water, love, serendipity, quickly, between, the; ran, running, went, dogs, children, mice, geese,
wrote, knew, happiest, better, was, colour; Café). It needs no network and no data outside the pack, so it is safe in CI. This is a spot check of the
files and the index. It does not read the meanings, which nobody has reviewed (`reviewed: false` in the manifest).

## Rebuild it

The dump is 3.4 GB: stream it, and keep the data in its own scratch directory, away from the repository.

```bash
mkdir -p /tmp/endict-data && cd /tmp/endict-data
curl -sSL -o en_50k.txt https://raw.githubusercontent.com/hermitdave/FrequencyWords/master/content/2018/en/en_50k.txt
cd /path/to/tippani-app
curl -sSL https://kaikki.org/dictionary/English/kaikki.org-dictionary-English.jsonl \
  | python3 -I tools/build_english_dictionary.py convert --work /tmp/endict-data/work --freq /tmp/endict-data/en_50k.txt
python3 -I tools/build_english_dictionary.py build --work /tmp/endict-data/work --out assets/dictionary/en --budget-mb 21
python3 tools/check_dictionary_pack.py assets/dictionary/en
```

Convert took about three minutes here (the download is the cost); build took a few minutes. `--entries N` keeps exactly N entries instead of fitting
the budget. A new dump changes the entries, so the manifest's `version` (`--dump-date`) and `BUILD-REPORT.md`, which the build rewrites, change with it.

## Limits

- Wiktionary is the only source. Pronunciation is the first IPA Wiktionary lists (General American or Received Pronunciation, whichever comes
  first), not generated; 57% of entries have one.
- Nested senses lose their parent's wording except when the child gloss is short or a continuation, so a few glosses read without their context.
- An entry whose only sense is a regional spelling note ("Commonwealth standard spelling of color") can survive; Wiktionary does not always tag
  these as alternative forms.
- Nothing has been read for correctness, and the app has not loaded the pack; the check above says the files are intact, not that the app can use them.

Back to the [plan](Plan.md).
