"""Draws the original app icon. Usage: python art/build_icon.py OUT_DIR"""
import math
import os
import sys

from PIL import Image, ImageDraw

AIR, WATER, EARTH, FIRE = (205, 188, 242), (34, 176, 170), (223, 160, 52), (238, 88, 70)
INK = (27, 23, 38)


def glyphs(d, cx, cy, step, r):
    w = max(2, int(r * 0.20))
    x, y = cx - step, cy - step
    for i in range(3):
        ox, oy = x + (-0.30 + 0.30 * i) * r, y + (0.44 - 0.44 * i) * r
        d.line([(ox - 0.48 * r, oy + 0.24 * r), (ox + 0.08 * r, oy + 0.12 * r), (ox + 0.40 * r, oy - 0.26 * r)], fill=AIR, width=w, joint="curve")
    x = cx + step
    for k in (-0.82, 0.82):
        d.line([(x - 0.72 * r, y + k * r), (x + 0.72 * r, y + k * r)], fill=WATER, width=w)
    drop = [(x, y - 0.58 * r)] + [(x + math.cos(a) * 0.36 * r, y + (0.18 + math.sin(a) * 0.36) * r) for a in [-0.45 + i / 24 * (math.pi + 0.9) for i in range(25)]]
    d.polygon(drop, fill=WATER)
    x, y = cx - step, cy + step
    d.line([(x + math.cos(math.tau * i / 6) * 0.92 * r, y + math.sin(math.tau * i / 6) * 0.92 * r) for i in range(8)], fill=EARTH, width=w, joint="curve")
    for i in range(3):
        ox, oy = x + (-0.12 if i % 2 == 0 else 0.14) * r, y + (-0.36 + 0.36 * i) * r
        d.line([(ox - 0.38 * r, oy), (ox + 0.38 * r, oy)], fill=EARTH, width=w)
    x = cx + step
    for k in (-1, 1):
        d.polygon([(x + 0.10 * k * r, y + (-0.92 - 0.06 * k) * r), (x + 0.66 * k * r, y + 0.02 * r), (x + 0.10 * k * r, y + (0.90 - 0.06 * k) * r)], fill=FIRE)


def make(size, spread, r, background):
    s = size * 4
    im = Image.new("RGBA", (s, s), INK + (255,) if background else (0, 0, 0, 0))
    glyphs(ImageDraw.Draw(im), s / 2, s / 2, s * spread, s * r)
    return im.resize((size, size), Image.LANCZOS)


out = sys.argv[1]
os.makedirs(out, exist_ok=True)
make(192, 0.21, 0.135, True).save(os.path.join(out, "icon_192.png"))
make(432, 0.125, 0.082, False).save(os.path.join(out, "icon_foreground_432.png"))
Image.new("RGBA", (432, 432), INK + (255,)).save(os.path.join(out, "icon_background_432.png"))
