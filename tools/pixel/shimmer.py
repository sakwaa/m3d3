# shimmer.py DIR [skip]: per-frame motion-compensated change. Frames m_###.png; each 24x24 tile
# Frames from tests/pixel/pixel_shot.tscn MOTION=pan (--fixed-fps 60 as separate args); run with a python that has numpy (python3.12 here).
# of frame n matched to frame n-1 within +-6 px (best shift, own per tile: parallax ok); a pixel
# counts as changed if it differs (>12 in any channel) after its tile's best shift.
import sys, glob, numpy as np
from PIL import Image
fs = sorted(glob.glob(sys.argv[1] + "/m_*.png"))[int(sys.argv[2]) if len(sys.argv) > 2 else 10:]
def load(f):
    im = Image.open(f).convert("RGB")
    w, h = im.size
    return np.asarray(im.resize((w // 2, h // 2), Image.NEAREST)).astype(np.int16)
prev = load(fs[0]); out = []
T, R = 24, 6
for f in fs[1:]:
    cur = load(f); H, W, _ = cur.shape
    ch = 0; tot = 0
    for y in range(R, H - T - R, T):
        for x in range(R, W - T - R, T):
            a = cur[y:y+T, x:x+T]
            best = None
            for dy in range(-R, R + 1):
                for dx in range(-R, R + 1):
                    b = prev[y+dy:y+dy+T, x+dx:x+dx+T]
                    d = (np.abs(a - b).max(axis=2) > 12).sum()
                    if best is None or d < best: best = d
                    if best == 0: break
                if best == 0: break
            ch += best; tot += T * T
    out.append(ch / tot * 100); prev = cur
o = np.array(out)
print("%s mean %.3f%% p95 %.3f%% max %.3f%%" % (sys.argv[1].split('/')[-1], o.mean(), np.percentile(o, 95), o.max()))
