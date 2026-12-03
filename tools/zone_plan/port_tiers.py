"""One-off port of the Tiers island (references/zones/tiers_test.json) to the map editor's grid:
the surface (the tiers' outlines, the hidden ledge, the pond, the stairs' notch, the ramp's
channel, the shafts' holes - as tests/pixel/setup_tiers.gd rasterised them) and the underworks
(the chambers' floor rects and pools) as 1 m tiles, written as the plan's "ground" (the surface)
and "layers" (the underworks), with "size" and "origin". setup_tiers.gd builds from these after
the port; the old outlines stay in the plan as notes only.
  python3 tools/zone_plan/port_tiers.py
"""
import json, os

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
PLAN = os.path.join(ROOT, "references/zones/tiers_test.json")
X0, Z0, W, D = -21, -17, 42, 36
# (the underworks' chamber styles as the editor's looks; setup_tiers maps them back)
STYLE_LOOK = {"cobble": "cobble", "rock": "rock", "moss": "grass", "temple": "stone", "dirt": "dirt"}


def in_poly(x, z, poly):
    inside = False
    n = len(poly)
    for i in range(n):
        x1, z1 = poly[i]
        x2, z2 = poly[(i + 1) % n]
        if (z1 > z) != (z2 > z) and x < (x2 - x1) * (z - z1) / (z2 - z1) + x1:
            inside = not inside
    return inside


def in_rect(r, x, z):
    return r[0] <= x <= r[2] and r[1] <= z <= r[3]


def in_rect_half(r, x, z):
    return r[0] <= x < r[2] and r[1] <= z < r[3]


def thing(p, lst, id_):
    return next(t for t in p[lst] if t.get("id") == id_)


def surface(p):
    w1 = thing(p, "water", "W1")
    s1 = thing(p, "connectors", "S1")
    r1 = thing(p, "connectors", "R1")
    holes = [c["rect"] for c in p["connectors"] if c["kind"] == "ladder_shaft"]
    g = {}
    for j in range(D):
        for i in range(W):
            x, z = X0 + i + 0.5, Z0 + j + 0.5
            y, lk = -0.5, "sand"  # (the sea floor round the island)
            for t in p["tiers"]:
                if in_poly(x, z, t["poly"]):
                    y, lk = float(t["y"]), t["look"]
            for hd in p["hidden"]:
                if (in_poly(x, z, hd["poly"]) if "poly" in hd else in_rect(hd["rect"], x, z)):
                    y, lk = float(hd["y"]), "dirt"
            if in_rect(w1["rect"], x, z):
                y, lk = round(float(w1["y"]) * 2) / 2, "water"
            if in_rect(s1["rect"], x, z):
                y, lk = 0.0, "sand"
            if in_rect(r1["rect"], x, z):
                y, lk = 2.0, "grass"
            if any(in_rect(h, x, z) for h in holes):
                y, lk = 0.0, "hole"
            g[(i, j)] = (y, lk)
    return g


def underworks(p):
    g = {}
    for ch in p["underground"]["chambers"]:
        for pl in ch.get("pools", []):
            y = round((float(pl["surface"]) + 0.15) * 2) / 2
            for j in range(D):
                for i in range(W):
                    if in_rect_half(pl["rect"], X0 + i + 0.5, Z0 + j + 0.5):
                        g[(i, j)] = (y, "pool")
    for ch in p["underground"]["chambers"]:
        lk = STYLE_LOOK.get(ch.get("style", "rock"), "rock")
        for f in ch["floors"]:
            for j in range(D):
                for i in range(W):
                    if in_rect_half(f, X0 + i + 0.5, Z0 + j + 0.5):
                        old = g.get((i, j))
                        if old is None or old[1] == "pool" or float(f[4]) > old[0]:
                            g[(i, j)] = (float(f[4]), lk)
    return g


def num(v):
    return int(v) if v == int(v) else v


def rects(g):
    """Runs along x stacked down z (as the editor's MapDoc.rows writes them)."""
    out, open_ = [], {}
    for j in range(D):
        now, i = {}, 0
        while i < W:
            t = g.get((i, j))
            e = i + 1
            while e < W and g.get((e, j)) == t:
                e += 1
            if t is not None:
                key = (i, e, t)
                if key in open_:
                    open_[key]["rect"][3] = Z0 + j + 1
                    now[key] = open_[key]
                else:
                    r = {"rect": [X0 + i, Z0 + j, X0 + e, Z0 + j + 1], "y": num(t[0]), "look": t[1]}
                    out.append(r)
                    now[key] = r
            i = e
        open_ = now
    return out


def main():
    p = json.load(open(PLAN))
    p["size"] = [W, D]
    p["origin"] = [X0, Z0]
    p["ground"] = rects(surface(p))
    p["layers"] = [{"name": "underworks", "kind": "underground", "ground": rects(underworks(p))}]
    for ch in p["underground"]["chambers"]:
        ch.pop("floors", None)
        ch.pop("pools", None)
    p["ground_note"] = ("the ground is the map editor's grid: 'ground' the surface, 'layers' the underworks (looks: "
                        "cobble, rock, grass = moss, stone = temple, dirt; pool = water sunk 0.15 under its tile). The "
                        "tiers' / hidden ledge's / pond's outlines are notes now - edit the ground in the Map tab.")
    json.dump(p, open(PLAN, "w"), indent=1)
    print("tiers ported:", len(p["ground"]), "surface rects,", len(p["layers"][0]["ground"]), "underworks rects")


if __name__ == "__main__":
    main()
