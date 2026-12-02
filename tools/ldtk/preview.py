"""A fast look at a map without building it: an isometric draft from the game's default camera
(n64/pixel_art/pitch 30, from the south-east - the plan's south faces it), plain blocks coloured
by ground look, houses as boxes, props and set pieces marked - and a visibility check: from each
of the four camera turns, which important things (exits, ladders, stairs, doors, chests, the
spawn) end up behind something taller. Warnings are listed and ringed in red on the draft.

  python3 tools/ldtk/preview.py gorge            -> <plan>_iso.png beside the plan JSON
  python3 tools/ldtk/preview.py gorge --all-yaws -> one draft per camera turn
"""
import json, math, os, sys
from PIL import Image, ImageDraw

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import catalog as C
import assets

TAN = math.tan(math.radians(30.0))
S = 14  # pixels per metre on screen
STOREY = 2.2
LOOK_RGB = {l[0]: assets.swatch(l).resize((1, 1), Image.BOX).getpixel((0, 0)) for l in C.LOOKS}
YAWS = {"se": (1, 1), "sw": (-1, 1), "nw": (-1, -1), "ne": (1, -1)}  # (camera side, plan x / z)


def _in(r, x, z):
    return r[0] <= x <= r[2] and r[1] <= z <= r[3]


def grid(plan):
    w, d = plan["size"]
    H = [[0.0] * w for _ in range(d)]
    L = [["grass"] * w for _ in range(d)]
    for j in range(d):
        for i in range(w):
            x, z = -w / 2 + i + 0.5, -d / 2 + j + 0.5
            for g in plan["ground"]:
                if _in(g["rect"], x, z):
                    H[j][i], L[j][i] = float(g["y"]), g["look"]
            for s in plan.get("steps", []):
                if _in(s["rect"], x, z):
                    H[j][i] = float(s["from_y"])
    return H, L


def blockers(plan, H):
    """Height of whatever stands on each tile: the ground, or a house / wall over it."""
    w, d = plan["size"]
    B = [row[:] for row in H]
    for h in plan.get("houses", []):
        r = h["rect"]
        top = float(h.get("base_y", 0)) + int(h["storeys"]) * STOREY + (0.0 if h["roof"] in ("flat", "none", "terrace") else 1.4)
        for j in range(d):
            for i in range(w):
                if _in(r, -w / 2 + i + 0.5, -d / 2 + j + 0.5):
                    B[j][i] = max(B[j][i], top)
    for wl in plan.get("walls", []):
        r = wl["rect"]
        top = float(wl.get("y0", 0)) + float(wl["h"])
        for j in range(d):
            for i in range(w):
                x, z = -w / 2 + i + 0.5, -d / 2 + j + 0.5
                if r[0] - 0.5 <= x <= r[2] + 0.5 and r[1] - 0.5 <= z <= r[3] + 0.5:
                    B[j][i] = max(B[j][i], top)
    return B


def important(plan):
    """[(label, x, z, y)] of what the player must be able to see."""
    out = []
    for e in plan.get("exits", []):
        out.append(("exit to " + e["to"], e["at"][0], e["at"][1], None))
    out.append(("spawn", plan["spawn"][0], plan["spawn"][1], None))
    for f in plan.get("features", []):
        if f["kind"] in ("ladder",):
            out.append(("ladder", f["at"][0], f["at"][1], f.get("y")))
    for p in plan.get("props", []):
        if p["kind"] == "chest":
            at = p.get("at") or [(p["rect"][0] + p["rect"][2]) / 2, (p["rect"][1] + p["rect"][3]) / 2]
            out.append(("chest", at[0], at[1], p.get("y")))
    for h in plan.get("houses", []):
        dr = h["door"]
        # (just outside the door, checked only from cameras on its side - from behind, its own
        # house hides it, as it should)
        o = {"n": (0, -1), "s": (0, 1), "e": (1, 0), "w": (-1, 0)}[dr[2]]
        out.append(("door", float(dr[0]) + o[0] * 0.7, float(dr[1]) + o[1] * 0.7, float(h.get("base_y", 0)), o))
    for s in plan.get("steps", []):
        r = s["rect"]
        out.append(("stairs", (r[0] + r[2]) / 2, (r[1] + r[3]) / 2, s["from_y"]))
    return out


def hidden(plan, H, B, yaw):
    """The important things that something taller stands in front of, from camera side `yaw`."""
    w, d = plan["size"]
    sx, sz = YAWS[yaw]
    n = math.hypot(sx, sz)
    dx, dz = sx / n, sz / n  # towards the camera, level
    res = []
    for it in important(plan):
        label, x, z, y = it[:4]
        if len(it) > 4 and it[4][0] * dx + it[4][1] * dz <= 0.0:
            continue  # (a door facing away from this camera)
        i, j = min(w - 1, max(0, int(x + w / 2))), min(d - 1, max(0, int(z + d / 2)))
        y0 = (H[j][i] if y is None else float(y)) + 0.9  # (its middle, a character's chest)
        t = 0.5
        while t < 40.0:
            px, pz = x + dx * t, z + dz * t
            ii, jj = int(px + w / 2), int(pz + d / 2)
            if not (0 <= ii < w and 0 <= jj < d):
                break
            if B[jj][ii] > y0 + t * TAN + 0.2:
                res.append((label, x, z))
                break
            t += 0.25
    return res


def draft(plan, yaw="se"):
    H, L = grid(plan)
    B = blockers(plan, H)
    w, d = plan["size"]
    sx, sz = YAWS[yaw]
    # (screen: across the view right, into the view up; plan turned so the camera side is south-east)

    def rot(x, z):
        return (x * sx + z * sz, -x * sz + z * sx) if False else (x, z)

    def P(x, z, y):
        # rotate the plan so the camera's side comes to the bottom-right
        ax, az = x * sx, z * sz
        X = (ax - az) * S * 0.866 * (1 if sx * sz > 0 else 1)
        Y = (ax + az) * S * 0.5 - y * S * 0.9
        return (X, Y)

    lo = min(min(r) for r in H) - 1.0
    hi = max(max(r) for r in B) + 5.0
    corners = [P(x, z, y) for x in (-w / 2, w / 2) for z in (-d / 2, d / 2) for y in (lo, hi)]
    minx = min(c[0] for c in corners) - 20
    maxx = max(c[0] for c in corners) + 20
    miny = min(c[1] for c in corners) - 20
    maxy = max(c[1] for c in corners) + 20
    im = Image.new("RGB", (int(maxx - minx), int(maxy - miny)), (24, 28, 26))
    dr = ImageDraw.Draw(im)

    def Q(x, z, y):
        p = P(x, z, y)
        return (p[0] - minx, p[1] - miny)

    def shade(c, k):
        return tuple(max(0, min(255, int(v * k))) for v in c)

    def prism(x0, z0, x1, z1, yb, yt, col, top=None):
        # (the three faces the camera sees: the top, and the two facing it)
        ex = x1 if sx > 0 else x0
        ez = z1 if sz > 0 else z0
        fx = [(ex, z0), (ex, z1)]
        fz = [(x0, ez), (x1, ez)]
        dr.polygon([Q(fx[0][0], fx[0][1], yb), Q(fx[1][0], fx[1][1], yb), Q(fx[1][0], fx[1][1], yt), Q(fx[0][0], fx[0][1], yt)], fill=shade(col, 0.62))
        dr.polygon([Q(fz[0][0], fz[0][1], yb), Q(fz[1][0], fz[1][1], yb), Q(fz[1][0], fz[1][1], yt), Q(fz[0][0], fz[0][1], yt)], fill=shade(col, 0.78))
        dr.polygon([Q(x0, z0, yt), Q(x1, z0, yt), Q(x1, z1, yt), Q(x0, z1, yt)], fill=top or col)

    items = []
    for j in range(d):
        for i in range(w):
            x0, z0 = -w / 2 + i, -d / 2 + j
            look = L[j][i]
            y = H[j][i]
            col = LOOK_RGB.get(look, (150, 150, 150))
            if look in C.WATER_LOOKS or (y < 0 and look in ("sand", "water")):
                col = LOOK_RGB["water"]
            items.append(((x0 + 0.5) * sx + (z0 + 0.5) * sz, 0, ("tile", x0, z0, y, col)))
    for h in plan.get("houses", []):
        r = h["rect"]
        base = float(h.get("base_y", 0))
        top = base + int(h["storeys"]) * STOREY
        cx, cz = (r[0] + r[2]) / 2, (r[1] + r[3]) / 2
        wall = (225, 215, 195) if h.get("look", "plaster") in ("plaster", "lime", "adobe", "bay") else (165, 165, 160)
        items.append((max(r[0] * sx, r[2] * sx) + max(r[1] * sz, r[3] * sz) - 0.01, 1, ("house", r, base, top, wall, h["roof"])))
    for p in plan.get("props", []):
        at = p.get("at") or [(p["rect"][0] + p["rect"][2]) / 2, (p["rect"][1] + p["rect"][3]) / 2]
        items.append((at[0] * sx + at[1] * sz + 0.3, 2, ("prop", at[0], at[1], float(p.get("y", 0)), p["kind"])))
    for f in plan.get("features", []):
        r = f.get("rect")
        if r and (abs(r[0]) > w / 2 + 1 or abs(r[1]) > d / 2 + 1):
            continue  # (the forests out past the map)
        at = f.get("at") or [(r[0] + r[2]) / 2, (r[1] + r[3]) / 2]
        items.append((at[0] * sx + at[1] * sz + 0.4, 3, ("feature", f, at)))
    items.sort(key=lambda t: (t[0], t[1]))
    for _, _, it in items:
        if it[0] == "tile":
            _, x0, z0, y, col = it
            prism(x0, z0, x0 + 1, z0 + 1, lo, y, col)
        elif it[0] == "house":
            _, r, base, top, wall, roof = it
            prism(r[0], r[1], r[2], r[3], base, top, wall, top=(170, 85, 60) if roof not in ("flat", "none", "terrace") else shade(wall, 0.9))
        elif it[0] == "prop":
            _, x, z, y, kind = it
            tall = kind in ("tree", "willow", "pine", "palm", "deadtree")
            col = C.PROP_COLOURS.get(kind, (200, 190, 140))
            a, b = Q(x, z, y), Q(x, z, y + (4.5 if tall else 0.9))
            rad = S * (1.3 if tall else 0.3)
            if tall:
                dr.line([a, (a[0], a[1] - S * 1.2)], fill=(90, 60, 40), width=3)
                dr.ellipse([b[0] - rad, b[1] - rad * 0.8, b[0] + rad, b[1] + rad * 0.8], fill=col, outline=shade(col, 0.6))
            else:
                dr.ellipse([b[0] - rad, b[1] - rad, b[0] + rad, b[1] + rad], fill=col, outline=(30, 30, 30))
        else:
            _, f, at = it
            y = float(f.get("y", 0))
            r = f.get("rect")
            if r:
                pts = [Q(r[0], r[1], y + 0.05), Q(r[2], r[1], y + 0.05), Q(r[2], r[3], y + 0.05), Q(r[0], r[3], y + 0.05)]
                dr.polygon(pts, outline=(120, 190, 255))
            c = Q(at[0], at[1], y + 0.6)
            dr.text((c[0] - 10, c[1] - 6), f["kind"][:8], fill=(170, 220, 255))
    warns = hidden(plan, H, B, yaw)
    for label, x, z in warns:
        c = Q(x, z, 1.0)
        dr.ellipse([c[0] - 14, c[1] - 14, c[0] + 14, c[1] + 14], outline=(255, 50, 40), width=3)
    for e in plan.get("exits", []):
        c = Q(e["at"][0], e["at"][1], 0.5 + H[min(d - 1, max(0, int(e["at"][1] + d / 2)))][min(w - 1, max(0, int(e["at"][0] + w / 2)))])
        dr.text((c[0] - 20, c[1] - 18), "-> " + e["to"], fill=(255, 140, 110))
    dr.text((10, 8), "%s  (camera %s)  %d hidden" % (plan["title"], yaw, len(warns)), fill=(230, 230, 230))
    return im, warns


def all_warnings(plan):
    H, L = grid(plan)
    B = blockers(plan, H)
    return {y: hidden(plan, H, B, y) for y in YAWS}


def run(mid, yaws=("se",)):
    set_ = C.MAPS[mid][0] if mid in C.MAPS else None
    path = C.plan_path(mid, set_)
    plan = json.load(open(path))
    out = []
    for y in yaws:
        im, _ = draft(plan, y)
        p = path[:-5] + ("_iso.png" if y == "se" else "_iso_%s.png" % y)
        im.save(p)
        out.append(p)
    warns = all_warnings(plan)
    for y, ws in warns.items():
        for label, x, z in ws:
            print("  hidden from %s: %s at (%g, %g)" % (y, label, x, z))
    return out


if __name__ == "__main__":
    args = [a for a in sys.argv[1:] if not a.startswith("-")]
    yaws = tuple(YAWS) if "--all-yaws" in sys.argv else ("se",)
    for m in args or list(C.MAPS):
        print(m, run(m, yaws))
