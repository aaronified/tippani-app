"""Cleans the Tippani logo without redrawing it: the same shapes, with the wobble and blur taken out of the edges.
Each of the logo's three colours is cut out of the biggest copy we have, blurred and cut again at its middle (which
rounds off the jitter), and drawn flat at 4x size, then shrunk (which gives smooth edges)."""
import sys
import numpy as np
from PIL import Image, ImageFilter

SRC = sys.argv[1]
OUT = sys.argv[2]
K = 4  # work at 4x

im = Image.open(SRC).convert('RGBA')
w, h = im.size
big = im.resize((w * K, h * K), Image.LANCZOS)
a = np.asarray(big).astype(np.float32)
R, G, B, A = a[..., 0], a[..., 1], a[..., 2], a[..., 3] / 255.0
L = 0.3 * R + 0.59 * G + 0.11 * B
red = R - (G + B) / 2

cream = (A > .5) & (L > 175) & (red < 60)
rust = (A > .5) & (red >= 60)
sil = A > .5


def smooth(mask, sigma, soft=0.025):
    m = Image.fromarray((mask * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(sigma))
    v = np.asarray(m).astype(np.float32) / 255.0
    return np.clip((v - 0.5) / soft * 0.5 + 0.5, 0, 1)  # steep ramp around 0.5: crisp edge, about 1 px soft


s = 11.0
sil_m = smooth(sil, s)
rust_m = smooth(rust, s)
cream_m = smooth(cream, s)

DARK = np.array([43, 33, 28], np.float32)
CREAM = np.array([244, 237, 222], np.float32)
yy = np.linspace(0, 1, h * K, dtype=np.float32)[:, None]
top = np.array([201, 87, 60], np.float32)
bot = np.array([150, 53, 32], np.float32)
ys, xs = np.where(rust_m > .5)
y0, y1 = ys.min(), ys.max()
g = np.clip((np.arange(h * K)[:, None] - y0) / max(1, (y1 - y0)), 0, 1)[..., None]
RUSTc = top * (1 - g) + bot * g  # (H,1,3)
RUSTc = np.broadcast_to(RUSTc, (h * K, w * K, 3))

out = np.zeros((h * K, w * K, 3), np.float32) + DARK
out = out * (1 - rust_m[..., None]) + RUSTc * rust_m[..., None]
out = out * (1 - cream_m[..., None]) + CREAM * cream_m[..., None]
alpha = sil_m
rgba = np.dstack([out, alpha * 255]).clip(0, 255).astype(np.uint8)
Image.fromarray(rgba, 'RGBA').save(OUT.replace('.png', '_big.png'))
Image.fromarray(rgba, 'RGBA').resize((w, h), Image.LANCZOS).save(OUT)
print('ok', w, h)
