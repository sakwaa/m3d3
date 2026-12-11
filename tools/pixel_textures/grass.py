"""Pixel-art grass tiles for the pixel rooms' grass cap (game/pixel/textures/grass/).

The cap's image, 157_green_grass, is a lawn photo shrunk to 64 x 64: every blade averaged away,
so in game - one texel per game pixel - the grass reads as blurred green. These are drawn on the
texel grid instead, in the photo's own greens (so a room's tint and grade land the same):
  - patches: a tiling low-frequency field in three tones, stepped with an ordered dither at the
    edges (no soft gradients)
  - blades: small tufts - a clump or a V, lit tips over dark roots, never under two texels wide
    (the pixel stage's clean-up takes a lone texel back to its neighbours)
  - flecks: a few short runs of earth, and now and then a pale flower head
64 x 64, tiling both ways. The original is left alone; the variants are written beside it:

    python3 tools/pixel_textures/grass.py            (writes grass_px_a/b/c.png)

Try one in a room without rebaking: tests/tmp/cap_swap.gd (CAP=grass/grass_px_a).
"""
import math
import random
from pathlib import Path

from PIL import Image

OUT = Path(__file__).resolve().parents[2] / "game/pixel/textures/grass"
SIZE = 64

# (the photo's greens - its middle sampled off 157_green_grass - spread wider: the room's grade
# and the pixel stage's clean-up flattened the photo's own narrow range back to one green)
DEEP = (70, 94, 32)
DARK = (94, 119, 40)
MID = (114, 139, 49)
LIGHT = (136, 156, 60)
TIP = (166, 176, 80)
EARTH = (112, 98, 60)
FLOWER = (214, 206, 150)

BAYER = [[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]


def field(rnd, cells):
    """A tiling value-noise field over SIZE (cells per side), smoothstepped, 0..1."""
    g = [[rnd.random() for _ in range(cells)] for _ in range(cells)]
    out = [[0.0] * SIZE for _ in range(SIZE)]
    for y in range(SIZE):
        for x in range(SIZE):
            fx = x / SIZE * cells
            fy = y / SIZE * cells
            x0 = int(fx) % cells
            y0 = int(fy) % cells
            x1 = (x0 + 1) % cells
            y1 = (y0 + 1) % cells
            tx = fx - int(fx)
            ty = fy - int(fy)
            tx = tx * tx * (3 - 2 * tx)
            ty = ty * ty * (3 - 2 * ty)
            a = g[y0][x0] + (g[y0][x1] - g[y0][x0]) * tx
            b = g[y1][x0] + (g[y1][x1] - g[y1][x0]) * tx
            out[y][x] = a + (b - a) * ty
    return out


def grass(seed, patch_cells=4, detail_cells=9, tufts=150, flecks=10, flowers=2, contrast=1.0):
    rnd = random.Random(seed)
    big = field(rnd, patch_cells)
    small = field(rnd, detail_cells)
    img = [[MID] * SIZE for _ in range(SIZE)]
    tones = [DARK, MID, LIGHT]
    for y in range(SIZE):
        for x in range(SIZE):
            v = (big[y][x] * 0.7 + small[y][x] * 0.3 - 0.5) * contrast + 0.5
            # three tones, the steps dithered across a narrow band (pixel-art ramps, no blur)
            t = v * 3.0 + (BAYER[y % 4][x % 4] + 0.5) / 16.0 * 0.6 - 0.3
            img[y][x] = tones[max(0, min(2, int(t)))]

    def put(x, y, c):
        img[y % SIZE][x % SIZE] = c

    # tufts: a dark root under a blade or a V, the tip lit - more of them in the lighter patches
    for _ in range(tufts):
        x = rnd.randrange(SIZE)
        y = rnd.randrange(SIZE)
        if rnd.random() > 0.35 + big[y][x] * 0.6:
            continue
        kind = rnd.random()
        # (every mark at least two texels wide: the pixel stage's clean-up takes a lone texel
        # back to its neighbours' colour)
        if kind < 0.45:
            # a clump: two blades side by side, lit tips over dark roots
            put(x, y + 1, DEEP)
            put(x + 1, y + 1, DEEP)
            put(x, y, LIGHT)
            put(x + 1, y, TIP)
        elif kind < 0.85:
            # a V: a dark root pair, the two blades splayed and lit
            put(x, y + 1, DEEP)
            put(x + 1, y + 1, DARK)
            put(x - 1, y, LIGHT)
            put(x + 2, y, LIGHT)
            put(x - 1, y - 1, TIP)
            put(x + 2, y - 1, TIP)
        else:
            # a shadowed hollow: a short dark run
            put(x, y, DEEP)
            put(x + 1, y, DEEP)
            put(x + 2, y, DARK)
    for _ in range(flecks):
        x = rnd.randrange(SIZE)
        y = rnd.randrange(SIZE)
        put(x, y, EARTH)
        put(x + 1, y, EARTH)
    for _ in range(flowers):
        x = rnd.randrange(SIZE)
        y = rnd.randrange(SIZE)
        put(x, y, FLOWER)
        put(x + 1, y, FLOWER)
        put(x, y + 1, DARK)
    out = Image.new("RGB", (SIZE, SIZE))
    out.putdata([c for row in img for c in row])
    return out


VARIANTS = {
    # close to the photo's look: soft patches, a light scatter of blades
    "grass_px_a": dict(seed=11, patch_cells=4, detail_cells=9, tufts=110, flecks=8, flowers=1, contrast=0.9),
    # more blades: a lawn that reads as grass up close
    "grass_px_b": dict(seed=23, patch_cells=4, detail_cells=11, tufts=220, flecks=10, flowers=2, contrast=1.0),
    # clumpier: bigger patches, stronger steps, a meadow
    "grass_px_c": dict(seed=37, patch_cells=3, detail_cells=7, tufts=170, flecks=14, flowers=3, contrast=1.35),
}


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    for name, kw in VARIANTS.items():
        path = OUT / (name + ".png")
        grass(**kw).save(path)
        print("wrote", path)


if __name__ == "__main__":
    main()
