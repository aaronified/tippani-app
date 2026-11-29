"""Applies gen_tabler.fix_bearings to the two icon fonts already in assets/fonts/tabler/, with no Tabler package needed.

    python tool/fix_tabler_bearings.py

Running it twice changes nothing the second time. gen_tabler.py does the same on a fresh cut, so this is only for the
fonts as they stand.
"""

import io
from pathlib import Path

from fontTools.ttLib import TTFont

from gen_tabler import ROOT, fix_bearings

for name in ('Tabler.ttf', 'TablerFilled.ttf'):
    path = ROOT / 'assets' / 'fonts' / 'tabler' / name
    font = TTFont(str(path))
    n = fix_bearings(font)
    buf = io.BytesIO()
    font.save(buf)
    path.write_bytes(buf.getvalue())
    print(name, n, 'glyphs fixed')
