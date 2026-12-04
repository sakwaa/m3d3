#!/usr/bin/env python3
"""Spread the market town's maps out (user, 2026-12-03: "3x across", "spread + auto-dress").

The seven town-set plans (references/zones/market_tactics_<map>.json) are scaled K times across
about their centres, the space between things growing while the things keep their size:

- size, ground rects (terraces, paths, "beyond" ground), exits, spawn, trees, lamps and the
  other loose props: positions scaled;
- houses keep their footprint, centred on the scaled centre; their doors move with them;
- props and features within ATTACH m of a house (crates, lines, the waterwheel, the kiln) keep
  their offset from that house;
- thin things (walls, hedges: an axis under THIN m) keep their thickness on the scaled line and
  stretch along their length;
- stairs stretch along their terrace edge (filling the wider gap between the retaining walls),
  keep their run, anchored to the high side's edge;
- bridges stretch along their crossing (the wider river), keep their width;
- forests scale, their tree counts doubled;
- the monument keeps its distance past the north edge.

Writes the plans in place and stamps them "spread": K (it refuses to spread twice).
    python3 tools/zone_plan/spread_town.py [--k 2] [map ...]
(3x was tried first and came out too empty and heavy - 30-50k triangles a map; 2x is in use.)
"""
import json
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
MAPS = ["plaza", "green", "lanes", "riverside", "hillside", "mill", "kiln"]
K = 2
THIN = 1.0
ATTACH = 2.0


def path(m):
    return os.path.join(ROOT, "references/zones/market_tactics_%s.json" % m)


def sc(v):
    return round(v * K, 3)


def centre(r):
    return ((r[0] + r[2]) * 0.5, (r[1] + r[3]) * 0.5)


def near(p, r, d):
    return r[0] - d <= p[0] <= r[2] + d and r[1] - d <= p[1] <= r[3] + d


def rect_keep(r, c):
    """r's size about the new centre c."""
    hx = (r[2] - r[0]) * 0.5
    hz = (r[3] - r[1]) * 0.5
    return [round(c[0] - hx, 3), round(c[1] - hz, 3), round(c[0] + hx, 3), round(c[1] + hz, 3)]


def rect_thin(r):
    """thin axes keep their thickness on the scaled line; the others scale."""
    out = list(r)
    for a in (0, 1):
        lo, hi = r[a], r[a + 2]
        if hi - lo <= THIN:
            m = (lo + hi) * 0.5
            out[a], out[a + 2] = round(m * K - (hi - lo) * 0.5, 3), round(m * K + (hi - lo) * 0.5, 3)
        else:
            out[a], out[a + 2] = sc(lo), sc(hi)
    return out


EDGE = 1.0  # (things within this of the map's edge stay that far from it: gateways, the back row)


def spread(m):
    d = json.load(open(path(m)))
    if d.get("spread"):
        print("%s: already spread x%s - left" % (m, d["spread"]))
        return
    half = (d["size"][0] * 0.5, d["size"][1] * 0.5)
    half_z = half[1]

    def edge_shift(a, lo, hi):
        """the move along axis a of a span lo..hi touching the map's edge (None: not at one)."""
        if lo <= -half[a] + EDGE:
            return -half[a] * (K - 1)
        if hi >= half[a] - EDGE:
            return half[a] * (K - 1)
        return None

    def axis_move(a, lo, hi):
        e = edge_shift(a, lo, hi)
        return e if e is not None else (lo + hi) * 0.5 * (K - 1)
    d["size"] = [d["size"][0] * K, d["size"][1] * K]
    d["spawn"] = [sc(d["spawn"][0]), sc(d["spawn"][1])]
    for g in d["ground"]:
        g["rect"] = [sc(v) for v in g["rect"]]
    # houses: same footprint at the scaled centre; remember each one's move
    moves = []
    for h in d["houses"]:
        old = list(h["rect"])
        dx = axis_move(0, old[0], old[2])
        dz = axis_move(1, old[1], old[3])
        h["rect"] = [round(old[0] + dx, 3), round(old[1] + dz, 3), round(old[2] + dx, 3), round(old[3] + dz, 3)]
        if "door" in h:
            h["door"] = [round(h["door"][0] + dx, 3), round(h["door"][1] + dz, 3)] + h["door"][2:]
        moves.append((old, dx, dz))

    def house_move(p):
        best = None
        for old, dx, dz in moves:
            if near(p, old, ATTACH):
                cx, cz = centre(old)
                dd = (p[0] - cx) ** 2 + (p[1] - cz) ** 2
                if best is None or dd < best[0]:
                    best = (dd, dx, dz)
        return None if best is None else (best[1], best[2])

    def place_point(p):
        mv = house_move(p)
        if mv:
            return [round(p[0] + mv[0], 3), round(p[1] + mv[1], 3)]
        return [round(p[0] + axis_move(0, p[0], p[0]), 3), round(p[1] + axis_move(1, p[1], p[1]), 3)]

    for s in d["steps"]:
        r = s["rect"]
        dr = s["dir"]
        if dr in ("e", "w"):
            edge = r[2] if dr == "e" else r[0]
            run = r[2] - r[0]
            x0 = sc(edge) - run if dr == "e" else sc(edge)
            s["rect"] = [round(x0, 3), sc(r[1]), round(x0 + run, 3), sc(r[3])]
        else:
            edge = r[3] if dr == "s" else r[1]
            run = r[3] - r[1]
            z0 = sc(edge) - run if dr == "s" else sc(edge)
            s["rect"] = [sc(r[0]), round(z0, 3), sc(r[2]), round(z0 + run, 3)]
    def thin(r):
        out = rect_thin(r)
        for a in (0, 1):
            if r[a + 2] - r[a] <= THIN:
                e = edge_shift(a, r[a], r[a + 2])
                if e is not None:
                    out[a], out[a + 2] = round(r[a] + e, 3), round(r[a + 2] + e, 3)
        return out

    for w in d["walls"]:
        w["rect"] = thin(w["rect"])
    for p in d["props"]:
        if "rect" in p:
            r = p["rect"]
            c = centre(r)
            if p["kind"] in ("line", "bench", "cart", "stall", "rack"):
                p["rect"] = rect_keep(r, place_point(c))
            else:
                p["rect"] = thin(r)
        if "at" in p:
            p["at"] = place_point(p["at"])
    for f in d["features"]:
        k = f["kind"]
        if k == "monument":
            # (its distance past the north edge kept)
            past = -half_z - f["at"][1]
            f["at"] = [sc(f["at"][0]), round(-half_z * K - past, 3)]
            continue
        if k == "forest":
            f["rect"] = [sc(v) for v in f["rect"]]
            f["n"] = int(f.get("n", 6)) * 2
            continue
        if k == "bridge":
            r = f["rect"]
            c = (centre(r)[0] * K, centre(r)[1] * K)
            if f.get("dir") == "ew":
                hz = (r[3] - r[1]) * 0.5
                f["rect"] = [sc(r[0]), round(c[1] - hz, 3), sc(r[2]), round(c[1] + hz, 3)]
            else:
                hx = (r[2] - r[0]) * 0.5
                f["rect"] = [round(c[0] - hx, 3), sc(r[1]), round(c[0] + hx, 3), sc(r[3])]
            continue
        if "rect" in f:
            r = f["rect"]
            if min(r[2] - r[0], r[3] - r[1]) <= THIN:
                f["rect"] = thin(r)
            else:
                f["rect"] = rect_keep(r, place_point(centre(r)))
        if "at" in f:
            f["at"] = place_point(f["at"])
    for e in d["exits"]:
        e["at"] = [sc(e["at"][0]), sc(e["at"][1])]
    d["spread"] = K
    d.setdefault("notes", []).append(
        "Spread x%d across (user 2026-12-03 'spread + auto-dress'; 2x after 3x proved too empty, 2026-12-04): tools/zone_plan/spread_town.py - "
        "the space between things scaled, houses / props kept their size; the builder auto-dresses the new room." % K)
    json.dump(d, open(path(m), "w"), indent=1)
    print("%s: spread to %s" % (m, d["size"]))


if __name__ == "__main__":
    args = sys.argv[1:]
    if "--k" in args:
        i = args.index("--k")
        K = int(args[i + 1])
        del args[i:i + 2]
    for m in (args or MAPS):
        spread(m)
