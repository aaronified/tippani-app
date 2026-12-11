#!/usr/bin/env python3
"""Build the English dictionary pack (assets/dictionary/en/) from the kaikki.org Wiktionary extract.

Two stages, so the 3.4 GB dump is streamed once and never stored:

  1. convert: read the dump from standard input (or --input), turn each English record into a short
     entry and write them, with a ranking score, to WORK/kept.jsonl.gz.

         curl -sSL https://kaikki.org/dictionary/English/kaikki.org-dictionary-English.jsonl \\
           | python3 -I tools/build_english_dictionary.py convert --work /tmp/endict-data --freq /tmp/endict-data/en_50k.txt

  2. build: choose the entries that fit the size budget and write the pack.

         python3 -I tools/build_english_dictionary.py build --work /tmp/endict-data --out assets/dictionary/en

--freq is an optional word list, one "word count" per line, most frequent first (the OpenSubtitles list at
https://raw.githubusercontent.com/hermitdave/FrequencyWords/master/content/2018/en/en_50k.txt). It is a ranking signal
only: nothing from it is written into the pack.

Everything read from the dump is untrusted data: it is parsed as JSON and copied as text, never run. Standard
library only. See docs/wiki/Dictionary-Pack-English.md.
"""

from __future__ import annotations

import argparse
import gzip
import hashlib
import json
import re
import sys
import unicodedata
from pathlib import Path

DUMP_URL = "https://kaikki.org/dictionary/English/kaikki.org-dictionary-English.jsonl"
FORMAT = 1
SHARD = 1000
INDEX_SHARD = 40000
MAX_SENSES = 6
MAX_EXAMPLES = 2
MAX_GLOSS = 170
MAX_EXAMPLE = 150
MAX_ETY = 300
MAX_FORMS = 14
GLOSS_ROWS_PER_WORD = 25

POS = {
    "noun": "noun", "verb": "verb", "adj": "adj", "adv": "adv", "prep": "prep", "postp": "postp", "conj": "conj",
    "pron": "pron", "intj": "intj", "det": "det", "article": "det", "num": "num", "phrase": "phrase",
    "prep_phrase": "phrase", "proverb": "proverb", "particle": "particle", "contraction": "contraction",
    "name": "propn", "prefix": "prefix", "suffix": "suffix",
}
# A sense with one of these tags is dropped: it is not how the word is used today, or it only points elsewhere.
DROP_SENSE_TAGS = {
    "obsolete", "archaic", "rare", "misspelling", "form-of", "alt-of", "alternative", "nonstandard", "dialectal",
    "pronunciation-spelling", "eye-dialect", "error-lite", "abbreviation-of", "short-for", "clipping-of",
    "obsolete-form", "no-gloss",
}
SKIP_LABEL_TAGS = {"countable", "uncountable", "usually", "often", "sometimes", "broadly", "in-plural", "ambitransitive"}
DROP_FORM_TAGS = {
    "obsolete", "archaic", "rare", "dialectal", "nonstandard", "pronunciation-spelling", "misspelling", "table-tags",
    "inflection-template", "class", "abbreviation", "initialism", "clipping", "eye-dialect", "error-lite",
}
GLOSS_STOP = set(
    "a an the of or and to in on at by for with from as is are was were be been being it its this that these those "
    "not no one any some who whom which what when where while than then also such into onto over under about used "
    "use uses etc especially usually often something someone somebody person people thing things act state quality "
    "having having's very more most other another their they them his her him she he you your we our can may "
    "will would should could has have had do does did done make makes made way kind type sort form forms".split()
)
WORD = re.compile(r"[a-z]{3,}")


def fold(text: str) -> str:
    """The search key: lowercase, accents and other combining marks removed (manifest: search.strip_marks/lowercase)."""
    t = unicodedata.normalize("NFD", text.lower())
    return unicodedata.normalize("NFC", "".join(c for c in t if unicodedata.category(c) != "Mn")).strip()


def clip(text: str, limit: int) -> str:
    text = re.sub(r"\s+", " ", text).strip()
    if len(text) <= limit:
        return text
    cut = text[:limit]
    sp = cut.rfind(" ")
    if sp > limit * 0.6:
        cut = cut[:sp]
    return cut.rstrip(" ,;:-") + "…"


PROSE_START = re.compile(
    r"(From|Borrowed|Inherited|Derived|Clipping|Back-formation|Backformation|Blend|Compound|Coined|Univerbation|Uncertain|"
    r"Unknown|Probabl|Possibl|Perhaps|Ultimately|Apparently|Originally|Abbreviation|Shortening|Short for|Alteration|"
    r"Attested|Calque|Onomatopoe|Imitative|Reduplication|Initialism|Acronym|Contraction|Compare|Equivalent|Doublet|"
    r"Variant|Of (unknown|uncertain|obscure)|Learned|Semantic|Cognate|Related|Diminutive|Agent noun|Verbal noun|"
    r"Noun use|Ellipsis|Mixture|Fusion|Telescoping|Eye dialect|Likely|Earlier|Either|Formed|Named|Shortened|An? |The |"
    r"Used |In |By )"
)


TREE_LAST = re.compile(r"^English \S+( \S+){0,3}$")


def strip_tree(text: str) -> str:
    """Wiktionary's "Etymology tree" is a column of ancestor words printed above the prose; drop it."""
    at = text.find("Etymology tree")
    if at < 0:
        return text
    text = text[at:]  # an image caption can come before the tree; it goes too
    lines = text.split("\n")[1:]
    for i, line in enumerate(lines[:150]):
        # The tree ends on the word itself ("English alum") with prose after it; "English -ic" higher up is only a parent.
        if TREE_LAST.match(line.strip()) and i + 1 < len(lines):
            nxt = lines[i + 1].strip()
            if PROSE_START.match(nxt) or " + " in nxt:
                return "\n".join(lines[i + 1:])
    for i, line in enumerate(lines):
        line = line.strip()
        if PROSE_START.match(line) or ", " in line or " + " in line:
            return "\n".join(lines[i:])
    return ""


def trim_ety(text: str) -> str:
    text = strip_tree(text or "")
    text = re.sub(r"\s+", " ", text or "").strip()
    if len(text) <= MAX_ETY:
        return text
    cut = text[:MAX_ETY]
    stop = max(cut.rfind(". "), cut.rfind("; "))
    if stop > 80:
        return cut[: stop + 1].rstrip(";")
    sp = cut.rfind(" ")
    return cut[:sp].rstrip(" ,;:") + "…"


def pick_ipa(sounds: list) -> str:
    """First phonemic IPA in the entry (General American or Received Pronunciation, whichever Wiktionary lists first)."""
    first_narrow = ""
    for s in sounds or []:
        ipa = s.get("ipa") if isinstance(s, dict) else None
        if not isinstance(ipa, str) or not ipa:
            continue
        if ipa.startswith("/") and ipa.endswith("/") and len(ipa) > 2:
            return ipa[1:-1]
        if not first_narrow and ipa.startswith("[") and ipa.endswith("]"):
            first_narrow = ipa[1:-1]
    return first_narrow


def convert_senses(senses: list) -> list[dict]:
    out: list[dict] = []
    for s in senses or []:
        tags = set(s.get("tags") or [])
        if tags & DROP_SENSE_TAGS or s.get("form_of") or s.get("alt_of"):
            continue
        glosses = s.get("glosses") or []
        if not glosses:
            continue
        g = glosses[-1]
        if not isinstance(g, str) or not g.strip():
            continue
        # Nested senses: the child gloss is often meaningless alone ("A cat."), so keep the parent's head word.
        if len(glosses) > 1 and isinstance(glosses[0], str) and (len(g) < 40 or g.startswith(("...", "…")) or g[:1].islower()):
            g = clip(glosses[0], 60).rstrip(".") + ": " + g
        sense: dict = {"g": clip(g, MAX_GLOSS)}
        labels = [t for t in (s.get("tags") or []) + (s.get("topics") or []) if t not in SKIP_LABEL_TAGS]
        if labels:
            sense["t"] = labels[:4]
        exs = []
        quotes = []
        for e in s.get("examples") or []:
            text = e.get("text") if isinstance(e, dict) else None
            if not isinstance(text, str) or not text.strip():
                continue
            text = re.sub(r"\s+", " ", text).strip()
            if e.get("type") == "quotation":
                if len(text) <= 120:
                    quotes.append(text)
            elif len(text) <= MAX_EXAMPLE:
                exs.append(text)
        exs = (exs or quotes)[:MAX_EXAMPLES]
        if exs:
            sense["ex"] = [{"t": t, "s": "w"} for t in exs]
        syn = [x["word"] for x in (s.get("synonyms") or []) if isinstance(x, dict) and isinstance(x.get("word"), str)]
        if syn:
            sense["syn"] = syn[:4]
        out.append(sense)
        if len(out) == MAX_SENSES:
            break
    return out


def convert_forms(word: str, forms: list) -> list[tuple[str, tuple[str, ...]]]:
    out: list[tuple[str, tuple[str, ...]]] = []
    seen = set()
    for f in forms or []:
        form = f.get("form") if isinstance(f, dict) else None
        tags = f.get("tags") or []
        if not isinstance(form, str) or not form or form == word or form.startswith(("-", "no ")) or len(form) > 40:
            continue
        if set(tags) & DROP_FORM_TAGS:
            continue
        tagset = tuple(sorted(set(tags)))
        if (form, tagset) in seen:
            continue
        seen.add((form, tagset))
        out.append((form, tagset))
        if len(out) == MAX_FORMS:
            break
    return out


def load_freq(path: str | None) -> dict[str, int]:
    rank: dict[str, int] = {}
    if not path:
        return rank
    with open(path, encoding="utf-8") as fh:
        for i, line in enumerate(fh, 1):
            w = line.split(" ")[0].strip().lower()
            if w and w not in rank:
                rank[w] = i
    return rank


def score(entry: dict, rank: dict[str, int]) -> float:
    """Higher is kept first. A word on the frequency list outranks one that is not; ties go to the fuller entry."""
    h = entry["h"].lower()
    r = rank.get(h) or rank.get(fold(h))
    senses = entry["s"]
    s = 4.0 * len(senses) + 3.0 * sum(1 for x in senses if "ex" in x) + (2.0 if "ipa" in entry else 0.0)
    s += 1.0 if entry.get("fm") else 0.0
    s += 1.0 if entry.get("ety") else 0.0
    if " " in h:
        s -= 8.0
    if r:
        s += 1_000_000.0 - r
        if entry["p"] == "propn" and r > 30000:
            s -= 1_000_000.0  # a proper noun only counts when it is a common one
    elif entry["p"] == "propn":
        s -= 500.0
    return s


def convert(args: argparse.Namespace) -> int:
    work = Path(args.work)
    work.mkdir(parents=True, exist_ok=True)
    rank = load_freq(args.freq)
    src = open(args.input, "rb") if args.input else sys.stdin.buffer
    read = kept = 0
    reasons: dict[str, int] = {}

    def skip(why: str) -> None:
        reasons[why] = reasons.get(why, 0) + 1

    with gzip.open(work / "kept.jsonl.gz", "wt", encoding="utf-8", compresslevel=6) as out:
        for raw in src:
            read += 1
            try:
                d = json.loads(raw)
            except ValueError:
                skip("unparseable line")
                continue
            if d.get("lang_code") != "en":
                skip("not English")
                continue
            pos = POS.get(d.get("pos", ""))
            word = d.get("word")
            if not pos or not isinstance(word, str) or not word.strip():
                skip("part of speech not kept")
                continue
            senses = convert_senses(d.get("senses"))
            if not senses:
                skip("no sense left (form-of, obsolete, rare, archaic or misspelling only)")
                continue
            entry: dict = {"h": word, "p": pos}
            ipa = pick_ipa(d.get("sounds"))
            if ipa:
                entry["ipa"] = ipa
            entry["s"] = senses
            forms = convert_forms(word, d.get("forms"))
            if forms:
                entry["fm"] = forms  # [(form, tags)] for now; the build turns tags into a tagset index
            ety = trim_ety(d.get("etymology_text"))
            if ety:
                entry["ety"] = ety
            der = [x["word"] for x in (d.get("derived") or []) if isinstance(x, dict) and isinstance(x.get("word"), str)]
            der = [w for w in der if len(w) <= 30][:6]
            if der:
                entry["rel"] = {"der": der}
            sc = score(entry, rank)
            out.write(json.dumps([sc, entry], ensure_ascii=False, separators=(",", ":")) + "\n")
            kept += 1
    report = {"lines_read": read, "entries_kept": kept, "skipped": reasons}
    (work / "convert-report.json").write_text(json.dumps(report, indent=1), encoding="utf-8")
    print(json.dumps(report, indent=1))
    return 0


def sha256(path: Path) -> str:
    h = hashlib.sha256()
    with open(path, "rb") as fh:
        for chunk in iter(lambda: fh.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def write_gz(path: Path, text: str) -> None:
    # mtime=0 so a rebuild from the same data gives the same bytes.
    with open(path, "wb") as raw, gzip.GzipFile(filename="", mode="wb", fileobj=raw, compresslevel=9, mtime=0) as gz:
        gz.write(text.encode("utf-8"))


def sort_key(entry: dict) -> tuple:
    k = fold(entry["h"])
    # Same key: the lower-case common word before a capitalised one, a proper noun last, so "water" lands on the liquid.
    return (0 if k[:1].isascii() and k[:1].isalpha() else 1, k, entry["h"][:1].isupper(), entry["p"] == "propn")


def build(args: argparse.Namespace) -> int:
    work, out = Path(args.work), Path(args.out)
    budget = int(args.budget_mb * 1_000_000)
    scores: list[tuple[float, int]] = []
    with gzip.open(work / "kept.jsonl.gz", "rt", encoding="utf-8") as fh:
        for i, line in enumerate(fh):
            scores.append((json.loads(line)[0], i))
    total = len(scores)
    order = sorted(scores, key=lambda x: (-x[0], x[1]))

    def entries_for(n: int) -> list[dict]:
        chosen = {i for _, i in order[:n]}
        got: list[tuple[int, dict]] = []
        with gzip.open(work / "kept.jsonl.gz", "rt", encoding="utf-8") as fh:
            for i, line in enumerate(fh):
                if i in chosen:
                    got.append((i, json.loads(line)[1]))
        got.sort(key=lambda p: (sort_key(p[1]), p[0]))
        return [e for _, e in got]

    n = args.entries or total
    tries = 0
    while True:
        tries += 1
        entries = entries_for(n)
        manifest = write_pack(out, entries, args)
        size = manifest["_bytes"]
        print(f"{n} of {total} entries: {size} bytes", file=sys.stderr)
        if args.entries or size <= budget:
            break
        # Entries are about the same size, so scale the count and aim a little under the budget.
        n = int(n * budget / size * 0.985)
        if tries > 8:
            print("could not reach the budget", file=sys.stderr)
            return 1
    manifest.pop("_bytes")
    manifest["coverage"] = manifest.pop("_coverage")
    write_support_files(out, manifest, args, total, n, size)
    return 0


def write_pack(out: Path, entries: list[dict], args: argparse.Namespace) -> dict:
    if out.exists():
        for p in out.iterdir():
            if p.is_file() and re.match(r"^[eig]\d{4}\.(jsonl|tsv)\.gz$", p.name):
                p.unlink()
    out.mkdir(parents=True, exist_ok=True)

    tagsets: dict[tuple[str, ...], int] = {}
    head_idx: dict[str, list[int]] = {}
    form_idx: dict[str, list[int]] = {}
    gloss_rows: dict[str, list[tuple[float, int]]] = {}
    coverage = {"ipa": 0, "fm": 0, "ex": 0, "ety": 0, "rel": 0}
    forms_total = 0
    lines: list[str] = []
    for n, e in enumerate(entries):
        if "fm" in e:
            fm = []
            for form, tags in e["fm"]:
                ti = tagsets.setdefault(tuple(tags), len(tagsets))
                fm.append([form, ti])
                form_idx.setdefault(fold(form), []).append(n)
            e["fm"] = fm
            forms_total += len(fm)
            coverage["fm"] += 1
        coverage["ipa"] += "ipa" in e
        coverage["ety"] += "ety" in e
        coverage["rel"] += "rel" in e
        coverage["ex"] += any("ex" in s for s in e["s"])
        head_idx.setdefault(fold(e["h"]), []).append(n)
        # Reverse look-up: a word that is most of a short first definition is the best way in to that entry.
        first = {w for w in WORD.findall(e["s"][0]["g"].lower()) if w not in GLOSS_STOP}
        words = set(first)
        for s in e["s"][1:3]:
            words.update(w for w in WORD.findall(s["g"].lower()) if w not in GLOSS_STOP)
        for w in words:
            gloss_rows.setdefault(w, []).append((len(first) if w in first else 20 + len(words), n))
        lines.append(json.dumps(e, ensure_ascii=False, separators=(",", ":")))

    files: dict[str, int] = {}
    ent_meta = []
    for start in range(0, len(lines), SHARD):
        name = f"e{start // SHARD:04d}.jsonl.gz"
        write_gz(out / name, "\n".join(lines[start:start + SHARD]) + "\n")
        ent_meta.append({"f": name, "n": start, "count": len(lines[start:start + SHARD]), "first": entries[start]["h"]})
    # Search keys: headword matches, then matches through an inflected or variant form.
    keys = sorted(set(head_idx) | set(form_idx))
    idx_meta = []
    for part, start in enumerate(range(0, len(keys), INDEX_SHARD)):
        chunk = keys[start:start + INDEX_SHARD]
        rows = []
        for k in chunk:
            h = ",".join(map(str, sorted(set(head_idx.get(k, [])))))
            f = ",".join(map(str, sorted(set(form_idx.get(k, [])))))
            rows.append(f"{k}\t{h}\t{f}")
        name = f"i{part:04d}.tsv.gz"
        write_gz(out / name, "\n".join(rows) + "\n")
        idx_meta.append({"f": name, "first": chunk[0], "keys": len(chunk)})
    gkeys = []
    for w in sorted(gloss_rows):
        rows_w = gloss_rows[w]
        if len(rows_w) > 3000:
            continue  # too common to be a useful way in
        rows_w.sort()
        gkeys.append((w, ",".join(str(n) for _, n in rows_w[:GLOSS_ROWS_PER_WORD])))
    gl_meta = []
    for part, start in enumerate(range(0, len(gkeys), INDEX_SHARD)):
        chunk = gkeys[start:start + INDEX_SHARD]
        name = f"g{part:04d}.tsv.gz"
        write_gz(out / name, "\n".join(f"{w}\t{v}" for w, v in chunk) + "\n")
        gl_meta.append({"f": name, "first": chunk[0][0], "keys": len(chunk)})
    for meta in ent_meta + idx_meta + gl_meta:
        p = out / meta["f"]
        meta["bytes"] = p.stat().st_size
        meta["sha256"] = sha256(p)

    jump = []
    seen = set()
    for n, e in enumerate(entries):
        k = fold(e["h"])
        letter = k[0] if k[:1].isascii() and k[:1].isalpha() else "#"
        if letter not in seen:
            seen.add(letter)
            jump.append({"l": letter, "n": n})
    tagset_list = [list(t) for t, _ in sorted(tagsets.items(), key=lambda kv: kv[1])]
    manifest = {
        "format": FORMAT, "language": "en", "name": "English", "version": args.dump_date, "state": "complete",
        "reviewed": False, "licence": "CC BY-SA 4.0", "licence_url": "https://creativecommons.org/licenses/by-sa/4.0/",
        "min_app": args.min_app,
        "sources": {"w": {
            "name": "Wiktionary", "via": "kaikki.org (wiktextract)", "licence": "CC BY-SA 4.0",
            "licence_url": "https://creativecommons.org/licenses/by-sa/4.0/", "url": DUMP_URL,
            "page_url": "https://en.wiktionary.org/wiki/{title}#English", "dump": args.dump_date, "adapted": True}},
        "field_sources": {"h": "w", "p": "w", "s": "w", "s.ex": "w", "fm": "w", "ety": "w", "rel": "w", "ipa": "w"},
        "search": {"strip_marks": True, "lowercase": True},
        "alphabet": list("abcdefghijklmnopqrstuvwxyz"),
        "jump": jump,
        "counts": {"entries": len(entries), "forms": forms_total, "index_keys": len(keys), "gloss_words": len(gkeys)},
        "tagsets": tagset_list,
        "entries": ent_meta, "index": idx_meta, "gloss": gl_meta,
    }
    text = json.dumps(manifest, ensure_ascii=False, separators=(",", ":"))
    (out / "manifest.json").write_text(text, encoding="utf-8")
    manifest["_coverage"] = coverage
    manifest["_bytes"] = sum(m["bytes"] for m in ent_meta + idx_meta + gl_meta) + len(text.encode()) + 4000
    return manifest


NOTICE = """# English dictionary pack: notice

This pack is published under **CC BY-SA 4.0** (https://creativecommons.org/licenses/by-sa/4.0/). It is a separate work
from the Tippani app's code, whose licence (GPL-3.0) is unaffected. Sharing it again, adapted or not, requires the same
licence and the credits below.

## Sources and credits

* **Wiktionary**, the English edition (https://en.wiktionary.org/), licensed CC BY-SA 4.0
  (https://creativecommons.org/licenses/by-sa/4.0/). Headwords, parts of speech, senses, examples, inflected forms,
  etymologies and related words are adapted from Wiktionary's pages as extracted by wiktextract and published by kaikki.org
  ({url}), dump of {dump}. The entries were shortened, filtered and re-arranged by
  `tools/build_english_dictionary.py` of the Tippani app repository; no entry was written or edited by hand. Each entry's page
  is `https://en.wiktionary.org/wiki/{{title}}#English` with the headword for `{{title}}`; the page history there lists its
  authors.
* **Word frequency** (https://github.com/hermitdave/FrequencyWords, derived from OpenSubtitles, CC BY-SA 4.0) was used only to
  decide which entries to keep when the pack had to fit its size budget. None of its text is in the pack.

Report an error in an entry's meaning to Wiktionary, where it is fixed at the source.
"""


def write_support_files(out: Path, manifest: dict, args: argparse.Namespace, total: int, n: int, size: int) -> None:
    (out / "NOTICE.md").write_text(NOTICE.format(url=DUMP_URL, dump=args.dump_date), encoding="utf-8")
    lic = args.licence_text
    if lic and Path(lic).is_file():
        (out / "LICENSE.txt").write_text(Path(lic).read_text(encoding="utf-8"), encoding="utf-8")
    else:
        (out / "LICENSE.txt").write_text(
            "The English dictionary pack is licensed under the\n"
            "Creative Commons Attribution-ShareAlike 4.0 International licence (CC BY-SA 4.0).\n\n"
            "Full legal code: https://creativecommons.org/licenses/by-sa/4.0/legalcode\n"
            "Summary:         https://creativecommons.org/licenses/by-sa/4.0/\n\n"
            "See NOTICE.md for the attribution each source requires.\n", encoding="utf-8")
    parts = {k: sum(f["bytes"] for f in manifest[k]) for k in ("entries", "index", "gloss")}
    parts["manifest.json"] = (out / "manifest.json").stat().st_size
    parts["NOTICE.md and LICENSE.txt"] = (out / "NOTICE.md").stat().st_size + (out / "LICENSE.txt").stat().st_size
    conv = {}
    if (Path(args.work) / "convert-report.json").is_file():
        conv = json.loads((Path(args.work) / "convert-report.json").read_text(encoding="utf-8"))
    cov = manifest["coverage"]
    rows = "\n".join(f"| `{k}` | {v} | {100 * v / n:.1f}% |" for k, v in cov.items())
    report = f"""# Build report: English dictionary, version {args.dump_date}

Format {FORMAT}, licence CC BY-SA 4.0, `min_app` {args.min_app}, reviewed: not yet. Written by `tools/build_english_dictionary.py build`.

## Sources

* Wiktionary through kaikki.org: `{DUMP_URL}` (dump of {args.dump_date}). {conv.get("lines_read", "?")} lines read; {conv.get("entries_kept", "?")} became an entry after the filters; skipped: {conv.get("skipped", {})}.
* A word-frequency list (OpenSubtitles, `hermitdave/FrequencyWords` en_50k) ranked the entries when the size budget forced a cut. It is not in the pack.

## Counts

* Entries kept: {n} of {total} ({100 * n / total:.1f}%), chosen by the score in the script (a word on the frequency list first, then fuller entries) until the pack fitted {args.budget_mb} MB.
* Forms rows: {manifest["counts"]["forms"]}; tag sets: {len(manifest["tagsets"])}; search keys: {manifest["counts"]["index_keys"]}; gloss words: {manifest["counts"]["gloss_words"]}.
* Shards: {len(manifest["entries"])} entry, {len(manifest["index"])} index, {len(manifest["gloss"])} gloss.

## Size

* Pack: {size} bytes ({size / 1e6:.2f} MB) estimated at build; `du -sb` of the directory is the figure to quote.
* By part (bytes): {parts}

## Coverage (entries with the field)

| Field | Entries | Share |
|---|---|---|
{rows}
"""
    (out / "BUILD-REPORT.md").write_text(report, encoding="utf-8")


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest="cmd", required=True)
    c = sub.add_parser("convert", help="stream the dump into the work directory")
    c.add_argument("--work", required=True)
    c.add_argument("--input", help="read this file instead of standard input")
    c.add_argument("--freq", help="frequency list, most frequent first")
    b = sub.add_parser("build", help="choose entries and write the pack")
    b.add_argument("--work", required=True)
    b.add_argument("--out", required=True)
    b.add_argument("--budget-mb", type=float, default=21.0, help="size budget of the whole pack in MB (default 21)")
    b.add_argument("--entries", type=int, help="keep exactly this many entries instead of fitting the budget")
    b.add_argument("--dump-date", default="2026-10-30")
    b.add_argument("--min-app", default="0.21.0")
    b.add_argument("--licence-text", help="file holding the licence text for LICENSE.txt")
    args = ap.parse_args()
    return convert(args) if args.cmd == "convert" else build(args)


if __name__ == "__main__":
    sys.exit(main())
