#!/usr/bin/env python3
"""The fog gorges' first plans (user 2026-12-10): one deep gorge ringing the town, a map on each
side (fog_s / fog_w / fog_e / fog_n) between the town and the next region. Its floor lies under a
sea of thick milky fog (FogSea: you need gear to breathe in it); under the fog the air clears, and
that's where the exploring is - hidden below it, not lost in it.

Each map is the same cross-section turned to its side: the town's rim, the chasm (22 m across,
fog from 3 m under the rims down to 8 m, the floor at 12), the far rim; a plank bridge over the
fog; a ladder down the town-side wall to a shelf; an old paved road along the bottom, a pool,
crystals, an old cache. The chasm runs on past the map's ends ("beyond" holes) under the fog.

Writes references/zones/fog/fog_<side>.json; refuses to overwrite (they're edited in the Map
tab after) unless FORCE=1.
    python3 tools/zone_plan/fog_plans.py
"""
import json
import math
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "references", "zones", "fog")

TOP = -3.0     # the fog's top (plan y)
BASE = -8.0    # where it clears
FLOOR = -12.0
BOTTOM = -14.0
MILK = [0.86, 0.87, 0.85]
# canonical frame: u along the gorge, v across it (the town's side negative)
HALF_U = 30
TOWN_RIM = (-20, -10)
CHASM = (-10, 12)
FAR_RIM = (12, 20)
BEYOND = 60  # (the chasm on past each end)

MAPS = {
    # side: (town exit name, far exit name, town rim y, far rim y, title bit, note)
    "fog_s": ("Kiln Street", "The Edge", 0.0, 1.0, "The South Crossing (to the desert)",
              "South of Kiln Street: the road to the desert crosses the gorge on an old plank bridge."),
    "fog_w": ("Riverside", "The Causeway", 0.5, 0.5, "The West Crossing (to the bay)",
              "West of Riverside: the shipwrights' road crosses to the Causeway; the river must fall into the gorge somewhere upstream."),
    "fog_e": ("Hillside", "The Gorge", 1.0, 1.0, "The East Crossing (to the old forest)",
              "East of Hillside: the forest road crosses before it reaches the river's own gorge."),
    "fog_n": ("Mill Row", "Upstream (outside)", 0.0, 0.0, "The North Crossing (upstream)",
              "North of Mill Row: the way upstream - nothing past it built yet."),
}


def xf(side, u, v):
    """canonical (u, v) -> plan (x east, z south)"""
    return {"fog_s": (u, v), "fog_n": (u, -v), "fog_e": (v, u), "fog_w": (-v, u)}[side]


def rect(side, u0, v0, u1, v1):
    a = xf(side, u0, v0)
    b = xf(side, u1, v1)
    return [min(a[0], b[0]), min(a[1], b[1]), max(a[0], b[0]), max(a[1], b[1])]


def pt(side, u, v):
    return list(xf(side, u, v))


def dir_of(side, d):
    """a canonical direction ("s" = +v, across towards the far rim) on this side's map"""
    plus_v = {"fog_s": "s", "fog_n": "n", "fog_e": "e", "fog_w": "w"}[side]
    minus_v = {"s": "n", "n": "s", "e": "w", "w": "e"}[plus_v]
    return plus_v if d == "s" else minus_v


def plan(side):
    town_to, far_to, yt, yf, title, note = MAPS[side]
    ns = side in ("fog_s", "fog_n")
    size = [2 * HALF_U, 40] if ns else [40, 2 * HALF_U]
    deck = max(yt, yf)
    g = []
    # the rims, the chasm a hole down to the underground (on past the ends: beyond)
    g.append({"rect": rect(side, -HALF_U, TOWN_RIM[0], HALF_U, TOWN_RIM[1]), "y": yt, "look": "grass"})
    g.append({"rect": rect(side, -HALF_U, FAR_RIM[0], HALF_U, FAR_RIM[1]), "y": yf, "look": "grass"})
    # (a band of bare rock along each lip)
    g.append({"rect": rect(side, -HALF_U, TOWN_RIM[1] - 1.5, HALF_U, TOWN_RIM[1]), "y": yt, "look": "stone"})
    g.append({"rect": rect(side, -HALF_U, FAR_RIM[0], HALF_U, FAR_RIM[0] + 1.5), "y": yf, "look": "stone"})
    # the road to the bridge
    g.append({"rect": rect(side, -1.5, TOWN_RIM[0], 1.5, TOWN_RIM[1]), "y": yt, "look": "dirt"})
    g.append({"rect": rect(side, -1.5, FAR_RIM[0], 1.5, FAR_RIM[1]), "y": yf, "look": "dirt"})
    g.append({"rect": rect(side, -HALF_U, CHASM[0], HALF_U, CHASM[1]), "y": FLOOR, "look": "hole"})
    for s in (-1, 1):
        u0, u1 = sorted((s * HALF_U, s * (HALF_U + BEYOND)))
        g.append({"rect": rect(side, u0, CHASM[0], u1, CHASM[1]), "y": FLOOR, "look": "hole", "beyond": True})
    steps = []
    if yt < deck:
        # (up to the deck on the town's side)
        steps.append({"rect": rect(side, -1.5, TOWN_RIM[1] - 2, 1.5, TOWN_RIM[1]), "from_y": yt, "to_y": deck, "dir": dir_of(side, "s")})
    if yf < deck:
        steps.append({"rect": rect(side, -1.5, FAR_RIM[0], 1.5, FAR_RIM[0] + 2), "from_y": yf, "to_y": deck, "dir": dir_of(side, "n")})
    features = [
        {"kind": "bridge", "rect": rect(side, -1.5, CHASM[0] - 0.5, 1.5, CHASM[1] + 0.5), "y": deck, "dir": "ns" if ns else "ew",
         "look": "wood", "note": "the old plank bridge over the fog"},
    ]
    props = []
    # (fall-stones, not plain boulders: the Long Rain's leavings - references/story/the_long_rain.md)
    for (u, v, k) in [(-9, -15, "fallstone"), (14, -17, "fallstone"), (-20, 16, "fallstone"), (22, 15, "fallstone"),
                      (4, -13, "lamp"), (-4, 15, "lamp"), (-14, -13, "sign")]:
        if k == "sign":
            features.append({"kind": "sign", "at": pt(side, u, v), "y": yt,
                             "text": "The gorge. Don't go down without a mask - the fog takes your breath."})
            continue
        x, z = xf(side, u, v)
        props.append({"kind": k, "at": [x, z], "y": yt if v < 0 else yf})
    exits = [{"at": pt(side, 0, TOWN_RIM[0]), "to": town_to}, {"at": pt(side, 0, FAR_RIM[1]), "to": far_to}]
    ch = rect(side, -HALF_U, CHASM[0], HALF_U, CHASM[1])
    # under the fog: a shelf under the ladder, the old road along the bottom, a pool, a far shelf
    under = [
        {"rect": ch, "y": FLOOR, "look": "rock"},
        {"rect": rect(side, -12, -6, 4, 0), "y": FLOOR, "look": "dirt"},
        {"rect": rect(side, 20, 5, 28, 9), "y": FLOOR, "look": "dirt"},
        {"rect": rect(side, -HALF_U, CHASM[0], HALF_U, CHASM[0] + 3), "y": FLOOR + 1.5, "look": "rock"},
        {"rect": rect(side, -HALF_U, 1, HALF_U, 4), "y": FLOOR, "look": "stone"},
        {"rect": rect(side, -HALF_U, CHASM[1] - 3, -8, CHASM[1]), "y": FLOOR + 1.0, "look": "rock"},
        {"rect": rect(side, -24, -4, -14, 0), "y": FLOOR + 0.5, "look": "grass"},
        {"rect": rect(side, 8, -5, 18, 0), "y": FLOOR, "look": "pool"},
    ]
    ladder_at = pt(side, -4, CHASM[0] + 0.25)
    shelf = FLOOR + 1.5
    under_feats = [
        {"kind": "crystals", "at": pt(side, 20, 9), "n": 3},
        {"kind": "crystals", "at": pt(side, -18, 6), "n": 2},
        {"kind": "stalagmites", "at": pt(side, 25, -2), "n": 3},
        {"kind": "boulder", "at": pt(side, -6, 8)},
        {"kind": "boulder", "at": pt(side, 4, -3)},
        {"kind": "mushrooms", "at": pt(side, -20, -2), "n": 4},
        {"kind": "ferns", "at": pt(side, -16, -1), "n": 3},
        {"kind": "chest", "at": pt(side, -26, 10)},
        {"kind": "barrels", "at": pt(side, 12, 9), "n": 2},
        {"kind": "crates", "at": pt(side, 14, 10), "n": 2},
        # (the Long Rain under the fog: a shelter door from the digging years by the ladder, a fallen
        # piece of the ring along the floor, two big fall-stones)
        # (in its own rock outcrop, facing south - the camera always looks north, so a door in a
        # gorge wall faced away or showed edge-on)
        {"kind": "shelter_door", "at": pt(side, 6, -4), "face": [0, 1], "outcrop": True},
        {"kind": "girder", "at": pt(side, -10, 6), "length": 12.0,
         "yaw": math.degrees(math.atan2(xf(side, 1, 0)[0], xf(side, 1, 0)[1]))},
        {"kind": "fallstone", "at": pt(side, 16, -6), "size": 2.2},
        {"kind": "fallstone", "at": pt(side, -24, 7), "size": 1.6},
    ]
    lamps = []
    for (u, v, r, col, s) in [(20, 9, 6, [0.75, 0.95, 1.0], 0.9), (-18, 6, 5, [0.75, 0.95, 1.0], 0.8),
                              (-4, -8.5, 6, [0.95, 0.96, 0.92], 0.7), (13, -2, 7, [0.9, 0.95, 1.0], 0.6)]:
        x, z = xf(side, u, v)
        lamps.append({"at": [x, FLOOR + 1.5, z], "radius": r, "color": col, "strength": s})
    return {
        "name": side,
        "title": "Fog Gorge: " + title,
        "size": size,
        "spawn": pt(side, 0, TOWN_RIM[0] + 4),
        "notes": [
            note,
            "The gorge rings the whole town (user 2026-12-10, after The Gorge): a sea of thick milky fog fills it from 3 m under the rims down to 8 m - you need the mask to breathe in it - and under that the air's clear again. The exploring is down there, hidden under the fog.",
            "A ladder down the town-side wall beside the bridge to a shelf; an old paved road along the bottom, a pool, crystals, an old cache.",
        ],
        "ground": g,
        "steps": steps,
        "houses": [],
        "walls": [],
        "props": props,
        "features": features,
        "exits": exits,
        "fog": {"rects": [rect(side, -(HALF_U + BEYOND), CHASM[0], HALF_U + BEYOND, CHASM[1])], "top": TOP, "base": BASE, "color": MILK},
        "underground": {
            "note": "under the fog: clear air, the old road along the gorge's bottom",
            "edges": {"north": ch[1], "west": ch[0], "south": ch[3], "east": ch[2]},
            "open": ["s"],
            "wall_top": TOP,
            "bottom": BOTTOM,
            "cut_y": TOP - 1.01,  # (the cut down at the terrain's base: no skirt of rim left over the floor)
            "water": [0.5, 0.66, 0.7],
            "ladders": [{"at": ladder_at, "y0": shelf, "y1": yt, "dir": dir_of(side, "s")}],
            "lamps": lamps,
            "features": under_feats,
        },
        "layers": [{"name": "under the fog", "kind": "underground", "ground": under}],
    }


def main():
    os.makedirs(OUT, exist_ok=True)
    for side in MAPS:
        path = os.path.join(OUT, side + ".json")
        if os.path.exists(path) and os.environ.get("FORCE") != "1":
            print("exists (FORCE=1 to overwrite):", path)
            continue
        with open(path, "w") as f:
            json.dump(plan(side), f, indent=1)
        print("wrote", path)


if __name__ == "__main__":
    sys.exit(main())
