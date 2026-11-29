"""Draws the playback-speed icons Android Auto and the notification show: "0.5x", "1x", "1.25x" and so on, as vector
drawables in android/app/src/main/res/drawable/ (ic_speed_050 ... ic_speed_300).

    python tool/gen_speed_icons.py

No icon pack has numerals, so the numbers are Inter's (the app's own typeface, SIL OFL, assets/fonts/OFL-Inter.txt), set
bold and drawn as outlines, so the drawable needs no font at run time. White, because the system tints them. The list
of speeds is the one `ListenEngine.SPEEDS` cycles through; keep the two in step.
"""

from pathlib import Path

from fontTools.pens.svgPathPen import SVGPathPen
from fontTools.pens.transformPen import TransformPen
from fontTools.ttLib import TTFont
from fontTools.varLib import instancer

ROOT = Path(__file__).resolve().parent.parent
SPEEDS = ['0.5', '0.75', '1', '1.25', '1.5', '1.75', '2', '2.5', '3']


def name_of(speed: str) -> str:
    return 'ic_speed_' + f'{round(float(speed) * 100):03d}'


def main() -> None:
    font = instancer.instantiateVariableFont(TTFont(str(ROOT / 'assets' / 'fonts' / 'Inter.ttf')), {'wght': 700, 'opsz': 14})
    cmap = font.getBestCmap()
    glyphs = font.getGlyphSet()
    hmtx = font['hmtx']
    upm = font['head'].unitsPerEm
    digit_h = font['OS/2'].sCapHeight  # digits are as tall as capitals in Inter
    out_dir = ROOT / 'android' / 'app' / 'src' / 'main' / 'res' / 'drawable'
    def advance_of(text: str) -> int:
        return sum(hmtx[cmap[ord(c)]][0] for c in text)

    # one digit height for every icon, so they compare at a glance: the widest one sets it (23 of 24 wide)
    scale = min(23 / max(advance_of(sp + 'x') for sp in SPEEDS), 13 / digit_h)
    for speed in SPEEDS:
        text = speed + 'x'
        names = [cmap[ord(c)] for c in text]
        advance = advance_of(text)
        width = advance * scale
        x = (24 - width) / 2
        y = 12 + digit_h * scale / 2  # baseline, so the digits sit on the middle line
        pen = SVGPathPen(glyphs, ntos=lambda v: f'{v:.2f}'.rstrip('0').rstrip('.'))
        for n in names:
            # font units are y-up, the drawable is y-down
            glyphs[n].draw(TransformPen(pen, (scale, 0, 0, -scale, x, y)))
            x += hmtx[n][0] * scale
        d = pen.getCommands()
        xml = (
            '<?xml version="1.0" encoding="utf-8"?>\n'
            f'<!-- Playback speed {text}, set in Inter Bold (SIL OFL), made by tool/gen_speed_icons.py. -->\n'
            '<vector xmlns:android="http://schemas.android.com/apk/res/android"\n'
            '    android:width="24dp"\n    android:height="24dp"\n'
            '    android:viewportWidth="24"\n    android:viewportHeight="24">\n'
            '    <path\n        android:fillColor="#FFFFFFFF"\n'
            f'        android:pathData="{d}" />\n'
            '</vector>\n'
        )
        (out_dir / (name_of(speed) + '.xml')).write_text(xml, encoding='utf-8', newline='\n')
        print(name_of(speed), text, f'{len(d)} chars')


if __name__ == '__main__':
    main()
