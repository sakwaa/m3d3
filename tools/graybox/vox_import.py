"""Graybox .vox -> zone plans (the builder's plan JSON, one per zone) + an index the Map tab lists.

    python3 tools/graybox/vox_import.py references/zones/graybox/sample_town.vox [out_dir]

out_dir defaults to references/zones/graybox/<file name>/. Never writes anywhere else, so the
hand-made maps are never touched. Re-importing overwrites that folder's plans.

What a voxel means comes from its palette slot (palette.py), not its layer - layers only keep
the file tidy (terrain / objects / zones / markers). One voxel = one 1 m plan tile across and a
0.5 m height step. MagicaVoxel +x = east, +y = north, +z = up. A column's top ground voxel is
its look and height (the bottom voxel, z 0, is the ground at y 0 when it's the only one).

Nothing rides on object names (MagicaVoxel 0.99.6 on the Mac can't name objects):
    house     storeys from its height (2.2 m a storey), roof gable, door where a door voxel
              touches its wall (none: south side)
    feature   kind from its colour, rect from its blob, dir from its long side (ew / ns)
    zone      name / title / set / spread from <world>.zones.json beside the .vox, keyed by
              the zone colour's slot name (zone1, zone2, ...) - written with defaults the
              first time a zone colour appears; edit it, re-import.

Checks (printed, and in report.txt): a gateway must touch exactly two zones; every zone reachable
through gateways from the first; terrain outside every zone; objects outside every zone;
columns with more than one surface on a layer. A level under another (the fog gorges' floors)
goes on a layer named under...: it becomes the zone's underground plan layer, and the surface
over it, where there's no surface voxel, a hole down to it.
"""
import json
import os
import shlex
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(ROOT, "tools", "ldtk"))
import vox  # noqa: E402
import palette as P  # noqa: E402
import catalog as C  # noqa: E402

STEP = 0.5   # m per voxel up
DATUM = 1    # a column one voxel tall stands at y 0
DIRS = {"e": (1, 0), "w": (-1, 0), "n": (0, 1), "s": (0, -1)}  # voxel (dx, dy)


def num(v):
    if v[:1] in "[{":
        try:
            return json.loads(v)
        except ValueError:
            return v
    try:
        f = float(v)
        return int(f) if f == int(f) else f
    except ValueError:
        return v


def settings(name):
    """'house storeys=2 roof=gable' -> ('house', {'storeys': 2, 'roof': 'gable'})"""
    if not name:
        return "", {}
    try:
        toks = shlex.split(name)
    except ValueError:
        toks = name.split()
    head = toks[0] if toks and "=" not in toks[0] else ""
    kv = {}
    for t in toks:
        if "=" in t:
            k, v = t.split("=", 1)
            kv[k.strip()] = num(v.strip())
    return head, kv


def y_at(z):
    return (z - DATUM) * STEP


def top_y(z):
    return (z + 1 - DATUM) * STEP


def components(cells):
    """6-connected pieces of a voxel set."""
    left = set(cells)
    out = []
    while left:
        s = left.pop()
        comp, todo = {s}, [s]
        while todo:
            x, y, z = todo.pop()
            for d in ((1, 0, 0), (-1, 0, 0), (0, 1, 0), (0, -1, 0), (0, 0, 1), (0, 0, -1)):
                q = (x + d[0], y + d[1], z + d[2])
                if q in left:
                    left.remove(q)
                    comp.add(q)
                    todo.append(q)
        out.append(comp)
    return out


def rects(cells):
    """Greedy rectangles over a set of (x, y) cells: [(x0, y0, x1, y1)] inclusive."""
    left = set(cells)
    out = []
    for c in sorted(cells, key=lambda c: (c[1], c[0])):
        if c not in left:
            continue
        x0, y0 = c
        x1 = x0
        while (x1 + 1, y0) in left:
            x1 += 1
        y1 = y0
        while all((x, y1 + 1) in left for x in range(x0, x1 + 1)):
            y1 += 1
        for x in range(x0, x1 + 1):
            for y in range(y0, y1 + 1):
                left.discard((x, y))
        out.append((x0, y0, x1, y1))
    return out


def world_rect(x0, y0, x1, y1):
    """Voxel cell range -> plan rect [x0, z0, x1, z1] (plan z = -voxel y: north is -z)."""
    return [x0, -(y1 + 1), x1 + 1, -y0]


def main(argv):
    src = os.path.abspath(argv[1])
    stem = os.path.splitext(os.path.basename(src))[0]
    out_dir = os.path.abspath(argv[2]) if len(argv) > 2 else os.path.join(ROOT, "references", "zones", "graybox", stem)
    os.makedirs(out_dir, exist_ok=True)
    slots = P.by_slot()
    sc = vox.read(src)
    warn, err = [], []

    # --- sort voxels by meaning -------------------------------------------------------------
    columns = {}      # (x, y) -> [(z, slot)] ground / steps voxels
    under_cols = {}   # the same on "under..." layers: the zones' underground layer
    zone_cells = {}   # zone key -> set((x, y))
    zone_set = {}     # zone key -> settings
    groups = []       # (kind, name, settings, voxels {(x,y,z)})
    doors = set()     # door voxels
    unknown = 0
    for o in sc.objects:
        head, kv = settings(o.name)
        by_kind = {}
        for p, s in o.voxels.items():
            kind, name = slots.get(s, ("?", "?"))
            if kind == "?":
                unknown += 1
                continue
            if kind in ("look", "steps"):
                (under_cols if o.layer.lower().startswith("under") else columns).setdefault((p[0], p[1]), []).append((p[2], s))
            elif kind == "zone":
                zone_cells.setdefault(name, set()).add((p[0], p[1]))
            elif kind == "door":
                doors.add(p)
            else:
                by_kind.setdefault((kind, name), set()).add(p)
        for (kind, name), cells in by_kind.items():
            for comp in components(cells):
                groups.append((kind, name, kv if head in ("", kind) or kind == "prop" else {}, comp))
    # zone names: <world>.zones.json (slot name -> settings), new zones added with defaults
    side = src[:-4] + ".zones.json"
    try:
        side_kv = json.load(open(side))
    except (OSError, ValueError):
        side_kv = {}
    grew = False
    for key in sorted(zone_cells, key=lambda k: int(k[4:]) if k[4:].isdigit() else 0):
        if key not in side_kv:
            side_kv[key] = {"name": key, "title": key.title(), "set": "town"}
            grew = True
    if grew:
        with open(side, "w") as f:
            json.dump(side_kv, f, indent=1)
        warn.append("new zone colours added to %s with default names - edit them, re-import" % os.path.relpath(side, ROOT))
    renamed = {}
    for key, cells in list(zone_cells.items()):
        kv2 = dict(side_kv.get(key, {}))
        nm = str(kv2.get("name", key))
        renamed[nm] = renamed.get(nm, set()) | cells
        zone_set[nm] = kv2
    zone_cells = renamed
    if unknown:
        warn.append("%d voxels in unused palette slots (ignored): load tools/graybox/palette.png" % unknown)

    owner = {}
    for key in sorted(zone_cells):
        for c in zone_cells[key]:
            if c in owner and owner[c] != key:
                warn.append("cell %s painted for zones %s and %s (kept %s)" % (c, owner[c], key, owner[c]))
                continue
            owner[c] = key
    if not zone_cells:
        err.append("no zones painted (zones layer, palette slots %d-%d)" % (P.ZONE0, P.ZONE0 + P.ZONE_N - 1))

    # --- ground ------------------------------------------------------------------------------
    def surface(cols, what):
        """columns -> ({cell: (y, look or None)}, steps flights)"""
        surf = {}
        stacked = 0
        for c, vs in cols.items():
            vs.sort()
            zs = [z for z, _ in vs]
            if zs != list(range(zs[0], zs[-1] + 1)):
                stacked += 1
            z, s_ = vs[-1]
            kind, name = slots[s_]
            surf[c] = (top_y(z), name if kind == "look" else None)
        if stacked:
            warn.append("%d %s columns have gaps: only the top is imported (a level under another goes on an 'under' layer)" % (stacked, what))
        # steps: each connected run of step cells -> one flight, up toward its highest neighbours
        step_cells = {c for c, (y, lk) in surf.items() if lk is None}
        flights = []
        for comp in components({(x, y, 0) for x, y in step_cells}):
            cells = {(x, y) for x, y, _ in comp}
            best, lo_y, hi_y, lo_look = None, None, None, "stone"
            for d, (dx, dy) in DIRS.items():
                ys = [surf[(x + dx, y + dy)] for x, y in cells if (x + dx, y + dy) in surf and (x + dx, y + dy) not in cells]
                if not ys:
                    continue
                h = sum(v[0] for v in ys) / len(ys)
                if best is None or h > best[1]:
                    best = (d, h)
                if lo_y is None or h < lo_y:
                    lo_y, lo_look = h, next((v[1] for v in ys if v[1]), lo_look)
                hi_y = h if hi_y is None else max(hi_y, h)
            if best is None or hi_y - lo_y < STEP * 0.5:
                warn.append("%s steps at %s: no higher side found - left as flat ground" % (what, sorted(cells)[0]))
                for c in cells:
                    surf[c] = (surf[c][0], lo_look)
                continue
            for c in cells:
                surf[c] = (lo_y, lo_look)
            xs = [c[0] for c in cells]
            ys_ = [c[1] for c in cells]
            flights.append({"cells": cells, "rect": world_rect(min(xs), min(ys_), max(xs), max(ys_)),
                            "from_y": lo_y, "to_y": hi_y, "dir": best[0]})
        return surf, flights

    surf, flights = surface(columns, "surface")
    under, under_flights = surface(under_cols, "under")
    loose = [c for c in surf if c not in owner]
    if loose:
        warn.append("%d ground cells outside every zone (they show in a zone only if inside its rectangle)" % len(loose))

    # --- zones -------------------------------------------------------------------------------
    zones = {}
    for key, cells in zone_cells.items():
        kv = zone_set.get(key, {})
        xs = [c[0] for c in cells]
        ys = [c[1] for c in cells]
        bx0, by0, bx1, by1 = min(xs), min(ys), max(xs), max(ys)
        r = world_rect(bx0, by0, bx1, by1)
        zones[key] = {
            "key": key, "kv": kv, "box": (bx0, by0, bx1, by1), "rect": r,
            "centre": ((r[0] + r[2]) * 0.5, (r[1] + r[3]) * 0.5),
            "size": [r[2] - r[0], r[3] - r[1]],
            "title": str(kv.get("title", key.replace("_", " ").title())),
            "plan": {"ground": [], "steps": [], "houses": [], "walls": [], "props": [], "features": [], "exits": []},
            "spawn": None, "foreign": 0, "ladders": [],
        }

    def zone_of(c):
        return owner.get(c)

    def in_box(z, x, y):
        b = z["box"]
        return b[0] <= x <= b[2] and b[1] <= y <= b[3]

    def local(z, wx, wz):
        return [round(wx - z["centre"][0], 3), round(wz - z["centre"][1], 3)]

    def local_rect(z, r):
        a = local(z, r[0], r[1])
        b = local(z, r[2], r[3])
        return [a[0], a[1], b[0], b[1]]

    # ground per zone: every ground cell inside its rectangle (neighbours' cells in it too - a
    # zone's rectangle is its map; the overlap is noted)
    def ground_rects(z, src, fl, holes):
        by = {}
        bx0, by0, bx1, by1 = z["box"]
        for x in range(bx0, bx1 + 1):
            for y in range(by0, by1 + 1):
                if (x, y) in src:
                    yy, lk = src[(x, y)]
                    by.setdefault((yy, lk or "stone"), set()).add((x, y))
                    if owner.get((x, y)) != z["key"]:
                        z["foreign"] += 1
                elif holes and (x, y) in under:  # (open down to the level below: a hole at its floor)
                    by.setdefault((under[(x, y)][0], "hole"), set()).add((x, y))
        out = []
        for (yy, lk), cells in sorted(by.items()):
            for rr in rects(cells):
                out.append({"rect": local_rect(z, world_rect(*rr)), "y": yy, "look": lk})
        steps = [{"rect": local_rect(z, f["rect"]), "from_y": f["from_y"], "to_y": f["to_y"], "dir": f["dir"]}
                 for f in fl if any(in_box(z, x, y) for x, y in f["cells"])]
        return out, steps

    for z in zones.values():
        z["plan"]["ground"], z["plan"]["steps"] = ground_rects(z, surf, flights, True)
        if any(in_box(z, x, y) for x, y in under):
            g, st = ground_rects(z, under, under_flights, False)
            z["plan"]["layers"] = [{"name": str(z["kv"].get("under_name", "under")), "kind": "underground", "ground": g, "steps": st}]

    # --- objects -----------------------------------------------------------------------------
    links = []
    for kind, name, kv, comp in groups:
        cells = sorted({(x, y) for x, y, _ in comp})
        zmin = min(p[2] for p in comp)
        zmax = max(p[2] for p in comp)
        mx = sum(c[0] for c in cells) / len(cells)
        my = sum(c[1] for c in cells) / len(cells)
        anchor = min(cells, key=lambda c: (c[0] - mx) ** 2 + (c[1] - my) ** 2)
        xs = [c[0] for c in cells]
        ys = [c[1] for c in cells]
        box = world_rect(min(xs), min(ys), max(xs), max(ys))
        if kind == "gateway":
            touched = set()
            for x, y in cells:
                for dx, dy in [(0, 0)] + list(DIRS.values()):
                    k = zone_of((x + dx, y + dy))
                    if k:
                        touched.add(k)
            if len(touched) != 2:
                err.append("gateway at %s touches %d zones (%s): it must sit on a boundary between two" % (anchor, len(touched), ", ".join(sorted(touched)) or "none"))
                continue
            a, b = sorted(touched)
            links.append((a, b))
            for me, other in ((a, b), (b, a)):
                z = zones[me]
                # (which way the other zone lies, from this zone's cells of the gateway)
                # (this zone's cells by the gateway, looking out to the other zone or along the
                # gateway strip - a strip can bridge a gap between the two maps)
                votes = {}
                gcells = set(cells)
                for x, y in cells + [(c[0] + d[0], c[1] + d[1]) for c in cells for d in DIRS.values()]:
                    if zone_of((x, y)) != me:
                        continue
                    for d, (dx, dy) in DIRS.items():
                        q = (x + dx, y + dy)
                        if zone_of(q) == other or (q in gcells and zone_of(q) != me):
                            votes[d] = votes.get(d, 0) + 1
                d = max(votes, key=votes.get) if votes else "e"
                mine = [c for c in cells if zone_of(c) == me] or cells
                mb = world_rect(min(c[0] for c in mine), min(c[1] for c in mine), max(c[0] for c in mine), max(c[1] for c in mine))
                gx, gz = (mb[0] + mb[2]) * 0.5, (mb[1] + mb[3]) * 0.5
                r = z["rect"]
                at = {"e": (r[2], gz), "w": (r[0], gz), "n": (gx, r[1]), "s": (gx, r[3])}[d]
                off = abs(at[0] - gx) + abs(at[1] - gz)
                if off > 2.5:
                    warn.append("gateway %s<->%s: %.1f m from %s's edge (exits sit on a map's edge: the exit is moved there)" % (a, b, off, me))
                ex = {"at": local(z, *at), "to": str(zones[other]["kv"].get("exit_name", zones[other]["title"]))}
                for k2, v2 in kv.items():
                    ex.setdefault(k2, v2)
                z["plan"]["exits"].append(ex)
            continue
        me = zone_of(anchor)
        if me is None:
            warn.append("%s %s at %s stands outside every zone (dropped)" % (kind, name, anchor))
            continue
        z = zones[me]
        if kind == "spawn":
            c = local(z, anchor[0] + 0.5, -anchor[1] - 0.5)
            z["spawn"] = c
        elif kind == "house":
            h = (zmax - zmin + 1) * STEP
            door = str(kv.get("door", "s"))
            foot = set(cells)
            dcell = None
            for dx, dy, dz in sorted(doors):
                for d, (ddx, ddy) in DIRS.items():
                    if (dx - ddx, dy - ddy) in foot and zmin <= dz <= zmax:
                        door, dcell = d, (dx, dy)
                        break
                if dcell:
                    break
            r = local_rect(z, box)
            dpos = {"s": [(r[0] + r[2]) * 0.5, r[3]], "n": [(r[0] + r[2]) * 0.5, r[1]],
                    "e": [r[2], (r[1] + r[3]) * 0.5], "w": [r[0], (r[1] + r[3]) * 0.5]}.get(door)
            hs = {"rect": r, "base_y": y_at(zmin), "storeys": int(kv.get("storeys", max(1, round(h / 2.2)))),
                  "roof": str(kv.get("roof", "gable")), "look": str(kv.get("look", name))}
            if dcell:  # (the door where its voxel is, along that wall)
                c = local(z, dcell[0] + 0.5, -dcell[1] - 0.5)
                dpos = [c[0], dpos[1]] if door in ("n", "s") else [dpos[0], c[1]]
            if dpos and door != "none":
                hs["door"] = [dpos[0], dpos[1], door]
            for k2, v2 in kv.items():
                if k2 not in ("storeys", "roof", "look", "door"):
                    hs[k2] = v2
            z["plan"]["houses"].append(hs)
        elif kind == "wall":
            h = float(kv.get("h", (zmax - zmin + 1) * STEP))
            for rr in rects(set(cells)):
                r = world_rect(*rr)
                if rr[0] == rr[2] and rr[3] > rr[1]:      # one cell wide in x: a thin north-south wall
                    m = (r[0] + r[2]) * 0.5
                    r = [m - 0.2, r[1], m + 0.2, r[3]]
                elif rr[1] == rr[3]:                        # one cell deep: a thin east-west wall
                    m = (r[1] + r[3]) * 0.5
                    r = [r[0], m - 0.2, r[2], m + 0.2]
                z["plan"]["walls"].append({"rect": local_rect(z, r), "y0": y_at(zmin), "h": h, "look": str(kv.get("look", name))})
        elif kind == "prop":
            pk = str(kv.get("kind", name))
            if pk in C.RECT_PROPS:
                z["plan"]["props"].append({"kind": pk, "rect": local_rect(z, box), "y": y_at(zmin)})
            else:
                for x, y in cells:
                    zb = min(p[2] for p in comp if p[0] == x and p[1] == y)
                    z["plan"]["props"].append({"kind": pk, "at": local(z, x + 0.5, -y - 0.5), "y": y_at(zb)})
        elif kind == "feature" and name == "ladder" and any(c in under for c in cells):
            # down to the zone's level below: an underground ladder, on the wall it stands against
            # (the side whose ground is highest), 0.25 m off it, from its foot to its top
            c0 = cells[0]
            d = str(kv.get("dir", ""))
            if d not in DIRS:
                hi = None
                for dd, (dx, dy) in DIRS.items():
                    q = (c0[0] - dx, c0[1] - dy)  # (the wall is behind the climber: opposite dir)
                    h = surf.get(q, (None,))[0]
                    if h is not None and (hi is None or h > hi[1]):
                        hi = (dd, h)
                d = hi[0] if hi else "s"
            dx, dy = DIRS[d]
            cxm, czm = c0[0] + 0.5 - dx * 0.25, -c0[1] - 0.5 + dy * 0.25
            z["ladders"].append({"at": local(z, cxm, czm), "y0": y_at(zmin), "y1": y_at(zmax + 1), "dir": d})
        elif kind == "feature":
            if len(cells) == 1:  # (one column: placed by its point, as the builder's round things are)
                f = {"kind": str(kv.get("kind", name)), "at": local(z, cells[0][0] + 0.5, -cells[0][1] - 0.5), "y": y_at(zmin)}
            else:
                f = {"kind": str(kv.get("kind", name)), "rect": local_rect(z, box), "y": y_at(zmin),
                     "dir": "ew" if box[2] - box[0] >= box[3] - box[1] else "ns"}
            for k2, v2 in kv.items():
                f.setdefault(k2, v2)
            z["plan"]["features"].append(f)

    # --- checks ------------------------------------------------------------------------------
    keys = sorted(zones)
    if keys:
        seen, todo = {keys[0]}, [keys[0]]
        while todo:
            k = todo.pop()
            for a, b in links:
                for x, y in ((a, b), (b, a)):
                    if x == k and y not in seen:
                        seen.add(y)
                        todo.append(y)
        for k in keys:
            if k not in seen:
                err.append("zone %s can't be reached through gateways from %s" % (k, keys[0]))

    # --- write -------------------------------------------------------------------------------
    index = {"source": os.path.relpath(src, ROOT), "zones": []}
    for k in keys:
        z = zones[k]
        kv = z["kv"]
        plan = {"name": "gb_%s_%s" % (stem, k), "title": z["title"], "size": z["size"],
                "spawn": z["spawn"] or [0, 0],
                "notes": ["Graybox import of %s (tools/graybox/vox_import.py): re-importing overwrites this file - change the .vox." % os.path.relpath(src, ROOT)]}
        plan.update(z["plan"])
        for k2, v2 in kv.get("extra", {}).items():  # (plan keys the voxels don't make: fog, underground...)
            plan.setdefault(k2, json.loads(json.dumps(v2)))
        if z["ladders"]:
            plan.setdefault("underground", {}).setdefault("ladders", []).extend(z["ladders"])
        # (what the .vox can't hold, kept in <world>.zones.json: ground first, so the voxels win)
        for k2, items in kv.get("keep", {}).items():
            if k2 == "ground":
                plan["ground"] = list(items) + plan["ground"]
            else:
                plan.setdefault(k2, []).extend(items)
        for k2 in ("set", "spread"):
            if k2 in kv:
                plan[k2] = kv[k2]
        if z["foreign"]:
            plan["notes"].append("%d ground tiles in this rectangle belong to other zones." % z["foreign"])
        path = os.path.join(out_dir, "%s.json" % k)
        with open(path, "w") as f:
            json.dump(plan, f, indent=1)
        index["zones"].append({"id": plan["name"], "title": z["title"], "path": "res://" + os.path.relpath(path, ROOT),
                               "centre": [z["centre"][0], z["centre"][1]], "size": z["size"]})
        pic = os.path.join(ROOT, "tools", "zone_plan", "plan_tactics.py")
        if os.path.exists(pic):
            subprocess.run([sys.executable, pic, path, path[:-5] + "_plan.png"], capture_output=True)
    index["warnings"] = warn
    index["errors"] = err
    with open(os.path.join(out_dir, "index.json"), "w") as f:
        json.dump(index, f, indent=1)
    overview(sc, surf, owner, zones, groups, os.path.join(out_dir, "overview.png"))
    lines = ["%s -> %s" % (os.path.relpath(src, ROOT), os.path.relpath(out_dir, ROOT))]
    for k in keys:
        z = zones[k]
        p = z["plan"]
        lines.append("  %-14s %-22s %3dx%-3d m  ground %d, houses %d, walls %d, props %d, steps %d, exits %d%s" % (
            k, z["title"], z["size"][0], z["size"][1], len(p["ground"]), len(p["houses"]), len(p["walls"]),
            len(p["props"]), len(p["steps"]), len(p["exits"]), ", %d foreign tiles" % z["foreign"] if z["foreign"] else ""))
    lines += ["  ERROR " + e for e in err] + ["  warn  " + w for w in warn]
    open(os.path.join(out_dir, "report.txt"), "w").write("\n".join(lines) + "\n")
    print("\n".join(lines))
    return 1 if err else 0


def overview(sc, surf, owner, zones, groups, path):
    """Top-down picture: ground looks, zone outlines and names, objects, gateways."""
    try:
        from PIL import Image, ImageDraw
    except ImportError:
        return
    pal = P.rgba()
    if not surf:
        return
    xs = [c[0] for c in surf]
    ys = [c[1] for c in surf]
    x0, x1, y0, y1 = min(xs) - 1, max(xs) + 1, min(ys) - 1, max(ys) + 1
    S = 12
    img = Image.new("RGB", ((x1 - x0 + 1) * S, (y1 - y0 + 1) * S), (20, 20, 24))
    d = ImageDraw.Draw(img)

    def px(x, y):
        return (x - x0) * S, (y1 - y) * S

    looks = {n: s for s, k, n, _ in P.entries() if k == "look"}
    for (x, y), (yy, lk) in surf.items():
        c = pal[looks.get(lk, P.STEPS)] if lk else pal[P.STEPS]
        f = 0.75 + 0.1 * yy
        c = tuple(max(0, min(255, int(v * f))) for v in c[:3])
        a = px(x, y)
        d.rectangle((a[0], a[1], a[0] + S - 1, a[1] + S - 1), fill=c)
    for kind, name, kv, comp in groups:
        col = {"house": (250, 240, 220), "wall": (60, 50, 46), "gateway": (255, 40, 40), "spawn": (255, 255, 0), "feature": (255, 0, 255)}.get(kind)
        for x, y in {(p[0], p[1]) for p in comp}:
            a = px(x, y)
            if kind == "prop":
                d.ellipse((a[0] + 3, a[1] + 3, a[0] + S - 4, a[1] + S - 4), fill=(30, 90, 30) if name in P.TREES else (230, 150, 60))
            elif col:
                d.rectangle((a[0] + 1, a[1] + 1, a[0] + S - 2, a[1] + S - 2), fill=col, outline=(0, 0, 0))
    for k, z in zones.items():
        bx0, by0, bx1, by1 = z["box"]
        a = px(bx0, by1)
        b = px(bx1 + 1, by0 - 1)
        zc = pal[P.ZONE0 + (sorted(zones).index(k) % P.ZONE_N)][:3]
        d.rectangle((a[0], a[1], b[0] - 1, b[1] - 1), outline=zc, width=2)
        d.text((a[0] + 4, a[1] + 3), z["title"], fill=zc)
    img.save(path)


if __name__ == "__main__":
    if len(sys.argv) < 2:
        print(__doc__)
        sys.exit(2)
    sys.exit(main(sys.argv))
