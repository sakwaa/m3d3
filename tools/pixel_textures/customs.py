"""Pixel textures for the town's real customs (references/story/folklore.md).

well_dressing: a Derbyshire-style well dressing - flower petals pressed into a clay board - drawn on
the texel grid: a border of red and yellow petals round pale clay, a river of blue petals with a sun
of yellow ones over it, dark seed outlines (as the real boards outline their pictures in seeds and
bark).

    python3 tools/pixel_textures/customs.py
"""
import math
import random
from pathlib import Path

from PIL import Image

OUT = Path(__file__).resolve().parents[2] / "game/pixel/textures/customs"


def well_dressing():
    # 24 x 21: one image pixel per game pixel (a PixelSign), the board about 1.0 x 0.9 m in the
    # well's frame: a seed outline, a red then yellow petal border, a rayed sun over green banks
    # and a river of blue petals
    w, h = 24, 21
    clay = (200, 180, 152)
    red, yellow, yellow2 = (200, 52, 48), (236, 196, 70), (252, 226, 128)
    blue, blue2 = (68, 102, 182), (110, 148, 218)
    green, seed = (92, 138, 72), (58, 42, 32)
    px = [[clay] * w for _ in range(h)]
    for y in range(h):
        for x in range(w):
            d = min(x, y, w - 1 - x, h - 1 - y)
            if d == 0:
                px[y][x] = seed
            elif d == 1:
                px[y][x] = red
            elif d == 2:
                px[y][x] = yellow if (x + y) % 2 else red
    cx, cy = 11.5, 7.5
    for y in range(3, 13):
        for x in range(3, w - 3):
            dd = math.hypot(x - cx, y - cy)
            ang = math.atan2(y - cy, x - cx)
            if dd < 2.3:
                px[y][x] = yellow2 if (x + y) % 2 else yellow
            elif dd < 3.0:
                px[y][x] = seed
            elif dd < 4.4 and round(ang * 4 / math.pi) % 2 == 0:
                px[y][x] = yellow
    for x in range(3, w - 3):
        px[13][x] = green
    for y in range(14, h - 3):
        for x in range(3, w - 3):
            px[y][x] = blue2 if math.sin(x * 0.8 + y * 1.4) > 0.2 else blue
    return w, h, px


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    w, h, px = well_dressing()
    im = Image.new("RGB", (w, h))
    im.putdata([px[y][x] for y in range(h) for x in range(w)])
    im.save(OUT / "well_dressing.png")
    print("wrote", OUT)


if __name__ == "__main__":
    main()
