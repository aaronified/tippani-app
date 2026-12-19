"""Builds the app's icon fonts and lib/theme/tabler.dart from the full Tabler Icons set (MIT).

    python tool/gen_tabler.py <folder holding the unpacked @tabler/icons-webfont package>

The icon names are in tool/tabler_icons.txt, one a line: `name` for the outline set, `name filled` for the filled
one (the name is Tabler's, e.g. `player-play-filled`). Add a line, run this, and `Ti.<camelCase>` exists. The two fonts
in assets/fonts/tabler/ hold only the listed icons, so the app stays small. Codepoints are Tabler's own and do not move.
"""

import io
import re
import sys
from pathlib import Path

from fontTools import subset
from fontTools.ttLib import TTFont

ROOT = Path(__file__).resolve().parent.parent


def camel(name: str) -> str:
    parts = name.split('-')
    return parts[0] + ''.join(p[:1].upper() + p[1:] for p in parts[1:])


def fix_bearings(font: TTFont) -> int:
    """Sets each glyph's left side bearing (hmtx) to where its outline really starts.

    Tabler's glyphs sit centred in a 24 unit box, but the subsetter leaves every left side bearing at 0 while the
    outlines start 0.03 to 0.41 em in. A renderer places a glyph so its outline starts at the stated bearing, so
    every icon was drawn flush left in its box (a chevron 8 dp left of centre). Returns how many glyphs changed.
    """
    glyf, hmtx = font['glyf'], font['hmtx']
    changed = 0
    for name in font.getGlyphOrder():
        g = glyf[name]
        if g.numberOfContours == 0:
            continue
        g.recalcBounds(glyf)
        adv, lsb = hmtx[name]
        if lsb != g.xMin:
            hmtx[name] = (adv, g.xMin)
            changed += 1
    return changed


# Code points a text shaper treats as invisible whatever the font holds there: the variation selectors. Tabler put
# microphone-filled at U+FE0F, the emoji selector, so the glyph was in the font and the phone drew nothing. Such an
# icon is moved into the private use area (U+E000 up, which neither Tabler font uses).
IGNORED = range(0xFE00, 0xFE10)


def moved(cp: int) -> int:
    return 0xE000 + (cp - IGNORED.start) if cp in IGNORED else cp


def move_ignored(font: TTFont) -> int:
    """Re-keys every cmap entry at an [IGNORED] code point to [moved]; returns how many moved."""
    n = 0
    for table in font['cmap'].tables:
        for cp in [c for c in table.cmap if c in IGNORED]:
            table.cmap[moved(cp)] = table.cmap.pop(cp)
            n += 1
    return n


def main() -> None:
    pkg = Path(sys.argv[1])
    fonts = pkg / 'dist' / 'fonts'
    outline = TTFont(str(fonts / 'tabler-icons.ttf'))
    filled = TTFont(str(fonts / 'tabler-icons-filled.ttf'))
    by_name, filled_by_name = {}, {}
    for cp, g in outline.getBestCmap().items():
        by_name.setdefault(g, cp)
    for cp, g in filled.getBestCmap().items():
        filled_by_name.setdefault(g, cp)

    entries = []
    for line in (ROOT / 'tool' / 'tabler_icons.txt').read_text(encoding='utf-8').split('\n'):
        line = line.strip()
        if not line or line.startswith('#'):
            continue
        name, *rest = line.split()
        is_filled = bool(rest) and rest[0] == 'filled'
        # the filled font names its glyphs without the -filled ending
        table, glyph = (filled_by_name, name.removesuffix('-filled')) if is_filled else (by_name, name)
        if glyph not in table:
            raise SystemExit('Tabler has no icon named ' + name)
        entries.append((name, table[glyph], is_filled))
    entries.sort(key=lambda e: e[0])

    def cut(font: TTFont, cps: list, dest: Path) -> None:
        opts = subset.Options()
        opts.glyph_names = False
        opts.notdef_outline = True
        opts.layout_features = []
        opts.name_IDs = [1, 2]
        s = subset.Subsetter(opts)
        s.populate(unicodes=cps)
        s.subset(font)
        fix_bearings(font)
        move_ignored(font)
        buf = io.BytesIO()
        font.save(buf)
        dest.write_bytes(buf.getvalue())

    out_dir = ROOT / 'assets' / 'fonts' / 'tabler'
    cut(TTFont(str(fonts / 'tabler-icons.ttf')), [cp for _, cp, f in entries if not f], out_dir / 'Tabler.ttf')
    cut(TTFont(str(fonts / 'tabler-icons-filled.ttf')), [cp for _, cp, f in entries if f], out_dir / 'TablerFilled.ttf')

    lines = [
        '// GENERATED from the Tabler Icons set (MIT, https://tabler.io/icons): see assets/fonts/tabler/LICENSE.',
        '// Only the icons the app draws are in the two fonts (subset), so adding one means regenerating them:',
        '// add its name to tool/tabler_icons.txt and run tool/gen_tabler.py (its header says how).',
        "import 'package:flutter/widgets.dart';",
        '',
        "/// The app's icons: Tabler Icons. `Ti.search` and so on; names are Tabler's, in camelCase.",
        'abstract final class Ti {',
        "  static const _o = 'Tabler';",
        "  static const _f = 'TablerFilled';",
    ]
    for name, cp, f in entries:
        lines += [
            '',
            f'  /// ti-{name}',
            f"  static const IconData {camel(name)} = IconData(0x{moved(cp):x}, fontFamily: {'_f' if f else '_o'});",
        ]
    lines.append('}')
    (ROOT / 'lib' / 'theme' / 'tabler.dart').write_text('\n'.join(lines) + '\n', encoding='utf-8', newline='\n')
    print(len(entries), 'icons')


if __name__ == '__main__':
    main()
