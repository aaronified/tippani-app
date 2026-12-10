"""Draws the playback-speed icons Android Auto and the notification show: "0.5x", "1x", "1.25x" and so on, as vector
drawables in android/app/src/main/res/drawable/ (ic_speed_050 ... ic_speed_200).

    python tool/gen_speed_icons.py

No icon pack has numerals, so the numbers are Inter's (the app's own typeface, SIL OFL, assets/fonts/OFL-Inter.txt), set
bold and drawn as outlines, so the drawable needs no font at run time. White, because the system tints them. The list
of speeds is the one `ListenEngine.SPEEDS` cycles through; keep the two in step.
"""

from pathlib import Path

from fontTools.pens.boundsPen import BoundsPen
from fontTools.pens.svgPathPen import SVGPathPen
from fontTools.pens.transformPen import TransformPen
from fontTools.ttLib import TTFont
from fontTools.varLib import instancer

ROOT = Path(__file__).resolve().parent.parent
SPEEDS = ['0.5', '0.75', '1', '1.25', '1.5', '1.75', '2']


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

    # Each icon fills its own box, as Tabler's do (about 17 to 21 of 24 wide): the short ones ("1x", "2x") get tall digits and
    # the long ones ("1.75x") get the tallest digits that still fit. The first version used one digit height for all of
    # them, set by the widest, which left "1x" about 8 wide and 6 tall and looked tiny beside the other buttons (the owner,
    # 10 December 2026: "The speed button (1x, 2x etc) is very small compared to the others"). The digits are set 12 percent
    # narrower than Inter draws them, so the long labels can be taller; the stroke weight stays readable at 24dp.
    max_width, max_height, narrow = 21.0, 15.0, 0.88
    for speed in SPEEDS:
        text = speed + 'x'
        names = [cmap[ord(c)] for c in text]
        advance = advance_of(text)
        sy = min(max_width / (advance * narrow), max_height / digit_h)
        sx = sy * narrow
        width = advance * sx
        x = (24 - width) / 2
        y = 12 + digit_h * sy / 2  # baseline, so the digits sit on the middle line
        pen = SVGPathPen(glyphs, ntos=lambda v: f'{v:.2f}'.rstrip('0').rstrip('.'))
        bounds = BoundsPen(glyphs)
        for n in names:
            # font units are y-up, the drawable is y-down
            glyphs[n].draw(TransformPen(pen, (sx, 0, 0, -sy, x, y)))
            glyphs[n].draw(TransformPen(bounds, (sx, 0, 0, -sy, x, y)))
            x += hmtx[n][0] * sx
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
        x0, y0, x1, y1 = bounds.bounds
        print(name_of(speed), text, f'{len(d)} chars', f'ink {x1 - x0:.1f} wide x {y1 - y0:.1f} tall, x {x0:.1f}..{x1:.1f}, y {y0:.1f}..{y1:.1f}')


if __name__ == '__main__':
    main()
