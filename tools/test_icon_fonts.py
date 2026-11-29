"""The two icon fonts in assets/fonts/tabler/ put every icon where it was drawn.

A TrueType glyph is placed so its outline starts at the left side bearing in the `hmtx` table. When that number is 0 and
the outline really starts further in, the icon is drawn flush left in its box: a chevron 8 dp left of centre, a menu
dots icon 10 dp. The subsetter produced that for all 158 icons, and nothing on screen said why they looked untidy.
Reads the font files with the standard library only, so it runs where fontTools is not installed.
"""

import struct
import unittest
from pathlib import Path

FONTS = Path(__file__).resolve().parent.parent / 'assets' / 'fonts' / 'tabler'


def tables(data: bytes) -> dict:
    count = struct.unpack('>H', data[4:6])[0]
    out = {}
    for i in range(count):
        tag, _, offset, length = struct.unpack('>4sIII', data[12 + 16 * i:28 + 16 * i])
        out[tag.decode()] = (offset, length)
    return out


def bearings_and_starts(path: Path) -> list:
    """(glyph index, left side bearing, where the outline starts) for every glyph that has an outline."""
    data = path.read_bytes()
    t = tables(data)
    head = t['head'][0]
    long_loca = struct.unpack('>h', data[head + 50:head + 52])[0] == 1
    glyphs = struct.unpack('>H', data[t['maxp'][0] + 4:t['maxp'][0] + 6])[0]
    metrics = struct.unpack('>H', data[t['hhea'][0] + 34:t['hhea'][0] + 36])[0]
    loca_at, glyf_at, hmtx_at = t['loca'][0], t['glyf'][0], t['hmtx'][0]
    rows = []
    for g in range(glyphs):
        if long_loca:
            start, end = struct.unpack('>II', data[loca_at + 4 * g:loca_at + 4 * g + 8])
        else:
            a, b = struct.unpack('>HH', data[loca_at + 2 * g:loca_at + 2 * g + 4])
            start, end = a * 2, b * 2
        if end == start:
            continue  # no outline
        _, x_min = struct.unpack('>hh', data[glyf_at + start:glyf_at + start + 4])
        if g < metrics:
            lsb = struct.unpack('>h', data[hmtx_at + 4 * g + 2:hmtx_at + 4 * g + 4])[0]
        else:
            lsb = struct.unpack('>h', data[hmtx_at + 4 * metrics + 2 * (g - metrics):][:2])[0]
        rows.append((g, lsb, x_min))
    return rows


class IconFonts(unittest.TestCase):
    def test_every_icon_is_placed_where_it_was_drawn(self):
        for name in ('Tabler.ttf', 'TablerFilled.ttf'):
            rows = bearings_and_starts(FONTS / name)
            self.assertGreater(len(rows), 10, name)
            off = [(g, lsb, x) for g, lsb, x in rows if lsb != x]
            self.assertEqual(off, [], f'{name}: glyphs whose bearing is not where the outline starts')


if __name__ == '__main__':
    unittest.main()
