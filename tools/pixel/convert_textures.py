# Edge-preserving soften: dark joint lines (mortar, gaps) kept crisp; everything else smoothed
# by normalized convolution (wrapping, so tiles stay seamless). Grass / moss: blurred harder.
import sys, os, numpy as np
from PIL import Image
src, out = sys.argv[1:3]
def blur(a, sigma):
    r = int(np.ceil(sigma * 3)); k = np.exp(-0.5 * (np.arange(-r, r + 1) / sigma) ** 2); k /= k.sum()
    for ax in (0, 1):
        a = sum(w * np.roll(a, i - r, ax) for i, w in enumerate(k))
    return a
def median5(l):
    st = np.stack([np.roll(np.roll(l, dy, 0), dx, 1) for dy in range(-2, 3) for dx in range(-2, 3)])
    return np.median(st, 0)
for f in sorted(os.listdir(src)):
    a = np.asarray(Image.open(os.path.join(src, f)).convert('RGB')).astype(float) / 255
    organic = any(k in f for k in ('grass', 'moss', 'sand_', 'gravel', 'ground_cover', 'mud', 'earth'))
    if 'wood' in f:
        # grain runs along x: smoothed along it, kept across it
        r = a
        for i in range(3):
            r = (np.roll(r, 1, 1) + 2 * r + np.roll(r, -1, 1)) / 4
        res = r * 0.85 + blur(a, 0.7) * 0.15
        Image.fromarray((res.clip(0, 1) * 255 + 0.5).astype(np.uint8)).save(os.path.join(out, f))
        continue
    if organic:
        med = np.median(np.stack([np.roll(np.roll(a, dy, 0), dx, 1) for dy in (-1, 0, 1) for dx in (-1, 0, 1)]), 0)  # (specks out)
        res = blur(med, 2.2)
        m = res.reshape(-1, 3).mean(0); res = m + (res - m) * 1.1  # (large soft patches)
        g = res @ [0.299, 0.587, 0.114]; res = g[..., None] + (res - g[..., None]) * 1.25  # (richer green)
    else:
        l = a @ [0.299, 0.587, 0.114]
        rng = l.max() - l.min() + 1e-3
        lines = (l < median5(l) - 0.144 * rng) | (l < l.min() + 0.22 * rng)
        # (lone line texels - specks, not joints - dropped)
        nb = sum(np.roll(np.roll(lines, dy, 0), dx, 1).astype(int) for dy in (-1, 0, 1) for dx in (-1, 0, 1)) - lines
        lines = (lines & (nb >= 2)).astype(float)
        keep = 1.0 - lines
        sm = blur(a * keep[..., None], 1.6) / np.maximum(blur(keep, 1.6)[..., None], 1e-3)
        ln = blur(a * lines[..., None], 1.0) / np.maximum(blur(lines, 1.0)[..., None], 1e-3)
        res = np.where(lines[..., None] > 0.5, ln * 0.92, sm)
        # bevel per block: lit just under a joint above / right of one to the left, shaded
        # just over a joint below / left of one to the right (image rows run down = world down)
        L = lines > 0.5
        up, dn = np.roll(L, 1, 0), np.roll(L, -1, 0)
        lf, rt = np.roll(L, 1, 1), np.roll(L, -1, 1)
        k = np.ones(L.shape)
        k = np.where(~L & up, k * 1.2, k)
        k = np.where(~L & lf, k * 1.08, k)
        k = np.where(~L & dn, k * 0.8, k)
        k = np.where(~L & rt, k * 0.9, k)
        res = res * k[..., None]
        print(f, "line share %.2f" % lines.mean())
    TINT = {'block_1': (196, 176, 140), 'brick_3': (206, 188, 152), 'block_5': (190, 172, 138), 'stone_blocks_granite': (198, 178, 142)}
    for key, col in TINT.items():
        if f.startswith(key + '__'):
            lum = res @ [0.299, 0.587, 0.114]; lum = 1 + (lum / lum.mean() - 1) * 1.5
            res = np.clip(lum[..., None] * np.array(col) / 255, 0, 1)
    Image.fromarray((res.clip(0, 1) * 255 + 0.5).astype(np.uint8)).save(os.path.join(out, f))
