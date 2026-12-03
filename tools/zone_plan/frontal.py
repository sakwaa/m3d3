"""Front-on check for a map plan (the game's held camera since 2026-12-03: orthographic, pitch 30,
looking north - the plan's south toward it). Without building:
  - hidden ground: the share of walkable tiles whose middle something taller stands in front of
    (between the tile and the camera, south of it) - houses, walls, trees, forest rects inside
    the map, tall set pieces;
  - hidden important things (exits, the spawn, ladders, doors, chests, stairs);
  - things facing away: doors on north faces, ladders climbed from the north;
  - a front-on draft PNG (<plan>_front.png beside the plan): the map as the camera sees it,
    hidden ground tinted red, warnings ringed.
  python3 tools/zone_plan/frontal.py hamlet plaza ...   (no args: every map in catalog.json)
  python3 tools/zone_plan/frontal.py --plan path/to/plan.json
"""
import json, math, os, sys
from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "../ldtk"))
import preview as PV  # grid, blockers, important, LOOK_RGB
import catalog as C

ROOT = os.path.abspath(os.path.join(HERE, "../.."))
PITCH = math.radians(30.0)
TAN = math.tan(PITCH)
S = 16  # px per metre across
TREE_H = 4.6  # a tree prop's crown top over its foot
FOREST_H = 5.5  # forest rects inside the map: a canopy over the whole rect (trees scattered there)
TALL = {"belltower": 8.0, "windmill": 8.5, "pillar": 5.0, "hex_pillar": 3.0, "spire": 6.0, "column": 4.0, "chimney": 6.0,
        "gantry": 5.0, "crane": 6.0, "statue_head": 3.0, "temple_gate": 5.0, "rock_gate": 5.0, "gateway": 3.5, "kiln": 3.0}


def maps():
    cat = json.load(open(os.path.join(ROOT, "references/zones/ldtk/catalog.json")))
    return {m["id"]: m["path"].replace("res://", ROOT + "/") for m in cat["maps"]}


def tiles(plan):
    w, d = plan["size"]
    o = plan.get("origin", [-w / 2, -d / 2])
    return w, d, o


def _cells_in(plan, r, pad=0.0):
    w, d, o = tiles(plan)
    for j in range(d):
        for i in range(w):
            x, z = o[0] + i + 0.5, o[1] + j + 0.5
            if r[0] - pad <= x <= r[2] + pad and r[1] - pad <= z <= r[3] + pad:
                yield i, j


def _list(plan, key):
    """A plan list (tiers' own plan keeps some as dictionaries: skipped)."""
    v = plan.get(key, [])
    return [x for x in v if isinstance(x, dict) and ("rect" in x or "at" in x)] if isinstance(v, list) else []


def heights(plan):
    """Ground H, looks L, blocker tops B (ground or whatever stands on it), per tile [j][i]."""
    w, d, o = tiles(plan)
    H = [[0.0] * w for _ in range(d)]
    L = [["grass"] * w for _ in range(d)]
    for j in range(d):
        for i in range(w):
            x, z = o[0] + i + 0.5, o[1] + j + 0.5
            for g in plan["ground"]:
                if PV._in(g["rect"], x, z):
                    H[j][i], L[j][i] = float(g["y"]), g["look"]
            for s in _list(plan, "steps"):
                if PV._in(s["rect"], x, z):
                    H[j][i] = float(s["from_y"])
    B = [row[:] for row in H]
    for h in _list(plan, "houses"):
        top = float(h.get("base_y", 0)) + int(h["storeys"]) * PV.STOREY + (0.0 if h["roof"] in ("flat", "none", "terrace") else 1.4)
        for i, j in _cells_in(plan, h["rect"]):
            B[j][i] = max(B[j][i], top)
    for wl in _list(plan, "walls"):
        top = float(wl.get("y0", 0)) + float(wl["h"])
        for i, j in _cells_in(plan, wl["rect"], 0.5):
            B[j][i] = max(B[j][i], top)
    for p in _list(plan, "props"):
        if p["kind"] in ("tree", "willow", "pine", "palm", "deadtree"):
            at = p.get("at") or [(p["rect"][0] + p["rect"][2]) / 2, (p["rect"][1] + p["rect"][3]) / 2]
            top = float(p.get("y", 0)) + TREE_H
            for i, j in _cells_in(plan, [at[0] - 1.2, at[1] - 1.2, at[0] + 1.2, at[1] + 1.2]):
                B[j][i] = max(B[j][i], top)
    for f in _list(plan, "features"):
        y = float(f.get("y", 0))
        if f["kind"] == "forest":
            for i, j in _cells_in(plan, f["rect"]):
                B[j][i] = max(B[j][i], y + FOREST_H)
        elif f["kind"] in TALL:
            r = f.get("rect") or [f["at"][0] - 1, f["at"][1] - 1, f["at"][0] + 1, f["at"][1] + 1]
            h = float(f.get("h", TALL[f["kind"]])) if f["kind"] != "windmill" else float(f.get("h", 6.5)) + 2.0
            for i, j in _cells_in(plan, r):
                B[j][i] = max(B[j][i], y + h)
    return H, L, B


def walkable(look, y):
    return look not in ("hole",) and look not in C.WATER_LOOKS and not (y < 0 and look in ("water", "sand"))


def occluded(plan, H, B, x, z, y0):
    """Something between (x, z) at height y0 and the camera (south, up 30 degrees)."""
    w, d, o = tiles(plan)
    t = 0.5
    while t < 40.0:
        ii, jj = int(math.floor(x - o[0])), int(math.floor(z + t - o[1]))
        if not (0 <= ii < w and 0 <= jj < d):
            return False
        if B[jj][ii] > y0 + t * TAN + 0.15:
            return True
        t += 0.25
    return False


def check(plan):
    H, L, B = heights(plan)
    w, d, o = tiles(plan)
    hid = [[False] * w for _ in range(d)]
    walk = hidden_n = 0
    for j in range(d):
        for i in range(w):
            if not walkable(L[j][i], H[j][i]) or B[j][i] > H[j][i] + 0.5:
                continue
            walk += 1
            if occluded(plan, H, B, o[0] + i + 0.5, o[1] + j + 0.5, H[j][i] + 0.6):
                hid[j][i] = True
                hidden_n += 1
    warns = []
    safe = {k: _list(plan, k) for k in ("houses", "props", "features", "steps", "exits")}
    safe["spawn"] = plan.get("spawn", [0, 0])
    for it in PV.important(safe):
        label, x, z, y = it[:4]
        if len(it) > 4:
            if it[4][1] < 0:
                warns.append(("door faces away (north)", x, z))
                continue
        ii, jj = min(w - 1, max(0, int(math.floor(x - o[0])))), min(d - 1, max(0, int(math.floor(z - o[1]))))
        y0 = (H[jj][ii] if y is None else float(y)) + 0.9
        if occluded(plan, H, B, x, z, y0):
            warns.append((label + " hidden", x, z))
    for f in _list(plan, "features"):
        if f["kind"] == "ladder" and f.get("dir", "s") == "n":
            warns.append(("ladder climbed from the north", f["at"][0], f["at"][1]))
    return {"walkable": walk, "hidden": hidden_n, "pct": 100.0 * hidden_n / max(walk, 1), "warns": warns}, (H, L, B, hid)


def draft(plan, grids, res):
    """The map as the front-on camera sees it: x across, z and y up the screen."""
    H, L, B, hid = grids
    w, d, o = tiles(plan)
    cz, sz = math.cos(PITCH), math.sin(PITCH)
    lo = min(min(r) for r in H) - 1.0
    hi = max(max(r) for r in B) + 2.0

    def P(x, z, y):
        return ((x - o[0]) * S + 20, (z - o[1]) * S * sz - (y - hi) * S * cz + 40)

    im = Image.new("RGB", (int(w * S + 40), int(d * S * sz + (hi - lo) * S * cz + 80)), (24, 28, 26))
    dr = ImageDraw.Draw(im)

    def shade(c, k):
        return tuple(max(0, min(255, int(v * k))) for v in c)

    def prism(x0, z0, x1, z1, yb, yt, col, top=None):
        # (the camera sees the top and the south face)
        dr.polygon([P(x0, z1, yb), P(x1, z1, yb), P(x1, z1, yt), P(x0, z1, yt)], fill=shade(col, 0.7))
        dr.polygon([P(x0, z0, yt), P(x1, z0, yt), P(x1, z1, yt), P(x0, z1, yt)], fill=top or col)

    items = []  # (draw order: north first, then low first)
    for j in range(d):
        for i in range(w):
            x0, z0 = o[0] + i, o[1] + j
            col = PV.LOOK_RGB.get(L[j][i], (150, 150, 150))
            if not walkable(L[j][i], H[j][i]) and L[j][i] != "hole":
                col = PV.LOOK_RGB.get("water", (60, 110, 200))
            if L[j][i] == "hole":
                col = (10, 10, 12)
            if hid[j][i]:
                col = (int(col[0] * 0.5 + 120), int(col[1] * 0.45), int(col[2] * 0.45))
            items.append((z0 + 1, 0, ("tile", x0, z0, H[j][i], col)))
    for h in _list(plan, "houses"):
        r = h["rect"]
        base = float(h.get("base_y", 0))
        top = base + int(h["storeys"]) * PV.STOREY
        items.append((r[3], 1, ("house", r, base, top, h)))
    for wl in _list(plan, "walls"):
        r = wl["rect"]
        items.append((r[3], 1, ("wall", r, float(wl.get("y0", 0)), float(wl.get("y0", 0)) + float(wl["h"]))))
    for p in _list(plan, "props"):
        at = p.get("at") or [(p["rect"][0] + p["rect"][2]) / 2, (p["rect"][1] + p["rect"][3]) / 2]
        items.append((at[1] + 0.3, 2, ("prop", at[0], at[1], float(p.get("y", 0)), p["kind"])))
    for f in _list(plan, "features"):
        r = f.get("rect")
        at = f.get("at") or [(r[0] + r[2]) / 2, (r[1] + r[3]) / 2]
        items.append(((r[3] if r else at[1]) + 0.4, 3, ("feature", f, at)))
    items.sort(key=lambda t: (t[0], t[1]))
    for _, _, it in items:
        if it[0] == "tile":
            _, x0, z0, y, col = it
            prism(x0, z0, x0 + 1, z0 + 1, lo, y, col)
        elif it[0] == "house":
            _, r, base, top, h = it
            wall = (225, 215, 195) if h.get("look", "plaster") in ("plaster", "lime", "adobe", "bay") else (165, 165, 160)
            prism(r[0], r[1], r[2], r[3], base, top, wall, top=(170, 85, 60) if h["roof"] not in ("flat", "none", "terrace") else shade(wall, 0.9))
            if h["roof"] not in ("flat", "none", "terrace"):
                prism(r[0], r[1] + 0.3, r[2], r[3] - 0.3, top, top + 1.4, (170, 85, 60))
            dx, dz, side = h["door"]
            if side == "s":
                a, b = P(dx - 0.45, dz, base), P(dx + 0.45, dz, base + 1.9)
                dr.rectangle([a[0], b[1], b[0], a[1]], fill=(40, 28, 22))
        elif it[0] == "wall":
            _, r, y0, y1 = it
            prism(r[0], r[1], r[2], r[3], y0, y1, (150, 145, 135))
        elif it[0] == "prop":
            _, x, z, y, kind = it
            tall = kind in ("tree", "willow", "pine", "palm", "deadtree")
            col = C.PROP_COLOURS.get(kind, (200, 190, 140))
            a, b = P(x, z, y), P(x, z, y + (3.4 if tall else 0.6))
            rad = S * (1.3 if tall else 0.3)
            if tall:
                dr.line([a, b], fill=(90, 60, 40), width=3)
            dr.ellipse([b[0] - rad, b[1] - rad, b[0] + rad, b[1] + rad], fill=col, outline=shade(col, 0.6))
        else:
            _, f, at = it
            y = float(f.get("y", 0))
            r = f.get("rect")
            if r:
                dr.polygon([P(r[0], r[1], y + 0.05), P(r[2], r[1], y + 0.05), P(r[2], r[3], y + 0.05), P(r[0], r[3], y + 0.05)], outline=(120, 190, 255))
            c = P(at[0], at[1], y + 0.6)
            dr.text((c[0] - 10, c[1] - 6), f["kind"][:9], fill=(170, 220, 255))
    for label, x, z in res["warns"]:
        c = P(x, z, 1.0)
        dr.ellipse([c[0] - 12, c[1] - 12, c[0] + 12, c[1] + 12], outline=(255, 50, 40), width=3)
    for e in plan.get("exits", []):
        c = P(e["at"][0], e["at"][1], 1.0)
        dr.text((c[0] - 20, c[1] - 18), "-> " + e["to"], fill=(255, 140, 110))
    dr.text((10, 8), "%s  front-on  hidden ground %.0f%%  %d warnings" % (plan.get("title", ""), res["pct"], len(res["warns"])), fill=(230, 230, 230))
    return im


def run(path, image=True):
    plan = json.load(open(path))
    res, grids = check(plan)
    if image:
        draft(plan, grids, res).save(path[:-5] + "_front.png")
    return res


if __name__ == "__main__":
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    if "--plan" in sys.argv:
        paths = {os.path.basename(a): a for a in args}
    else:
        allm = maps()
        paths = {m: allm[m] for m in (args or allm)}
    for m, p in paths.items():
        r = run(p)
        print("%-10s hidden ground %5.1f%% (%d of %d tiles)  warnings %d" % (m, r["pct"], r["hidden"], r["walkable"], len(r["warns"])))
        for label, x, z in r["warns"]:
            print("    %s at (%g, %g)" % (label, x, z))
