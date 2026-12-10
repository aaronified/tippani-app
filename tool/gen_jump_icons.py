"""Draws the jump-back and jump-forward icons the notification, Android Auto and the home-screen widget show, as vector
drawables in android/app/src/main/res/drawable/:

    ic_notif_replay_<n>   ic_notif_forward_<n>   the notification and Android Auto (white)
    ic_widget_replay_<n>  ic_widget_forward_<n>  the home-screen widget (black, tinted by the widget)
    ic_notif_replay  ic_notif_forward  ic_widget_replay  ic_widget_forward   the same ring with no number

for every <n> in JUMPS, which is the list of jump lengths the player settings offer (`ListenPrefs.jumpChoices` in
lib/listen/player/listen_prefs.dart: keep the two in step). The number in the ring is the length of the jump, so the button
says what it does.

    python tool/gen_jump_icons.py

The owner, 10 December 2026: "The rewind and forward buttons still look odd (show me options)", then, shown six drawings:
"Jump icon: option 2. The number should change based on the rewind and forward seconds set in settings." Option 2 is a ring of
about 300 degrees with a gap at the top, an open arrowhead at the gap, and the seconds in the middle. The first version of the
jump icons (Tabler's rotate arc, about 330 degrees) curled back on itself, the second (250 degrees, no number) still looked
odd.

A vector drawable holds no text, so the digits are Inter's (the app's own typeface, SIL OFL, assets/fonts/OFL-Inter.txt), set
bold and drawn as outlines, as in tool/gen_speed_icons.py. The digits are the same in the back and the forward icon: only the
ring and the arrowhead are mirrored.
"""

import math
from pathlib import Path

from fontTools.pens.boundsPen import BoundsPen
from fontTools.pens.svgPathPen import SVGPathPen
from fontTools.pens.transformPen import TransformPen
from fontTools.ttLib import TTFont
from fontTools.varLib import instancer

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / 'android' / 'app' / 'src' / 'main' / 'res' / 'drawable'

# The jump lengths the settings offer, in seconds (ListenPrefs.jumpChoices).
JUMPS = [5, 10, 15, 30, 60, 120, 300]

CENTRE = 12.0
RADIUS = 8.0
SWEEP = 300.0  # degrees of the ring that are drawn
HEAD = 3.4  # length of each arm of the arrowhead
HEAD_OPEN = 42.0  # degrees between an arm and the way back along the arc

# The number sits inside the ring, whose clear inside is about 14 wide (radius 8, stroke 2). One digit may be taller, two
# digits are the size the owner saw in the option, and three are set smaller so they stay inside. The digits are drawn 12
# percent narrower than Inter draws them, as the speed icons are, so a longer number can be taller.
MAX_WIDTH = 12.4
MAX_HEIGHT = 6.8
NARROW = 0.88


def fmt(v: float) -> str:
    return f'{v:.2f}'.rstrip('0').rstrip('.')


def ring_path(forward: bool) -> str:
    """The path data of the ring and its arrowhead. Angles are on screen (y down, clockwise positive); the gap is centred on
    the top, the tail is left of it and the head is right of it, and the ring runs counter-clockwise (jump back); forward is
    the mirror image."""
    gap = 360.0 - SWEEP
    tail = -90.0 - gap / 2
    head = -90.0 + gap / 2

    def pt(deg: float) -> tuple[float, float]:
        return CENTRE + RADIUS * math.cos(math.radians(deg)), CENTRE + RADIUS * math.sin(math.radians(deg))

    tx, ty = pt(tail)
    hx, hy = pt(head)
    # the way the arc is travelling at the head, counter-clockwise: decreasing angle
    dx, dy = math.sin(math.radians(head)), -math.cos(math.radians(head))
    back = math.atan2(-dy, -dx)
    arms = []
    for sign in (-1, 1):
        a = back + sign * math.radians(HEAD_OPEN)
        arms.append((hx + HEAD * math.cos(a), hy + HEAD * math.sin(a)))
    pts = [(tx, ty), (hx, hy), arms[0], arms[1]]
    if forward:
        pts = [(24 - x, y) for x, y in pts]
    (tx, ty), (hx, hy), (ax, ay), (bx, by) = pts
    sweep_flag = 1 if forward else 0
    large = 1 if SWEEP > 180 else 0
    return (
        f'M{fmt(tx)} {fmt(ty)}A{fmt(RADIUS)} {fmt(RADIUS)} 0 {large} {sweep_flag} {fmt(hx)} {fmt(hy)}'
        f'M{fmt(ax)} {fmt(ay)}L{fmt(hx)} {fmt(hy)}L{fmt(bx)} {fmt(by)}'
    )


class Digits:
    """Inter Bold digits as outline paths, centred in the ring."""

    def __init__(self) -> None:
        self.font = instancer.instantiateVariableFont(TTFont(str(ROOT / 'assets' / 'fonts' / 'Inter.ttf')), {'wght': 700, 'opsz': 14})
        self.cmap = self.font.getBestCmap()
        self.glyphs = self.font.getGlyphSet()
        self.hmtx = self.font['hmtx']
        self.cap = self.font['OS/2'].sCapHeight  # digits are as tall as capitals in Inter

    def path(self, text: str) -> tuple[str, float, float, float, float]:
        """The outline of [text], its size and where it is: (path data, ink width, ink height, size factor, x of its left)."""
        names = [self.cmap[ord(c)] for c in text]
        advance = sum(self.hmtx[n][0] for n in names)
        sy = min(MAX_WIDTH / (advance * NARROW), MAX_HEIGHT / self.cap)
        sx = sy * NARROW
        width = advance * sx
        x = (24 - width) / 2
        baseline = 12 + self.cap * sy / 2  # so the digits sit on the middle line of the ring
        pen = SVGPathPen(self.glyphs, ntos=fmt)
        bounds = BoundsPen(self.glyphs)
        left = x
        for n in names:
            # font units are y-up, the drawable is y-down
            self.glyphs[n].draw(TransformPen(pen, (sx, 0, 0, -sy, x, baseline)))
            self.glyphs[n].draw(TransformPen(bounds, (sx, 0, 0, -sy, x, baseline)))
            x += self.hmtx[n][0] * sx
        x0, y0, x1, y1 = bounds.bounds
        return pen.getCommands(), x1 - x0, y1 - y0, self.cap * sy, left


def xml(comment: str, colour: str, ring: str, digits: str | None) -> str:
    body = (
        '    <path\n'
        f'        android:strokeColor="{colour}"\n'
        '        android:strokeWidth="2"\n'
        '        android:strokeLineCap="round"\n'
        '        android:strokeLineJoin="round"\n'
        f'        android:pathData="{ring}" />\n'
    )
    if digits:
        body += (
            '    <path\n'
            f'        android:fillColor="{colour}"\n'
            f'        android:pathData="{digits}" />\n'
        )
    return (
        '<?xml version="1.0" encoding="utf-8"?>\n'
        f'<!-- {comment} Made by tool/gen_jump_icons.py: a ring of {fmt(SWEEP)} degrees with an open arrowhead, and the jump in seconds in Inter Bold. -->\n'
        '<vector xmlns:android="http://schemas.android.com/apk/res/android"\n'
        '    android:width="24dp"\n    android:height="24dp"\n'
        '    android:viewportWidth="24"\n    android:viewportHeight="24">\n'
        + body +
        '</vector>\n'
    )


def main() -> None:
    digits = Digits()
    families = [
        ('ic_notif_replay', 'Notification and Android Auto: jump back', '#FFFFFFFF', False),
        ('ic_notif_forward', 'Notification and Android Auto: jump forward', '#FFFFFFFF', True),
        ('ic_widget_replay', 'Widget: jump back', '#FF000000', False),
        ('ic_widget_forward', 'Widget: jump forward', '#FF000000', True),
    ]
    for name, comment, colour, forward in families:
        ring = ring_path(forward)
        # the ring with no number: what a length that is not on the list falls back to
        (OUT / (name + '.xml')).write_text(xml(comment + ' (no number).', colour, ring, None), encoding='utf-8', newline='\n')
        for n in JUMPS:
            d, *_ = digits.path(str(n))
            (OUT / f'{name}_{n}.xml').write_text(xml(f'{comment} {n} seconds.', colour, ring, d), encoding='utf-8', newline='\n')
    print('ring back   ', ring_path(False))
    print('ring forward', ring_path(True))
    for n in JUMPS:
        d, w, h, cap, left = digits.path(str(n))
        print(f'{n:>4}: digits {cap:.1f} tall (ink {w:.1f} x {h:.1f}), x {left:.1f}..{left + w:.1f}, {len(d)} chars')


if __name__ == '__main__':
    main()
