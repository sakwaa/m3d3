"""Pixel-art ground tiles for the pixel rooms (game/pixel/textures/ground/ and grass/).

The ground images the builder leans on are lawn / earth / sand photos shrunk to 64 x 64: every
pebble and grain averaged away, so in game - one texel per game pixel - they read as smooth
brown or tan. These are drawn on the texel grid instead, each in its original's own middle
colour (so the builder's tints and a room's grade land the same), with the tones spread wider
and every mark at least two texels wide (the pixel stage's clean-up takes a lone texel back to
its neighbours) and two rows tall on a row pair (flat ground averages each pair of rows along
the view's depth - n64/pixel_art/ground_texel_half):
  - earth (brown_earth_2, brown_earth_1, dirt_ground): dithered patches, pebbles lit on top and
    shadowed under, short cracks, darker damp hollows
  - sand (sand_2, sand_beach, sand_3): low patches and a sparse grain speckle
  - rippled sand (sand_ripples): wavy bands - a lit crest, a shadowed trough
  - meadow (grass_meadow): the grass tile (grass.py) in the meadow's yellower green
Written beside the originals as <name>_px.png - the originals are left alone. 64 x 64, tiling.

    python3 tools/pixel_textures/ground.py

Try them in a room without rebaking: tests/tmp/tex_swap.gd (SWAP="ground/brown_earth_2=ground/brown_earth_2_px;...").
"""
import math
import random
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import grass as G  # noqa: E402

from PIL import Image  # noqa: E402

ROOT = Path(__file__).resolve().parents[2] / "game/pixel/textures"
SIZE = G.SIZE
BAYER = G.BAYER


def tones(mid, spread=1.0):
    """Five tones round an original's middle colour: deep, dark, mid, light, highlight."""
    ks = [0.68, 0.84, 1.0, 1.14, 1.3]
    return [tuple(max(0, min(255, round(c * (1.0 + (k - 1.0) * spread)))) for c in mid) for k in ks]


def base_field(rnd, T, patch_cells, detail_cells, contrast):
    big = G.field(rnd, patch_cells)
    small = G.field(rnd, detail_cells)
    img = [[T[2]] * SIZE for _ in range(SIZE)]
    steps = [T[1], T[2], T[3]]
    for y in range(SIZE):
        for x in range(SIZE):
            v = (big[y][x] * 0.7 + small[y][x] * 0.3 - 0.5) * contrast + 0.5
            t = v * 3.0 + (BAYER[y % 4][x % 4] + 0.5) / 16.0 * 0.6 - 0.3
            img[y][x] = steps[max(0, min(2, int(t)))]
    return img, big


def to_image(img):
    out = Image.new("RGB", (SIZE, SIZE))
    out.putdata([c for row in img for c in row])
    return out


def earth(mid, seed, pebbles=40, cracks=10, hollows=5, patch_cells=4, detail_cells=9, contrast=1.1, spread=1.0):
    rnd = random.Random(seed)
    T = tones(mid, spread)
    img, big = base_field(rnd, T, patch_cells, detail_cells, contrast)

    def put(x, y, c):
        img[y % SIZE][x % SIZE] = c

    def put2(x, y, c):
        # (two rows, on a row pair: flat ground averages each pair of rows along the view's
        # depth - ground_texel_half - so a one-row mark over a one-row shadow came out mid)
        y0 = y - y % 2
        put(x, y0, c)
        put(x, y0 + 1, c)

    # damp hollows: a few dark blots, dithered round the edge
    for _ in range(hollows):
        cx, cy = rnd.randrange(SIZE), rnd.randrange(SIZE)
        r = rnd.uniform(2.5, 4.5)
        for dy in range(-5, 6):
            for dx in range(-6, 7):
                d = math.hypot(dx * 0.85, dy) / r
                if d < 1.0 and (d < 0.7 or BAYER[(cy + dy) % 4][(cx + dx) % 4] < 8):
                    put(cx + dx, cy + dy, T[1] if d > 0.5 else T[0])
    # cracks: short dark runs, two texels at least, now and then a kink (a row pair down)
    for _ in range(cracks):
        x, y = rnd.randrange(SIZE), rnd.randrange(SIZE)
        n = rnd.randint(3, 6)
        dy = 0
        for i in range(n):
            put2(x + i, y + dy, T[0])
            if rnd.random() < 0.25:
                dy += rnd.choice([-2, 2])
    # pebbles: two or three texels wide, a lit row pair over a shadowed one
    for _ in range(pebbles):
        x, y = rnd.randrange(SIZE), rnd.randrange(SIZE)
        w = rnd.choice([2, 2, 3])
        for i in range(w):
            put2(x + i, y, T[4] if i < w - 1 else T[3])
            put2(x + i, y + 2, T[0] if rnd.random() < 0.7 else T[1])
    return to_image(img)


def sand(mid, seed, grains=90, stones=4, patch_cells=3, detail_cells=8, contrast=0.8, spread=0.8):
    rnd = random.Random(seed)
    T = tones(mid, spread)
    img, big = base_field(rnd, T, patch_cells, detail_cells, contrast)

    def put(x, y, c):
        img[y % SIZE][x % SIZE] = c

    def put2(x, y, c):
        y0 = y - y % 2  # (a row pair: see earth)
        put(x, y0, c)
        put(x, y0 + 1, c)

    # grain: two-texel flecks on a row pair, light ones over the light patches, dark over the dark
    for _ in range(grains):
        x, y = rnd.randrange(SIZE), rnd.randrange(SIZE)
        c = T[4] if big[y][x] > 0.5 else T[0]
        put2(x, y, c)
        if rnd.random() < 0.4:
            put2(x + 1, y, c)
    for _ in range(stones):
        x, y = rnd.randrange(SIZE), rnd.randrange(SIZE)
        put2(x, y, T[4])
        put2(x + 1, y, T[3])
        put2(x, y + 2, T[0])
        put2(x + 1, y + 2, T[0])
    return to_image(img)


def ripples(mid, seed, bands=4, wobble=2.2, spread=1.0):
    rnd = random.Random(seed)
    T = tones(mid, spread)
    wav = G.field(rnd, 4)
    img = [[T[2]] * SIZE for _ in range(SIZE)]
    for y in range(SIZE):
        for x in range(SIZE):
            # a band's phase: rows plus a slow sideways wave (tiling: whole sine periods)
            ph = (y + wobble * math.sin(2 * math.pi * x / SIZE * 2) + (wav[y][x] - 0.5) * 3.0) / SIZE * bands
            f = ph - math.floor(ph)
            # crest lit, its lee in shadow, the flat between in the middle tones (stepped)
            if f < 0.12:
                c = T[4]
            elif f < 0.24:
                c = T[3]
            elif f < 0.34:
                c = T[0]
            elif f < 0.5:
                c = T[1] if BAYER[y % 4][x % 4] < 10 else T[2]
            else:
                c = T[2] if BAYER[y % 4][x % 4] < 12 else T[3]
            img[y][x] = c
    out = img

    def put(x, y, c):
        out[y % SIZE][x % SIZE] = c

    for _ in range(30):
        x, y = rnd.randrange(SIZE), rnd.randrange(SIZE)
        put(x, y, T[1])
        put(x + 1, y, T[1])
    return to_image(out)


def meadow(mid, seed):
    T = tones(mid, 1.0)
    saved = (G.DEEP, G.DARK, G.MID, G.LIGHT, G.TIP)
    G.DEEP, G.DARK, G.MID, G.LIGHT, G.TIP = T[0], T[1], T[2], T[3], T[4]
    try:
        return G.grass(seed=seed, patch_cells=3, detail_cells=7, tufts=170, flecks=14, flowers=3, contrast=1.35)
    finally:
        G.DEEP, G.DARK, G.MID, G.LIGHT, G.TIP = saved


def mid_of(name):
    im = Image.open(ROOT / (name + ".png")).convert("RGB")
    px = sorted(im.getdata(), key=lambda c: 0.299 * c[0] + 0.587 * c[1] + 0.114 * c[2])
    return px[len(px) // 2]


TILES = {
    "ground/brown_earth_2": lambda m: earth(m, 5),
    "ground/brown_earth_1": lambda m: earth(m, 9, pebbles=30, cracks=14, hollows=3, contrast=1.0),
    "ground/dirt_ground": lambda m: earth(m, 13, pebbles=50, cracks=8, hollows=6, contrast=1.2),
    "ground/sand_2": lambda m: sand(m, 17),
    "ground/sand_ripples": lambda m: ripples(m, 21),
    "grass/grass_meadow": lambda m: meadow(m, 37),
    "ground/sand_beach": lambda m: sand(m, 41, grains=110, stones=6),
    "ground/sand_3": lambda m: sand(m, 43, grains=80, stones=3, contrast=0.9),
}


def main():
    for name, make in TILES.items():
        path = ROOT / (name + "_px.png")
        make(mid_of(name)).save(path)
        print("wrote", path)


if __name__ == "__main__":
    main()
