# shimmap.py DIR OUT.png: where pixels change after motion compensation (per-pixel best shift within its 12-tile), summed over frames, over the last frame.
import sys, glob, numpy as np
from PIL import Image
fs = sorted(glob.glob(sys.argv[1] + "/m_*.png"))[10:]
def load(f):
    a = np.asarray(Image.open(f).convert("RGB")).astype(np.int16)
    k = a.shape[0] / 360.0
    ys = (np.arange(int(a.shape[0] / k)) * k + k / 2).astype(int)
    xs = (np.arange(int(a.shape[1] / k)) * k + k / 2).astype(int)
    return a[ys][:, xs]
T, R = 12, 4
prev = load(fs[0]); acc = None
for f in fs[1:]:
    cur = load(f); H, W, _ = cur.shape
    h = (H - 2 * R) // T * T; w = (W - 2 * R) // T * T
    a = cur[R:R+h, R:R+w]
    best = None; bestmap = None
    for dy in range(-R, R + 1):
        for dx in range(-R, R + 1):
            m = (np.abs(a - prev[R+dy:R+dy+h, R+dx:R+dx+w]).max(axis=2) > 16)
            d = m.reshape(h // T, T, w // T, T).sum(axis=(1, 3))
            if best is None:
                best = d; bestmap = m.copy()
            else:
                better = d < best
                best = np.minimum(best, d)
                bm = np.repeat(np.repeat(better, T, 0), T, 1)
                bestmap[bm] = m[bm]
    acc = bestmap.astype(float) if acc is None else acc + bestmap
    prev = cur
base = cur[R:R+h, R:R+w].astype(float) * 0.45
heat = np.clip(acc / acc.max() * 3, 0, 1)
base[..., 0] = np.clip(base[..., 0] + heat * 255, 0, 255)
Image.fromarray(base.astype(np.uint8)).resize((w * 3, h * 3), Image.NEAREST).save(sys.argv[2])
