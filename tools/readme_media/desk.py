"""Draws desk.png, the background of the README hero: a dark wooden desk lit from the upper right. Nothing is
photographed, so there is no licence to carry. Run: python3 tools/readme_media/desk.py"""
import numpy as np
from PIL import Image, ImageFilter

W, H = 2880, 1620
rng = np.random.default_rng(7)
# grain: noise stretched along x, then a few broad bands for the planks' tone
noise = rng.random((H // 6, W // 90)).astype('float32')
grain = np.array(Image.fromarray((noise * 255).astype('uint8')).resize((W, H), Image.BICUBIC)).astype('float32') / 255
fine = np.array(Image.fromarray((rng.random((H, W // 40)) * 255).astype('uint8')).resize((W, H), Image.BICUBIC)).astype('float32') / 255
bands = np.repeat(np.sin(np.arange(H) / 38.0)[:, None] * 0.5 + 0.5, W, axis=1)
tone = 0.55 * grain + 0.25 * fine + 0.2 * bands
base = np.array([46, 30, 24], dtype='float32')
warm = np.array([96, 58, 42], dtype='float32')
img = base + (warm - base) * tone[..., None]
# light from the upper right, falling off to a dark edge
y, x = np.mgrid[0:H, 0:W].astype('float32')
d = np.hypot((x - W * 0.72) / W, (y - H * 0.25) / H * 1.2)
light = np.clip(1.25 - d * 1.7, 0.18, 1.25)
img = img * light[..., None]
out = Image.fromarray(np.clip(img, 0, 255).astype('uint8')).filter(ImageFilter.GaussianBlur(1.2)).resize((1440, 810), Image.LANCZOS)
out.save('tools/readme_media/desk.jpg', quality=88)

