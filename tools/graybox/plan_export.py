"""Existing maps -> a graybox .vox: every map of a set (catalog.json) laid out at its place in the
world, one zone per map, exits between maps joined by gateway strips across the gaps.

    python3 tools/graybox/plan_export.py town,fog references/zones/graybox/town.vox
    (sets comma separated, or "all": every set but the tiers test)

Rasterized to 1 m tiles and 0.5 m steps: half-tile detail (thin walls, half-step heights, props
off the tile grid) snaps. What colours can't hold rides on object names (roof, set piece design,
feature settings, wall look/height) - kept if MagicaVoxel keeps names, harmless if not.
Exits that leave the set (the crossings out of town) have no zone on the far side: listed, not
exported as gateways. Writes <out>.zones.json too: zone names = map ids, titles, set, spread,
exit_name (what other maps' exits call it) and "keep" - what voxels can't hold, appended to the
plan as it was on import (exits out of the set, outskirts ground and features past the map's
edge, props the palette doesn't have yet).
"""
import json
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(ROOT, "tools", "ldtk"))
import vox  # noqa: E402
import palette as P  # noqa: E402
import catalog as C  # noqa: E402

STEP = 0.5
TALL = {"tree": 6, "willow": 6, "pine": 7, "palm": 6, "deadtree": 5, "lamp": 4, "lantern": 3, "well": 2, "stall": 3,
        "rack": 3, "line": 3, "boulder": 2, "crystal": 2, "cart": 2}


def cell(x, z):
    """World plan point -> voxel cell (x, y)."""
    return (math.floor(x), -math.floor(z) - 1)


def zof(y):
    """Ground height -> its top voxel's z."""
    return int(round(y / STEP))


def cells_in(r, thin_ok=True):
    """Voxel cells whose centres lie in plan rect r; a rect too thin for any: its midline's."""
    x0, z0, x1, z1 = r
    out = [(i, -j - 1) for i in range(math.floor(x0), math.ceil(x1)) for j in range(math.floor(z0), math.ceil(z1))
           if x0 <= i + 0.5 <= x1 and z0 <= j + 0.5 <= z1]
    if out or not thin_ok:
        return out
    if x1 - x0 < 1.0 and z1 - z0 >= 1.0:
        m = math.floor((x0 + x1) * 0.5)
        return [(m, -j - 1) for j in range(math.floor(z0), math.ceil(z1)) if z0 <= j + 0.5 <= z1] or [cell(m, z0)]
    if z1 - z0 < 1.0 and x1 - x0 >= 1.0:
        m = math.floor((z0 + z1) * 0.5)
        return [(i, -m - 1) for i in range(math.floor(x0), math.ceil(x1)) if x0 <= i + 0.5 <= x1] or [cell(x0, m)]
    return [cell((x0 + x1) * 0.5, (z0 + z1) * 0.5)]


def main(set_name, out):
    cat = json.load(open(os.path.join(ROOT, "references", "zones", "ldtk", "catalog.json")))
    sets = [x.strip() for x in set_name.split(",")]
    maps = [m for m in cat["maps"] if m["set"] in sets or (sets == ["all"] and m["set"] != "tiers")]
    plans = {m["id"]: json.load(open(os.path.join(ROOT, m["path"].replace("res://", "")))) for m in maps}
    centre = {m["id"]: m["centre"] for m in maps}
    looks = {n: s for s, k, n, _ in P.entries() if k == "look"}
    sc = vox.Scene()
    sc.palette = P.rgba()
    for name in ("terrain", "under", "objects", "zones", "markers"):
        sc.layer_id(name)
    lost = {}

    def miss(what):
        lost[what] = lost.get(what, 0) + 1

    # ground heights first (for the base under every column)
    tops = {}    # cell -> (z, slot)   the surface
    holes = set()  # surface cells open down to the level below
    unders = {}  # cell -> (z, slot)   the underground layer (the fog gorges' floors)
    set_of = {m["id"]: m["set"] for m in maps}
    late_steps = []

    def paint(dst, mid, items, own, cx, cz):
        for g in items.get("ground", []):
            r = g["rect"]
            lk = g.get("look", "grass")
            for c in cells_in([r[0] + cx, r[1] + cz, r[2] + cx, r[3] + cz], False):
                if c not in own:
                    continue  # (only this map's own tiles: outskirts past its edge would paint over a neighbour)
                if lk == "hole":
                    if dst is tops:
                        holes.add(c)
                        tops.pop(c, None)
                    continue
                s = looks.get(lk)
                if s is None:
                    miss("ground look %s" % lk)
                    s = looks["grass"]
                dst[c] = (zof(float(g.get("y", 0))), s)
                if dst is tops:
                    holes.discard(c)
        for st in items.get("steps", []):
            r = st["rect"]
            cs = [c for c in cells_in([r[0] + cx, r[1] + cz, r[2] + cx, r[3] + cz]) if c in own]
            dx, dy = {"e": (1, 0), "w": (-1, 0), "n": (0, 1), "s": (0, -1)}.get(st.get("dir"), (0, 0))
            up = [(c[0] + dx, c[1] + dy) for c in cs if (c[0] + dx, c[1] + dy) not in cs]
            if dst is tops and not any(u in dst for u in up):
                late_steps.append((mid, st))  # (up onto something that isn't ground - a bridge: kept)
                continue
            for c in cs:
                dst[c] = (zof(float(st["from_y"])), P.STEPS)

    for mid, p in plans.items():
        cx, cz = centre[mid]
        sx, sz = p["size"]
        own = set(cells_in([cx - sx / 2, cz - sz / 2, cx + sx / 2, cz + sz / 2], False))
        paint(tops, mid, p, own, cx, cz)
        for L in p.get("layers", []):
            if L.get("kind", "underground") == "underground":
                paint(unders, mid, L, own, cx, cz)
    zone_names = {}
    keep = {m: {"ground": [], "features": [], "props": [], "exits": []} for m in plans}

    def inside(mid, r):
        sx, sz = plans[mid]["size"]
        return -sx / 2 <= r[0] and r[2] <= sx / 2 and -sz / 2 <= r[1] and r[3] <= sz / 2

    for mid, st in late_steps:
        keep[mid].setdefault("steps", []).append(st)
    for mid, p in plans.items():
        for g in p.get("ground", []):
            if not inside(mid, g["rect"]):
                keep[mid]["ground"].append(g)  # (outskirts past the edge: kept as it was)
    for k, (mid, p) in enumerate(plans.items()):
        cx, cz = centre[mid]
        sx, sz = p["size"]
        # terrain: this map's cells (its rect), solid down to its own lowest ground; the level under
        # it (an "under" layer) solid down from its floor, the surface over it a crust 2 voxels thick
        cs = cells_in([cx - sx / 2, cz - sz / 2, cx + sx / 2, cz + sz / 2], False)
        lows = [tops[c][0] for c in cs if c in tops] + [unders[c][0] for c in cs if c in unders]
        base = (min(lows) if lows else 0) - 1
        t, u = {}, {}
        for c in cs:
            if c in unders:
                uz, us = unders[c]
                for z in range(base, uz):
                    u[(c[0], c[1], z)] = looks["rock"]
                u[(c[0], c[1], uz)] = us
            if c in tops:
                ztop, s = tops[c]
                lo = max(base, unders[c][0] + 2) if c in unders else base
                for z in range(lo, ztop):
                    t[(c[0], c[1], z)] = looks["rock"]
                t[(c[0], c[1], ztop)] = s
        sc.objects.append(vox.Obj("terrain %s" % mid, "terrain", t))
        if u:
            sc.objects.append(vox.Obj("under %s" % mid, "under", u))
        zone = {(c[0], c[1], base - 1): P.ZONE0 + k for c in cs}
        sc.objects.append(vox.Obj("zone %s" % mid, "zones", zone))
        zn = zone_names["zone%d" % (k + 1)] = {"name": mid, "title": p.get("title", mid), "set": set_of[mid]}
        if p.get("spread"):
            zn["spread"] = p["spread"]
        under_names = [L.get("name") for L in p.get("layers", []) if L.get("kind", "underground") == "underground"]
        if under_names:
            zn["under_name"] = under_names[0]
            if len(under_names) > 1:
                miss("second underground layer (%s)" % mid)
        extra = {k2: p[k2] for k2 in ("fog", "underground", "origin", "camera", "sea") if k2 in p}
        # ladders down to the level below: a column of the ladder colour on the wall's foot
        # (back as underground ladders on import), not kept as settings
        if isinstance(extra.get("underground"), dict) and extra["underground"].get("ladders"):
            extra["underground"] = dict(extra["underground"])
            for ld in extra["underground"].pop("ladders"):
                c = cell(ld["at"][0] + cx, ld["at"][1] + cz)
                vs = {(c[0], c[1], z): P.slot("feature", "ladder") for z in range(zof(float(ld["y0"])) + 1, zof(float(ld["y1"])) + 1)}
                sc.objects.append(vox.Obj("feature kind=ladder dir=%s" % ld.get("dir", "auto"), "objects", vs))
        if extra:
            zn["extra"] = extra

        def ground_z(c):
            return tops.get(c, unders.get(c, (0, 0)))[0]

        def W(r):
            return [r[0] + cx, r[1] + cz, r[2] + cx, r[3] + cz]

        for h in p.get("houses", []):
            look = h.get("look", "plaster")
            s = P.slot("house", look) if look in C.HOUSE_LOOKS else P.slot("house", "plaster")
            if look not in C.HOUSE_LOOKS:
                miss("house look %s" % look)
            cs = cells_in(W(h["rect"]))
            z0 = zof(float(h.get("base_y", 0))) + 1
            n = max(1, round(int(h.get("storeys", 1)) * 2.2 / STEP))
            vs = {(c[0], c[1], z): s for c in cs for z in range(z0, z0 + n)}
            sc.objects.append(vox.Obj("house roof=%s" % h.get("roof", "gable"), "objects", vs))
            d = h.get("door")
            if d:
                off = {"s": (0, 0.5), "n": (0, -0.5), "e": (0.5, 0), "w": (-0.5, 0)}.get(d[2], (0, 0))
                dc = cell(d[0] + cx + off[0], d[1] + cz + off[1])
                if dc in set(cs):
                    dc = cell(d[0] + cx + off[0] * 3, d[1] + cz + off[1] * 3)
                sc.objects.append(vox.Obj("", "objects", {(dc[0], dc[1], z0): P.DOOR, (dc[0], dc[1], z0 + 1): P.DOOR}))
        for w in p.get("walls", []):
            look = w.get("look", "stone")
            s = P.slot("wall", look) if look in C.WALL_LOOKS else P.slot("wall", "stone")
            n = max(1, round(float(w.get("h", 1.0)) / STEP))
            z0 = zof(float(w.get("y0", 0))) + 1
            vs = {(c[0], c[1], z): s for c in cells_in(W(w["rect"])) for z in range(z0, z0 + n)}
            sc.objects.append(vox.Obj("wall h=%s look=%s" % (w.get("h", 1.0), look), "objects", vs))
        props = {}
        for pr in p.get("props", []):
            kind = pr.get("kind")
            if kind not in C.PROP_KINDS:
                miss("prop %s (kept in zones.json)" % kind)
                keep[mid]["props"].append(pr)
                continue
            s = P.slot("prop", kind)
            cs = cells_in(W(pr["rect"])) if "rect" in pr else [cell(pr["at"][0] + cx, pr["at"][1] + cz)]
            z0 = zof(float(pr.get("y", 0))) + 1
            if "rect" in pr:
                sc.objects.append(vox.Obj("", "objects", {(c[0], c[1], z0): s for c in cs}))
                continue
            for c in cs:
                for z in range(z0, z0 + TALL.get(kind, 1)):
                    props[(c[0], c[1], z)] = s
        if props:
            sc.objects.append(vox.Obj("props %s" % mid, "objects", props))
        for f in p.get("features", []):
            kind = f.get("kind")
            if kind not in C.FEATURE_KINDS or ("rect" not in f and "at" not in f):
                miss("feature %s" % kind)
                continue
            r0 = f["rect"] if "rect" in f else [f["at"][0], f["at"][1], f["at"][0], f["at"][1]]
            if not inside(mid, r0):
                keep[mid]["features"].append(f)  # (past the map's edge: no zone there)
                continue
            z0 = zof(float(f.get("y", 0))) + 1
            if "rect" in f:
                cs = cells_in(W(f["rect"]))
            else:  # (placed by a point: one voxel there - the importer gives it back as "at")
                cs = [cell(f["at"][0] + cx, f["at"][1] + cz)]
            vs = {(c[0], c[1], z0): P.slot("feature", kind) for c in cs}
            extra = " ".join("%s=%s" % (k2, json.dumps(v, separators=(",", ":")) if isinstance(v, (list, dict)) or (isinstance(v, str) and " " in v) else v)
                             for k2, v in f.items() if k2 not in ("rect", "at", "y", "note"))
            sc.objects.append(vox.Obj("feature " + extra, "objects", vs))
        if p.get("spawn"):
            c = cell(p["spawn"][0] + cx, p["spawn"][1] + cz)
            sc.objects.append(vox.Obj("", "markers", {(c[0], c[1], ground_z(c) + 1): P.SPAWN}))

    # gateways: an exit and the matching one back, joined across the gap
    names = {m: plans[m].get("title", m).lower() for m in plans}
    done = set()
    outside = []
    for mid, p in plans.items():
        cx, cz = centre[mid]
        for e in p.get("exits", []):
            to = str(e["to"]).lower()
            other = next((m for m in plans if m != mid and (to == m or to in names[m])), None)
            if other is None:
                outside.append("%s -> %s" % (mid, e["to"]))
                keep[mid]["exits"].append(e)
                continue
            for zn in zone_names.values():  # (the short name other maps' exits use for it)
                if zn["name"] == other:
                    zn["exit_name"] = e["to"]
            key = tuple(sorted((mid, other)))
            if key in done:
                continue
            back = next((b for b in plans[other].get("exits", []) if str(b["to"]).lower() in (mid, ) or str(b["to"]).lower() in names[mid]), None)
            if back is None:
                outside.append("%s -> %s (no exit back)" % (mid, e["to"]))
                continue
            done.add(key)
            ox, oz = centre[other]
            a = (e["at"][0] + cx, e["at"][1] + cz)
            b = (back["at"][0] + ox, back["at"][1] + oz)
            # a 2-tile strip from one exit to the other, straight across the gap
            ca, cb = cell(*a), cell(*b)
            vs = {}
            za = ground_z(cell(a[0] - 0.5 * math.copysign(1, b[0] - a[0]) if abs(b[0] - a[0]) > abs(b[1] - a[1]) else a[0],
                               a[1] if abs(b[0] - a[0]) > abs(b[1] - a[1]) else a[1] - 0.5 * math.copysign(1, b[1] - a[1])))
            if abs(b[0] - a[0]) >= abs(b[1] - a[1]):   # east-west
                y = ca[1]
                for x in range(min(ca[0], cb[0]) - 1, max(ca[0], cb[0]) + 1):
                    for yy in (y, y + 1):
                        vs[(x, yy, za + 1)] = P.GATEWAY
            else:
                x = ca[0]
                for y in range(min(ca[1], cb[1]) - 1, max(ca[1], cb[1]) + 1):
                    for xx in (x - 1, x):
                        vs[(xx, y, za + 1)] = P.GATEWAY
            sc.objects.append(vox.Obj("gateway", "markers", vs))
    for zn in zone_names.values():
        kp = {k: v for k, v in keep[zn["name"]].items() if v}
        if kp:
            zn["keep"] = kp
    vox.write(sc, out)
    with open(out[:-4] + ".zones.json", "w") as f:
        json.dump(zone_names, f, indent=1)
    print("wrote %s: %d maps, %d objects, %d gateways" % (os.path.relpath(out, ROOT), len(plans), len(sc.objects), len(done)))
    if outside:
        print("exits leaving the set (not exported):", "; ".join(outside))
    if lost:
        print("not exportable:", ", ".join("%s x%d" % kv for kv in sorted(lost.items())))


if __name__ == "__main__":
    if len(sys.argv) < 3:
        print(__doc__)
        sys.exit(2)
    main(sys.argv[1], os.path.abspath(sys.argv[2]))
