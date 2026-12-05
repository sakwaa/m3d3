"""Pixel-art redraws of photo-derived library textures that went flat at the pixel texel
(the texture audit, 2026-12-05: edge density - share of neighbouring texels differing by more
than 14/255 - under ~0.12 on textures the builder uses a lot). Each drawn on the texel grid,
64 x 64, tiling, its average colour kept near the old image's so the builder's tints still land.

    python3 tools/pixel_textures/redraw.py          (overwrites the four in game/pixel/textures)
"""
import math
import random
from pathlib import Path

from PIL import Image

LIB = Path(__file__).resolve().parents[2] / "game/pixel/textures"
N = 64


def sh(c, k):
    return tuple(max(0, min(255, round(v * k))) for v in c)


def save(rel, px):
    im = Image.new("RGB", (N, N))
    im.putdata([px[y][x] for y in range(N) for x in range(N)])
    im.save(LIB / f"{rel}.png")


def wood():
    # timber (beams, posts, logs): grain running across in long streaks of three tones, the odd
    # knot with rings round it, a few dark splits
    r = random.Random(21)
    base = (112, 70, 47)
    tones = [sh(base, k) for k in (0.62, 0.8, 1.0, 1.16, 1.3)]
    px = [[tones[2]] * N for _ in range(N)]
    for y in range(N):
        band = 2 + (1 if math.sin(y * 0.7 + math.sin(y * 0.23) * 2.0) > 0.55 else 0) - (1 if math.sin(y * 0.41 + 1.3) > 0.8 else 0)
        for x in range(N):
            px[y][x] = tones[band]
    for _ in range(46):
        y, x = r.randrange(N), r.randrange(N)
        t = tones[r.choice([0, 1, 1, 3, 3, 4])]
        for j in range(r.randrange(6, 26)):
            px[y][(x + j) % N] = t
            if r.random() < 0.08:
                y = (y + r.choice([-1, 1])) % N
    for _ in range(3):
        cx, cy = r.randrange(N), r.randrange(N)
        for y in range(-3, 4):
            for x in range(-5, 6):
                d = math.hypot(x / 1.7, y)
                if d < 1.2:
                    px[(cy + y) % N][(cx + x) % N] = tones[0]
                elif d < 2.2:
                    px[(cy + y) % N][(cx + x) % N] = tones[3]
                elif d < 3.0 and r.random() < 0.7:
                    px[(cy + y) % N][(cx + x) % N] = tones[1]
    for _ in range(4):
        y, x = r.randrange(N), r.randrange(N)
        for j in range(r.randrange(4, 12)):
            px[y][(x + j) % N] = sh(base, 0.45)
    return px


def ground_cover():
    # low leafy cover (moss, hedges, ferns - tinted green by the builder): small leaf clumps, each
    # lit on top and dark beneath, packed over a shadowed floor; near-neutral so the tint leads
    r = random.Random(22)
    base = (136, 129, 105)
    dark, mid, lit, tip = sh(base, 0.68), sh(base, 0.92), sh(base, 1.14), sh(base, 1.34)
    px = [[dark] * N for _ in range(N)]
    for _ in range(240):
        cx, cy = r.randrange(N), r.randrange(N)
        rad = r.choice([1.6, 2.0, 2.4, 2.8])
        for y in range(-3, 4):
            for x in range(-3, 4):
                d = math.hypot(x, y * 1.15)
                if d <= rad:
                    q = ((cy + y) % N, (cx + x) % N)
                    px[q[0]][q[1]] = lit if y < -rad * 0.3 else mid
        if r.random() < 0.5:
            px[(cy - int(rad)) % N][cx] = tip
    return px


def travertine():
    # travertine: layered bands of warm stone, darker seams between, pitted along the bands
    r = random.Random(23)
    base = (114, 89, 77)
    px = [[base] * N for _ in range(N)]
    y = 0
    k = 0
    while y < N:
        h = r.choice([5, 6, 7, 8, 9])
        tone = sh(base, [0.94, 1.04, 1.12, 0.98][k % 4])
        for yy in range(y, min(y + h, N)):
            for x in range(N):
                px[yy][x] = tone
        for x in range(N):
            if r.random() < 0.85:
                px[y % N][x] = sh(base, 0.72)
        y += h
        k += 1
    for _ in range(40):
        cx, cy = r.randrange(N), r.randrange(N)
        w = r.choice([1, 2, 2, 3])
        for j in range(w):
            px[cy][(cx + j) % N] = sh(base, 0.5)
        px[(cy - 1) % N][cx] = sh(base, 1.25)
    return px


def shingles():
    # roof shingles: rows 8 texels deep, each tile 6-9 across with a staggered joint, a lit top
    # edge, a shadow line under the row above, a little tone per tile
    r = random.Random(24)
    base = (178, 70, 32)
    px = [[base] * N for _ in range(N)]
    for row in range(N // 8):
        y0 = row * 8
        x = (row % 2) * 4 + r.randrange(0, 3)
        while x < N + 10:
            w = r.randrange(6, 10)
            k = r.choice([0.9, 1.0, 1.0, 1.08, 1.15])
            for yy in range(8):
                for xx in range(w):
                    c = sh(base, k * (1.22 if yy == 1 else (0.62 if yy == 0 else (0.88 if yy >= 6 else 1.0))))
                    px[(y0 + yy) % N][(x + xx) % N] = c
            for yy in range(1, 8):
                px[(y0 + yy) % N][x % N] = sh(base, 0.55)  # (the joint)
            x += w
    for _ in range(14):
        px[r.randrange(N)][r.randrange(N)] = sh(base, 0.5)
    return px


def main():
    save("wood/wood_2", wood())
    save("grass/ground_cover_2", ground_cover())
    save("rock/travertine", travertine())
    save("roof/red_shingles_1", shingles())
    print("wrote 4 to", LIB)


if __name__ == "__main__":
    main()
