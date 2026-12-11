#!/usr/bin/env python3
"""Spot-check a dictionary pack: every file matches the manifest, and twenty sample words resolve to the right entry.

Usage:
    python3 tools/check_dictionary_pack.py assets/dictionary/en

Exit status 0 when sound, 1 with one line per problem, 2 for a bad argument. Standard library only, no network, so it is safe
in CI. It reads the pack as the app will: the manifest, the sha256 of every shard and index, then the search index and the
entry shards. The sample words are English; for another language, pass --samples with a JSON file of
[[query, expected_headword, "head" | "form"], ...].
"""

from __future__ import annotations

import argparse
import gzip
import hashlib
import json
import sys
import unicodedata
from pathlib import Path

SAMPLES = [
    ["water", "water", "head"], ["love", "love", "head"], ["serendipity", "serendipity", "head"],
    ["quickly", "quickly", "head"], ["between", "between", "head"], ["the", "the", "head"],
    ["ran", "run", "form"], ["running", "run", "form"], ["went", "go", "form"], ["dogs", "dog", "form"],
    ["children", "child", "form"], ["mice", "mouse", "form"], ["geese", "goose", "form"], ["wrote", "write", "form"],
    ["knew", "know", "form"], ["happiest", "happy", "form"], ["better", "good", "form"], ["was", "be", "form"],
    ["colour", "color", "form"], ["Café", "café", "head"],
]


def fold(text: str) -> str:
    t = unicodedata.normalize("NFD", text.lower())
    return unicodedata.normalize("NFC", "".join(c for c in t if unicodedata.category(c) != "Mn")).strip()


def check(root: Path, samples: list) -> list[str]:
    bad: list[str] = []
    try:
        m = json.loads((root / "manifest.json").read_text(encoding="utf-8"))
    except (OSError, ValueError) as e:
        return [f"manifest.json: {e}"]
    if m.get("format") != 1:
        bad.append(f"manifest format is {m.get('format')!r}, expected 1")
    for part in ("entries", "index", "gloss"):
        for f in m.get(part, []):
            p = root / f["f"]
            if not p.is_file():
                bad.append(f"{f['f']}: missing")
                continue
            data = p.read_bytes()
            if len(data) != f["bytes"]:
                bad.append(f"{f['f']}: {len(data)} bytes, manifest says {f['bytes']}")
            if hashlib.sha256(data).hexdigest() != f["sha256"]:
                bad.append(f"{f['f']}: sha256 differs from the manifest")
    listed = {f["f"] for part in ("entries", "index", "gloss") for f in m.get(part, [])}
    for p in root.glob("[eig][0-9][0-9][0-9][0-9].*"):
        if p.name not in listed:
            bad.append(f"{p.name}: present but not in the manifest")
    for name in ("NOTICE.md", "LICENSE.txt"):
        if not (root / name).is_file():
            bad.append(f"{name}: missing")
    if bad:
        return bad

    entries = m["entries"]
    total = sum(f["count"] for f in entries)
    if total != m["counts"]["entries"]:
        bad.append(f"entry shards hold {total}, counts say {m['counts']['entries']}")
    cache: dict[int, list[dict]] = {}

    def entry(n: int) -> dict:
        shard = max(i for i, f in enumerate(entries) if f["n"] <= n)
        if shard not in cache:
            cache[shard] = [json.loads(x) for x in gzip.open(root / entries[shard]["f"], "rt", encoding="utf-8")]
        return cache[shard][n - entries[shard]["n"]]

    index: dict[str, tuple[list[int], list[int]]] = {}
    for f in m["index"]:
        for line in gzip.open(root / f["f"], "rt", encoding="utf-8"):
            k, h, fm = line.rstrip("\n").split("\t")
            index[k] = ([int(x) for x in h.split(",") if x], [int(x) for x in fm.split(",") if x])
    if len(index) != m["counts"]["index_keys"]:
        bad.append(f"index holds {len(index)} keys, counts say {m['counts']['index_keys']}")
    ntag = len(m["tagsets"])
    for q, want, how in samples:
        heads, forms = index.get(fold(q), ([], []))
        nums = heads if how == "head" else forms
        hit = [n for n in nums if fold(entry(n)["h"]) == fold(want)]
        if not hit:
            bad.append(f"{q!r}: no {how} match for {want!r} (index gave {nums[:5]})")
            continue
        e = entry(hit[0])
        if how == "form":
            if not any(fold(x[0]) == fold(q) and 0 <= x[1] < ntag for x in e.get("fm", [])):
                bad.append(f"{q!r}: entry {e['h']!r} does not list it as a form")
        if not e.get("s"):
            bad.append(f"{q!r}: entry {e['h']!r} has no senses")
        print(f"ok  {q!r} -> {e['h']!r} ({e['p']}): {e['s'][0]['g'][:70]}")
    # A gloss word must lead to entries that exist.
    first = m["gloss"][0]
    for line in list(gzip.open(root / first["f"], "rt", encoding="utf-8"))[:200]:
        w, nums = line.rstrip("\n").split("\t")
        for n in nums.split(","):
            if not 0 <= int(n) < total:
                bad.append(f"gloss word {w!r} names entry {n}, outside 0..{total - 1}")
    return bad


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("pack", help="the pack directory, e.g. assets/dictionary/en")
    ap.add_argument("--samples", help="JSON file of [[query, expected headword, 'head' or 'form'], ...]")
    args = ap.parse_args()
    root = Path(args.pack)
    if not root.is_dir():
        print(f"{root} is not a directory", file=sys.stderr)
        return 2
    samples = json.loads(Path(args.samples).read_text(encoding="utf-8")) if args.samples else SAMPLES
    bad = check(root, samples)
    for line in bad:
        print("PROBLEM", line)
    if not bad:
        print(f"{root}: all files match the manifest and {len(samples)} sample words resolve")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
