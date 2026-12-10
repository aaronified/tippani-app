"""Draws the jump-back and jump-forward icons the notification, Android Auto and the home-screen widget show, as vector
drawables in android/app/src/main/res/drawable/ (ic_notif_replay, ic_notif_forward, ic_widget_replay, ic_widget_forward).

    python tool/gen_jump_icons.py

They replace Tabler's rotate icons, whose arc runs about 330 degrees and ends in a square corner, so the circle looked
nearly closed and curled back on itself (the owner, 10 December 2026: "The forward and backward buttons curl a little
too much"). These keep Tabler's look (outline, 2 wide, round caps, 24 viewport, radius 8) but the arc runs about 250
degrees, leaving a clear gap at the top, and ends in a small open arrowhead.
"""

import math
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / 'android' / 'app' / 'src' / 'main' / 'res' / 'drawable'

CENTRE = 12.0
RADIUS = 8.0
SWEEP = 250.0  # degrees of the circle that are drawn; Tabler's is about 330
HEAD = 3.4  # length of each arm of the arrowhead
HEAD_OPEN = 42.0  # degrees between an arm and the way back along the arc


def fmt(v: float) -> str:
    return f'{v:.2f}'.rstrip('0').rstrip('.')


def path_for(forward: bool) -> str:
    """The path data of one icon. Angles are on screen (y down, clockwise positive); the gap is centred on the top."""
    gap = 360.0 - SWEEP
    # back (counter-clockwise): the tail is left of the gap, the head is right of it; forward is the mirror image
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
    return (
        f'M{fmt(tx)} {fmt(ty)}A{fmt(RADIUS)} {fmt(RADIUS)} 0 1 {sweep_flag} {fmt(hx)} {fmt(hy)}'
        f'M{fmt(ax)} {fmt(ay)}L{fmt(hx)} {fmt(hy)}L{fmt(bx)} {fmt(by)}'
    )


def xml(comment: str, colour: str, d: str) -> str:
    return (
        '<?xml version="1.0" encoding="utf-8"?>\n'
        f'<!-- {comment} Made by tool/gen_jump_icons.py in the style of Tabler Icons (MIT): outline, 2 wide, round. -->\n'
        '<vector xmlns:android="http://schemas.android.com/apk/res/android"\n'
        '    android:width="24dp"\n    android:height="24dp"\n'
        '    android:viewportWidth="24"\n    android:viewportHeight="24">\n'
        '    <path\n'
        f'        android:strokeColor="{colour}"\n'
        '        android:strokeWidth="2"\n'
        '        android:strokeLineCap="round"\n'
        '        android:strokeLineJoin="round"\n'
        f'        android:pathData="{d}" />\n'
        '</vector>\n'
    )


def main() -> None:
    files = {
        'ic_notif_replay': ('Notification: jump back.', '#FFFFFFFF', False),
        'ic_notif_forward': ('Notification: jump forward.', '#FFFFFFFF', True),
        'ic_widget_replay': ('Jump back.', '#FF000000', False),
        'ic_widget_forward': ('Jump forward.', '#FF000000', True),
    }
    for name, (comment, colour, forward) in files.items():
        (OUT / (name + '.xml')).write_text(xml(comment, colour, path_for(forward)), encoding='utf-8', newline='\n')
        print(name, path_for(forward))


if __name__ == '__main__':
    main()
