"""Pixel-art plank textures for the pixel rooms (game/pixel/textures/wood/).

The photo-derived plank images (soft seams, boards ~0.8 m wide at the pixel texel of 1/24 m)
went flat in game. These are drawn on the texel grid instead: boards 4-6 texels wide (17-25 cm),
a hard 1-texel seam with a highlight beside it, staggered butt joints, grain streaks, a few
knots, a tone step per board. 64 x 64, tiling both ways. Brighter than the old images
(under the builder's tints they went near black).

    python3 tools/pixel_textures/planks.py            (writes the three PNGs)
"""
import random
import sys
from pathlib import Path

from PIL import Image

OUT = Path(__file__).resolve().parents[2] / "game/pixel/textures/wood"
SIZE = 64


def shade(base, k):
    return tuple(max(0, min(255, round(c * k))) for c in base)


def planks(base, widths, seed, grain=26, knots=2, joints=(0, 1, 1)):
    rnd = random.Random(seed)
    tones = [0.55, 0.74, 0.88, 1.0, 1.1, 1.24, 1.4]  # dark .. light steps
    seam = shade(base, 0.3)
    img = [[None] * SIZE for _ in range(SIZE)]
    # boards across: widths drawn until the row is full, the last one sized to fit
    xs = []
    x = 0
    while x < SIZE:
        w = rnd.choice(widths)
        if SIZE - x - w < min(widths):
            w = SIZE - x
        xs.append((x, w))
        x += w
    for x0, w in xs:
        t = 3 + rnd.choice([-1, 0, 0, 1])  # the board's own tone
        for y in range(SIZE):
            for i in range(w):
                k = t
                if i == 0:
                    col = seam
                    img[y][x0 + i] = col
                    continue
                if i == 1:
                    k = t + 1  # (the lit edge beside the seam)
                elif i == w - 1:
                    k = t - 1  # (the shaded edge before the next seam)
                img[y][x0 + i] = shade(base, tones[max(0, min(len(tones) - 1, k))])
        # grain: short darker streaks down the board (wrapping)
        for _ in range(grain * w // 20):
            gx = x0 + rnd.randrange(2, max(3, w - 1))
            gy = rnd.randrange(SIZE)
            for j in range(rnd.randrange(4, 15)):
                img[(gy + j) % SIZE][gx] = shade(base, tones[max(0, t - 1)])
        # butt joints: a seam across the board, nail heads either side
        for _ in range(rnd.choice(joints)):
            jy = rnd.randrange(SIZE)
            for i in range(1, w):
                img[jy][x0 + i] = seam
            img[(jy + 1) % SIZE][x0 + 1] = shade(base, tones[-1])
            img[(jy - 1) % SIZE][x0 + w - 2] = shade(base, 0.5)
    for _ in range(knots):
        x0, w = rnd.choice([b for b in xs if b[1] >= 5])
        kx = x0 + rnd.randrange(2, w - 2)
        ky = rnd.randrange(SIZE)
        for dx, dy in ((0, 0), (1, 0), (0, 1), (1, 1)):
            img[(ky + dy) % SIZE][kx + dx] = shade(base, 0.55)
        img[(ky - 1) % SIZE][kx] = shade(base, 1.2)
        img[(ky + 2) % SIZE][kx + 1] = shade(base, 1.2)
    im = Image.new("RGB", (SIZE, SIZE))
    im.putdata([c for row in img for c in row])
    return im


def main():
    # (brighter than the old images - planks_5 averaged 118,60,35: under the builder's dark
    # tints that came out near black and the room palette merged the seams into the boards)
    planks((176, 104, 60), [5, 6, 6], 5).save(OUT / "wood_planks_5.png")
    planks((168, 100, 58), [4, 5, 5], 8).save(OUT / "wood_planks_8.png")
    # horizontal boards (hulls, sign boards, clapboard): the same drawn across
    planks((172, 102, 59), [4, 5, 5, 6], 11, joints=(1, 1, 2)).transpose(Image.Transpose.TRANSPOSE).save(OUT / "planks_horizontal.png")
    print("wrote", OUT)


if __name__ == "__main__":
    sys.exit(main())
