"""Carries the server's changed wording into the app's copies of its word files.

    python3 tools/sync_server_words.py <server checkout>/internal/i18n

assets/l10n/en.txt and bn.txt began as copies of the server's internal/i18n files. They can no longer be copied
whole: the server's web strip took out some two thousand tokens that only its own web pages used, and the app still
asks for many of them (a whole copy leaves those screens with no words). So this takes over only what the server
CHANGED: the words of a token both files carry. A token the server dropped is reported and left in place, because
the app may name it in a way a text search cannot see (a token built from a value); remove one by hand once
`flutter test` (test/l10n/tokens_test.dart) shows nothing asks for it. Then `dart run tool/gen_l10n.dart`.
"""

import sys
from pathlib import Path

APP = Path(__file__).resolve().parent.parent / "assets" / "l10n"


def entries(text: str) -> dict:
    """key -> value, read as the server and the app read the files: the first = splits a line, # is a comment."""
    out = {}
    for line in text.splitlines():
        s = line.strip()
        if not s or s.startswith("#") or "=" not in s:
            continue
        k, v = s.split("=", 1)
        out[k.strip()] = v.strip()
    return out


def sync(app_text: str, server_text: str):
    """The app's file with the server's words for every token both carry, the tokens changed, and the ones the
    server no longer has. Comments, order and the app's own extra lines stay as they are."""
    server = entries(server_text)
    changed, gone, lines = [], [], []
    for line in app_text.split("\n"):
        s = line.strip()
        if s and not s.startswith("#") and "=" in s:
            k, v = (p.strip() for p in s.split("=", 1))
            if k not in server:
                gone.append(k)
            elif server[k] != v and server[k]:
                changed.append(k)
                line = f"{k} = {server[k]}"
        lines.append(line)
    return "\n".join(lines), changed, gone


def main(argv) -> int:
    if len(argv) != 2:
        print(__doc__.strip(), file=sys.stderr)
        return 2
    src = Path(argv[1])
    for lang in ("en", "bn"):
        mine = APP / f"{lang}.txt"
        text, changed, gone = sync(
            mine.read_text(encoding="utf-8"), (src / f"{lang}.txt").read_text(encoding="utf-8")
        )
        mine.write_text(text, encoding="utf-8")
        print(f"{lang}.txt: {len(changed)} changed {changed}; {len(gone)} the server no longer has (kept)")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
