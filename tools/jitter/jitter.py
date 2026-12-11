"""Movement jitter from tests/pixel/move_jitter.gd captures.

    jitter.py WALK_DIR STILL_DIR OUT_DIR [--block 4]

Each capture is reduced to art pixels (--block window pixels each: 4 for a 1280x720 window on a
2x display at 360 lines). Consecutive frames are lined up by the whole-pixel shift that best
matches them (the camera's scroll) and diffed: what's fixed to the world cancels. The walking
run's mean residual minus the still run's (animation: water, grass, flames, rain) is what moves
wrong as the camera moves - shaking props, effects drawn from a stale camera. The player (screen
middle) is masked. Writes heat.png (hot spots over the last frame) and report.txt (hot spots,
art-pixel boxes, strength); exits 1 when any spot is over --fail (default 0.06).
"""
import json
import os
import sys

import numpy as np
from PIL import Image


def load(d, block):
    names = sorted(f for f in os.listdir(d) if f.startswith("f_") and f.endswith(".png"))
    out = []
    for n in names:
        im = np.asarray(Image.open(os.path.join(d, n)).convert("RGB"), dtype=np.float32) / 255.0
        h, w = im.shape[0] // block * block, im.shape[1] // block * block
        im = im[:h, :w]
        # (an art pixel's middle: the screen layer draws each art pixel as a solid block)
        out.append(im[block // 2::block, block // 2::block])
    return out


def shift_of(a, b, keep, r=3):
    """The whole-pixel (dx, dy) that puts b's content where a's is (b moved by it); `keep` the
    pixels to judge by (not the player: the camera holds it still while the world scrolls)."""
    h, w = a.shape[:2]
    best, bs = None, (0, 0)
    m = r + 2
    ca = a[m:h - m, m:w - m]
    km = keep[m:h - m, m:w - m]
    for dy in range(-r, r + 1):
        for dx in range(-r, r + 1):
            cb = b[m + dy:h - m + dy, m + dx:w - m + dx]
            e = np.mean(np.abs(ca - cb).max(axis=2)[km])
            if best is None or e < best:
                best, bs = e, (dx, dy)
    return bs


def residual(frames, mask):
    acc = np.zeros(frames[0].shape[:2], np.float32)
    n = 0
    shifts = []
    for a, b in zip(frames, frames[1:]):
        dx, dy = shift_of(a, b, ~mask)
        shifts.append((dx, dy))
        h, w = a.shape[:2]
        r = np.zeros_like(acc)
        ys, ye = max(0, -dy), min(h, h - dy)
        xs, xe = max(0, -dx), min(w, w - dx)
        d = np.abs(a[ys:ye, xs:xe] - b[ys + dy:ye + dy, xs + dx:xe + dx]).max(axis=2)
        r[ys:ye, xs:xe] = d
        acc += r
        n += 1
    acc /= max(n, 1)
    acc[mask] = 0.0
    return acc, shifts


def blobs(m, thr):
    """Connected spots over thr: [(strength, x0, y0, x1, y1)] strongest first."""
    hot = m > thr
    seen = np.zeros_like(hot)
    out = []
    h, w = m.shape
    for y in range(h):
        for x in range(w):
            if not hot[y, x] or seen[y, x]:
                continue
            st = [(y, x)]
            seen[y, x] = True
            pts = []
            while st:
                cy, cx = st.pop()
                pts.append((cy, cx))
                for ny, nx in ((cy + 1, cx), (cy - 1, cx), (cy, cx + 1), (cy, cx - 1)):
                    if 0 <= ny < h and 0 <= nx < w and hot[ny, nx] and not seen[ny, nx]:
                        seen[ny, nx] = True
                        st.append((ny, nx))
            if len(pts) < 3:
                continue
            ys = [p[0] for p in pts]
            xs = [p[1] for p in pts]
            out.append((float(sum(m[p] for p in pts)), min(xs), min(ys), max(xs), max(ys)))
    out.sort(reverse=True)
    return out


def main(argv):
    walk_d, still_d, out_d = argv[1], argv[2], argv[3]
    block = int(argv[argv.index("--block") + 1]) if "--block" in argv else 4
    fail = float(argv[argv.index("--fail") + 1]) if "--fail" in argv else 0.06
    os.makedirs(out_d, exist_ok=True)
    walk = load(walk_d, block)
    still = load(still_d, block)
    h, w = walk[0].shape[:2]
    # (the player: held in the screen's middle by the camera)
    yy, xx = np.mgrid[0:h, 0:w]
    mask = (np.abs(xx - w / 2) < w * 0.07) & (np.abs(yy - h / 2) < h * 0.13)
    # (the screen's edges: new ground scrolling in has nothing to match)
    e = 8
    mask |= (xx < e) | (yy < e) | (xx >= w - e) | (yy >= h - e)
    rw, shifts = residual(walk, mask)
    rs, _ = residual(still, mask)
    # (a spot counts by how much more it moves while walking than standing; a little blur so a
    # one-pixel shake reads as a spot, not dust)
    diff = np.clip(rw - rs * 1.2, 0.0, None)
    k = np.ones((3, 3), np.float32) / 9.0
    pad = np.pad(diff, 1)
    sm = sum(pad[dy:dy + h, dx:dx + w] * k[dy, dx] for dy in range(3) for dx in range(3))
    spots = blobs(sm, 0.02)
    lines = ["camera scroll (art px/frame): %s" % sorted(set(shifts))[:8],
             "walking residual %.4f, still %.4f (mean over the picture)" % (rw.mean(), rs.mean())]
    worst = 0.0
    for s, x0, y0, x1, y1 in spots[:20]:
        peak = float(sm[y0:y1 + 1, x0:x1 + 1].max())
        worst = max(worst, peak)
        lines.append("spot peak %.3f  sum %.1f  art px x %d-%d y %d-%d" % (peak, s, x0, x1, y0, y1))
    lines.append("RESULT %s (worst %.3f, fail over %.3f)" % ("FAIL" if worst > fail else "PASS", worst, fail))
    open(os.path.join(out_d, "report.txt"), "w").write("\n".join(lines) + "\n")
    print("\n".join(lines))
    base = (walk[-1] * 0.55 * 255).astype(np.uint8)
    heat = np.clip(sm / max(fail, 1e-3), 0, 1)
    img = base.copy().astype(np.float32)
    img[..., 0] = np.clip(img[..., 0] + heat * 255, 0, 255)
    img[..., 1] = np.clip(img[..., 1] * (1 - heat * 0.6), 0, 255)
    img[..., 2] = np.clip(img[..., 2] * (1 - heat * 0.6), 0, 255)
    im = Image.fromarray(img.astype(np.uint8)).resize((w * 2, h * 2), Image.NEAREST)
    from PIL import ImageDraw
    d = ImageDraw.Draw(im)
    for s, x0, y0, x1, y1 in spots[:20]:
        d.rectangle((x0 * 2 - 3, y0 * 2 - 3, x1 * 2 + 4, y1 * 2 + 4), outline=(255, 255, 0))
    im.save(os.path.join(out_d, "heat.png"))
    return 1 if worst > fail else 0


if __name__ == "__main__":
    if len(sys.argv) < 4:
        print(__doc__)
        sys.exit(2)
    sys.exit(main(sys.argv))
