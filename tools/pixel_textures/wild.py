"""Pixel textures for the wild (references/style/nausicaa_study.md): soft, furred, pale living
things against dark ground. Drawn on the texel grid (one texel = one game pixel), 32 x 32,
tiling. Written to game/pixel/textures/wild/.

    python3 tools/pixel_textures/wild.py
"""
import math
import random
from pathlib import Path

from PIL import Image

OUT = Path(__file__).resolve().parents[2] / "game/pixel/textures/wild"
N = 32


def clamp(c):
    return tuple(max(0, min(255, round(v))) for v in c)


def mix(a, b, t):
    return clamp(tuple(x + (y - x) * t for x, y in zip(a, b)))


def save(name, px):
    im = Image.new("RGB", (N, N))
    im.putdata([px[y][x] for y in range(N) for x in range(N)])
    im.save(OUT / f"{name}.png")


def speckle(base, light, dark, seed, p_light=0.18, p_dark=0.14, clump=True):
    """A furred surface: base with scattered light and dark texels, clumped in short runs."""
    r = random.Random(seed)
    px = [[base] * N for _ in range(N)]
    for y in range(N):
        for x in range(N):
            v = r.random()
            if v < p_light:
                px[y][x] = light
                if clump and r.random() < 0.5:
                    px[(y + 1) % N][x] = light
            elif v < p_light + p_dark:
                px[y][x] = dark
    return px


def stalk():
    # pale grey-white, faint vertical fibres, a darker ring every ~10 texels
    r = random.Random(1)
    base, fib, ring = (196, 204, 200), (172, 182, 182), (148, 158, 162)
    px = [[base] * N for _ in range(N)]
    for x in range(N):
        if r.random() < 0.3:
            for y in range(N):
                px[y][x] = fib
    for y in (5, 16, 27):
        for x in range(N):
            if r.random() < 0.8:
                px[y][x] = ring
    return px


def cap():
    # top of a cap: grey-teal, pale flecks, a few dark pits
    px = speckle((112, 146, 142), (164, 190, 182), (78, 104, 104), 2, 0.16, 0.08)
    r = random.Random(3)
    for _ in range(6):
        x, y = r.randrange(N), r.randrange(N)
        for dx, dy in ((0, 0), (1, 0), (0, 1), (1, 1)):
            px[(y + dy) % N][(x + dx) % N] = (60, 82, 86)
    return px


def gills():
    # the underside: pale lilac-white lines (it glows at night)
    px = [[(176, 178, 200)] * N for _ in range(N)]
    for x in range(0, N, 3):
        for y in range(N):
            px[y][x] = (138, 140, 170)
    return px


def spore():
    # a spore head: near-white fluff, pale blue shadow texels
    return speckle((226, 230, 238), (250, 250, 252), (182, 192, 214), 4, 0.25, 0.2)


def cushion():
    # furred mound: moss teal, pale tips, dark hollows
    return speckle((74, 108, 96), (122, 156, 138), (46, 68, 64), 5, 0.22, 0.2)


def floor():
    # wild floor: dark teal-brown with pale spore flecks
    px = speckle((52, 62, 58), (82, 98, 92), (36, 42, 42), 6, 0.12, 0.22)
    r = random.Random(7)
    for _ in range(10):
        px[r.randrange(N)][r.randrange(N)] = (178, 190, 200)
    return px


def pad():
    # a lace-holed pad: pale sage, round dark pits with a lit rim
    base, rim, hole = (150, 182, 168), (186, 210, 196), (52, 74, 72)
    px = [[base] * N for _ in range(N)]
    r = random.Random(8)
    for _ in range(9):
        cx, cy, rad = r.randrange(N), r.randrange(N), r.choice([1.2, 1.6, 2.2])
        for y in range(N):
            for x in range(N):
                dx = min(abs(x - cx), N - abs(x - cx))
                dy = min(abs(y - cy), N - abs(y - cy))
                d = math.hypot(dx, dy)
                if d <= rad:
                    px[y][x] = hole
                elif d <= rad + 1.0 and px[y][x] == base:
                    px[y][x] = rim
    return px


def coral():
    # spiny fans: dark red with pinker tips
    return speckle((128, 46, 50), (176, 82, 88), (82, 26, 34), 9, 0.15, 0.18)


def violet():
    return speckle((92, 70, 128), (138, 112, 170), (58, 42, 86), 10, 0.15, 0.18)


def shell():
    # weathered made metal under growth: grey-brown plates, rust streaks, pale lichen
    px = speckle((96, 92, 86), (128, 122, 112), (66, 60, 56), 11, 0.1, 0.12)
    r = random.Random(12)
    for _ in range(5):
        x = r.randrange(N)
        y0 = r.randrange(N)
        for j in range(r.randrange(4, 12)):
            px[(y0 + j) % N][x] = (122, 72, 46)
    for _ in range(14):
        px[r.randrange(N)][r.randrange(N)] = (170, 186, 176)
    return px


def cap_brown():
    # a domed cap's top (spore_ref_1): grey-brown, felted, pale flecks
    return speckle((128, 112, 98), (160, 146, 130), (98, 84, 74), 14, 0.18, 0.14)


def gills_warm():
    # the gill band under a cap's rim, backlit: warm cream-orange, darker radial lines (vertical
    # here - the band is a cap's side)
    px = [[(236, 176, 104)] * N for _ in range(N)]
    for x in range(0, N, 2):
        for y in range(N):
            px[y][x] = (206, 120, 62)
    return px


def cone():
    # a conical cap (spore_ref_2): brown, a lighter streak here and there
    return speckle((126, 86, 62), (164, 124, 94), (96, 62, 46), 15, 0.14, 0.12)


def root():
    # a mycelium-bound root chunk: dark earth, pale thread runs across it
    r = random.Random(16)
    px = speckle((54, 44, 38), (72, 60, 50), (36, 30, 26), 16, 0.15, 0.2)
    for _ in range(10):
        x, y = r.randrange(N), r.randrange(N)
        for j in range(r.randrange(5, 14)):
            px[y % N][(x + j) % N] = (176, 168, 150)
            if r.random() < 0.3:
                y += r.choice([-1, 1])
    return px


def bark_dark():
    # an old dark log: near-black brown, grain streaks, a few warm splits
    r = random.Random(17)
    px = [[(44, 32, 28)] * N for _ in range(N)]
    for _ in range(26):
        x, y = r.randrange(N), r.randrange(N)
        c = (70, 52, 40) if r.random() < 0.8 else (122, 82, 52)
        for j in range(r.randrange(3, 10)):
            px[y][(x + j) % N] = c
    return px


def white_sand():
    # the clean layer's sand: near-white, cool, bright flecks, faint ripple lines
    px = speckle((214, 214, 208), (240, 241, 238), (190, 192, 188), 18, 0.12, 0.1)
    for y in range(0, N, 7):
        for x in range(N):
            if math.sin(x * 0.35 + y) > 0.2:
                px[(y + (x // 9) % 2) % N][x] = (196, 198, 194)
    return px


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    for name, fn in [("stalk", stalk), ("cap", cap), ("gills", gills), ("spore", spore), ("cushion", cushion),
                     ("floor", floor), ("pad", pad), ("coral", coral), ("violet", violet), ("shell", shell),
                     ("cap_brown", cap_brown), ("gills_warm", gills_warm), ("cone", cone), ("root", root), ("bark_dark", bark_dark), ("white_sand", white_sand)]:
        save(name, fn())
    print("wrote", OUT)


if __name__ == "__main__":
    main()
