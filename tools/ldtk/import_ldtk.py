"""The map design project (references/zones/world.ldtk) -> the plan JSONs the builder reads
(tests/pixel/setup_market_tactics.gd), one per map; only plans whose content changed are
written.

  python3 tools/ldtk/import_ldtk.py            every map
  python3 tools/ldtk/import_ldtk.py gorge      one (or a few)

Heights: an object's height is the painted Height under it unless its own y field is set.
Inferred, so nothing needs typing: a house's base, a wall's foot, a feature's / prop's y, stairs'
from_y (the height under them) and to_y (the height just past their top end), a ladder's facing
(climbed from the low side of the step it stands on), height and foot, a door left unplaced
(the middle of its wall).
"""
import json, os, sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import catalog as C

PX = C.PX


def fields(inst):
    return {f["__identifier"]: f["__value"] for f in inst["fieldInstances"]}


class Map:
    def __init__(self, lv):
        self.lv = lv
        self.w = lv["pxWid"] // PX
        self.d = lv["pxHei"] // PX
        self.f = fields(lv)
        L = {li["__identifier"]: li for li in lv["layerInstances"]}
        self.hg = L["Height"]["intGridCsv"]
        self.lg = L["Ground"]["intGridCsv"]
        self.ents = L["Entities"]["entityInstances"]

    def tile(self, x, z):
        return (min(self.w - 1, max(0, int(x + self.w / 2))), min(self.d - 1, max(0, int(z + self.d / 2))))

    def h(self, x, z):
        i, j = self.tile(x, z)
        v = self.hg[j * self.w + i]
        return C.h_of(v) if v else 0.0

    def h_at(self, i, j):
        if 0 <= i < self.w and 0 <= j < self.d:
            v = self.hg[j * self.w + i]
            return C.h_of(v) if v else 0.0
        return None

    def look(self, i, j):
        v = self.lg[j * self.w + i]
        return C.LOOK_NAMES[v - 1] if 0 < v <= len(C.LOOK_NAMES) else "grass"

    def plan_xy(self, px, py):
        return (px / PX - self.w / 2, py / PX - self.d / 2)

    def rect(self, e):
        """An entity's rect in plan coordinates (any pivot)."""
        x0 = e["px"][0] - e["width"] * e["__pivot"][0]
        y0 = e["px"][1] - e["height"] * e["__pivot"][1]
        a = self.plan_xy(x0, y0)
        b = self.plan_xy(x0 + e["width"], y0 + e["height"])
        return [r3(a[0]), r3(a[1]), r3(b[0]), r3(b[1])]


def r3(v):
    return round(v * 1000) / 1000


def num(v):
    v = r3(float(v))
    return int(v) if v == int(v) else v


def ground_rows(m):
    """The painted tiles as row runs (same height and look merged along x)."""
    out = []
    for j in range(m.d):
        z0 = -m.d / 2 + j
        run = None
        for i in range(m.w + 1):
            v = (m.h_at(i, j), m.look(i, j)) if i < m.w else None
            x0 = -m.w / 2 + i
            if run and v == run[1]:
                continue
            if run:
                out.append({"rect": [num(run[0]), num(z0), num(x0), num(z0 + 1)], "y": num(run[1][0]), "look": run[1][1]})
            run = (x0, v) if v else None
    return out


def ladder(m, x, z):
    """[at, y, height, dir] for a ladder near (x, z): on the biggest step between its tile and a
    neighbour, at the face, climbed from the low side."""
    i, j = m.tile(x, z)
    best = None
    for d, (di, dj) in {"n": (0, -1), "s": (0, 1), "e": (1, 0), "w": (-1, 0)}.items():
        h0, h1 = m.h_at(i, j), m.h_at(i + di, j + dj)
        if h1 is None or h0 is None or h1 == h0:
            continue
        if best is None or abs(h1 - h0) > abs(best[1]):
            best = (d, h1 - h0)
    if best is None:
        return None
    d, dh = best
    opp = {"n": "s", "s": "n", "e": "w", "w": "e"}
    # the face: the edge between the tile and that neighbour; the ladder on the low side of it
    cx, cz = i - m.w / 2 + 0.5, j - m.d / 2 + 0.5
    off = {"n": (0, -0.5), "s": (0, 0.5), "e": (0.5, 0), "w": (-0.5, 0)}[d]
    fx, fz = cx + off[0], cz + off[1]
    low_dir = opp[d] if dh > 0 else d  # (the low side, seen from the face)
    step = {"n": (0, -0.06), "s": (0, 0.06), "e": (0.06, 0), "w": (-0.06, 0)}[low_dir]
    if abs(off[0]) > 0:
        at = [num(fx + step[0]), num(z)]
    else:
        at = [num(x), num(fz + step[1])]
    low = min(m.h_at(i, j), m.h_at(i + {"e": 1, "w": -1}.get(d, 0), j + {"s": 1, "n": -1}.get(d, 0)))
    return [at, num(low), num(abs(dh)), low_dir]


def to_plan(m):
    lf = m.f
    plan = {"name": lf.get("name") or ("map_" + m.lv["identifier"]), "title": lf.get("title") or m.lv["identifier"],
            "size": [m.w, m.d], "spawn": [0, 0], "notes": (lf.get("notes") or "").split("\n") if lf.get("notes") else [],
            "ground": [], "steps": [], "houses": [], "walls": [], "props": [], "features": [], "exits": []}
    by = {}
    for e in m.ents:
        by.setdefault(e["__identifier"], []).append(e)
    for e in by.get("Beyond", []):
        f = fields(e)
        plan["ground"].append({"rect": m.rect(e), "y": num(f["y"]), "look": f["look"], "beyond": True})
    plan["ground"] += ground_rows(m)
    for e in by.get("Steps", []):
        f = fields(e)
        r = m.rect(e)
        cx, cz = (r[0] + r[2]) / 2, (r[1] + r[3]) / 2
        d = f["dir"]
        top = {"n": (cx, r[1] - 0.5), "s": (cx, r[3] + 0.5), "e": (r[2] + 0.5, cz), "w": (r[0] - 0.5, cz)}[d]
        frm = f.get("from_y") if f.get("from_y") is not None else m.h(cx, cz)
        to = f.get("to_y") if f.get("to_y") is not None else m.h(*top)
        plan["steps"].append({"rect": r, "from_y": num(frm), "to_y": num(to), "dir": d})
    for e in by.get("House", []):
        f = fields(e)
        r = m.rect(e)
        cx, cz = (r[0] + r[2]) / 2, (r[1] + r[3]) / 2
        side = f["door_side"]
        at = f.get("door_at")
        if side in ("n", "s"):
            door = [num(at if at is not None else cx), r[1] if side == "n" else r[3], side]
        else:
            door = [r[0] if side == "w" else r[2], num(at if at is not None else cz), side]
        plan["houses"].append({"rect": r, "base_y": num(f["base_y"] if f.get("base_y") is not None else m.h(cx, cz)),
                               "storeys": int(f["storeys"]), "roof": f["roof"], "door": door, "look": f["look"]})
    for e in by.get("Wall", []):
        f = fields(e)
        r = m.rect(e)
        cx, cz = (r[0] + r[2]) / 2, (r[1] + r[3]) / 2
        plan["walls"].append({"rect": r, "y0": num(f["y0"] if f.get("y0") is not None else m.h(cx, cz)), "h": num(f["h"]), "look": f["look"]})
    for e in by.get("Prop", []):
        f = fields(e)
        r = m.rect(e)
        cx, cz = (r[0] + r[2]) / 2, (r[1] + r[3]) / 2
        p = {"kind": f["kind"]}
        if e["width"] != PX or e["height"] != PX:
            p["rect"] = r
        else:
            p["at"] = [num(cx), num(cz)]
        p["y"] = num(f["y"] if f.get("y") is not None else m.h(cx, cz))
        if f.get("params"):
            p.update(json.loads(f["params"]))
        plan["props"].append(p)
    for e in by.get("Feature", []):
        f = fields(e)
        r = m.rect(e)
        cx, cz = (r[0] + r[2]) / 2, (r[1] + r[3]) / 2
        params = json.loads(f["params"]) if f.get("params") else {}
        shape = params.pop("_shape", None)
        kind = f["kind"]
        x = {"kind": kind}
        if shape == "rect" or (shape is None and C.FEATURE_KINDS.get(kind) is not None):
            x["rect"] = r
        else:
            x["at"] = [num(cx), num(cz)]
        x["y"] = num(f["y"] if f.get("y") is not None else m.h(cx, cz))
        if f.get("dir") and f["dir"] != "auto":
            x["dir"] = f["dir"]
        if kind == "ladder" and (not f.get("dir") or f["dir"] == "auto"):
            lad = ladder(m, cx, cz)
            if lad:
                x["at"], low, x["height"], x["dir"] = lad
                if f.get("y") is None:
                    x["y"] = low
        if f.get("look"):
            x["look"] = f["look"]
        if f.get("note"):
            x["note"] = f["note"]
        if params.pop("_noy", False):
            x.pop("y", None)
        x.update(params)
        plan["features"].append(x)
    for e in by.get("Exit", []):
        f = fields(e)
        x, z = m.plan_xy(*e["px"])
        plan["exits"].append({"at": [num(x), num(z)], "to": f["to"]})
    for e in by.get("Spawn", [])[:1]:
        x, z = m.plan_xy(*e["px"])
        plan["spawn"] = [num(x), num(z)]
    return plan


def main(argv):
    # (retired 2026-12-03: the maps are edited in the Godot Map tab now - addons/n64_map_editor -
    # and an import would overwrite those plans; FORCE=1 to run it anyway)
    if not os.environ.get("FORCE"):
        sys.exit("LDtk import retired: maps are edited in the Godot Map tab (FORCE=1 to overwrite the plans anyway)")
    only = set(a for a in argv[1:] if not a.startswith("-"))
    proj = json.load(open(C.LDTK))
    changed = []
    for lv in proj["levels"]:
        mid = lv["identifier"]
        if only and mid not in only:
            continue
        m = Map(lv)
        plan = to_plan(m)
        path = C.plan_path(mid, m.f.get("set"))
        old = json.load(open(path)) if os.path.exists(path) else None
        if old != plan:
            os.makedirs(os.path.dirname(path), exist_ok=True)
            json.dump(plan, open(path, "w"), indent=1)
            changed.append(mid)
    print("imported; changed:", " ".join(changed) if changed else "none")
    return changed


if __name__ == "__main__":
    main(sys.argv)
