"""The old forest east of Hillside (user 2026-12-02, refs ff1 - ff6): deep green canopy over grey
stone - cliffs, terraces, arch bridges - and rivers through it. Three tactics maps:
  1. The Gorge: a river cut deep through grey rock under the trees, an old stone arch bridge
     over it, a side stream falling in (ff2, ff5).
  2. Mossbridge: a woodcutters' hamlet on stone terraces over the river, arch bridges, a mill
     (ff1, ff3).
  3. The Citadel Gate: a tall fall into a green pool, a plank bridge, the stream's weir (the
     forked gate the citadel's wheel waits on) and a pale rock gate carved into the cliff, the
     way down into the forest citadel (ff4, ff6).
The river: out of the pool, west through Mossbridge, south down the Gorge and away. Layout
principles only; nothing copied.

Writes references/zones/forest/forest_{gorge,hamlet,gate}.json (plan_tactics.py format; the
ground as row runs of 1 m tiles where it's curved).
  python3 tools/zone_plan/forest_plans.py
"""
import json, math, os, sys

# (the maps are designed in LDtk now - references/zones/world.ldtk, tools/ldtk/README.md; this
# script made the first drafts and would overwrite the LDtk-imported plans: FORCE=1 to run it)
if not os.environ.get("FORCE") and os.path.exists(os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../references/zones/world.ldtk")):
    sys.exit("plans come from references/zones/world.ldtk now (tools/ldtk); FORCE=1 to overwrite them anyway")

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../references/zones/forest")
os.makedirs(OUT, exist_ok=True)


def jitter(i, j, seed):
    h = (i * 73856093) ^ (j * 19349663) ^ (seed * 83492791)
    h = (h ^ (h >> 13)) * 1274126177 & 0xFFFFFFFF
    return ((h & 0xFFFF) / 65535.0) * 2.0 - 1.0


def smooth(x, z, cell, seed):
    gx, gz = x / cell, z / cell
    i, j = math.floor(gx), math.floor(gz)
    fx, fz = gx - i, gz - j
    fx, fz = fx * fx * (3 - 2 * fx), fz * fz * (3 - 2 * fz)
    a = jitter(i, j, seed) * (1 - fx) + jitter(i + 1, j, seed) * fx
    b = jitter(i, j + 1, seed) * (1 - fx) + jitter(i + 1, j + 1, seed) * fx
    return a * (1 - fz) + b * fz


def rows(size, tile):
    w, d = size
    out = []
    for j in range(d):
        z0 = -d / 2 + j
        run = None
        for i in range(w + 1):
            x0 = -w / 2 + i
            v = tile(x0 + 0.5, z0 + 0.5) if i < w else None
            if run and v == run[1]:
                continue
            if run:
                y, look = run[1]
                out.append({"rect": [run[0], z0, x0, z0 + 1], "y": y, "look": look})
            run = (x0, v) if v else None
    return out


def g(r, y, look, beyond=False):
    o = {"rect": r, "y": y, "look": look}
    if beyond:
        o["beyond"] = True
    return o


def p(kind, at, y):
    return {"kind": kind, "at": at, "y": y}


def f(kind, y, **k):
    o = {"kind": kind, "y": y}
    o.update(k)
    return o


def st(r, a, b, dr):
    return {"rect": r, "from_y": a, "to_y": b, "dir": dr}


def house(r, y, n, door, roof="gable", look="plaster"):
    return {"rect": r, "base_y": y, "storeys": n, "roof": roof, "door": door, "look": look}


def floor_look(x, z, seed, rockiness=0.0):
    """Deep forest floor: moss-green grass with grey rock showing through in patches."""
    n = smooth(x, z, 4.0, seed) * 0.8 + smooth(x, z, 1.7, seed + 5) * 0.2
    return "rock" if n > 0.72 - rockiness else "grass"


# ---- 1. The Gorge (from Hillside: west) ------------------------------------------------------
def gorge_cx(z):
    return -1.5 + 2.0 * math.sin(z * 0.25)


def gorge_tile(x, z):
    cx = gorge_cx(z)
    hw = 2.3 + 0.5 * jitter(int(z + 50), 3, 1)
    d = abs(x - cx)
    if d < hw:
        return (-1.0, "water")
    y = 1.0 if x < -12 else 2.0
    if x > 8 and z < -7:
        y = 3.0
    # (the side stream: off the east edge along z -9, falling into the gorge)
    if abs(z + 9.0) < 1.0 and x > cx + hw:
        return (y - 0.5, "stream")
    look = "rock" if d < hw + 1.2 else floor_look(x, z, 21, 0.15 if d < hw + 4 else 0.0)
    return (y, look)


gorge = {
    "name": "forest_gorge", "title": "The Old Forest 1: The Gorge (from Hillside)",
    "size": [34, 32], "spawn": [-14, 2],
    "notes": [
        "East of Hillside (user 2026-12-02): the road leaves the hill under the first trees and comes to the river's gorge - the water three metres down between grey rock walls (ff2, ff5).",
        "An old stone arch bridge carries the road over it (deck y 2); a second, broken one upstream. A side stream runs off the north-east terrace (y 3) and falls into the gorge.",
        "Deep green: thick trees on both rims, mossy boulders, ferns, fallen logs; stepping stones and lily pads in the slow water downstream.",
        "Exits: west back to Hillside (y 1), north up to Mossbridge (y 2).",
    ],
    "ground": [g([-40, -40, 40, 40], 2.0, "grass", True), g([-6, 16, -1, 40], -1.0, "water", True),
               g([-40, -1, -17, 5], 1.0, "dirt", True)]
    + rows((34, 32), gorge_tile)
    + [g([-17, 1, -12, 3], 1.0, "dirt"), g([-10, 1, -5, 3], 2.0, "dirt"), g([3, 1, 6, 3], 2.0, "dirt"),
       g([5, -16, 7, 1], 2.0, "dirt")],
    "steps": [st([-12, 1, -10, 3], 1.0, 2.0, "e"), st([9, -7, 11, -5], 2.0, 3.0, "n")],
    "props": [
        p("boulder", [-8, -6], 2.0), p("boulder", [11, 6], 2.0), p("boulder", [-1, 9], -1.0), p("boulder", [2, -3], -1.0),
        p("boulder", [-14, -10], 2.0), p("fern", [-9, -3], 2.0), p("fern", [10, 9], 2.0), p("fern", [-13, 8], 1.0),
        p("fern", [13, -12], 3.0), p("fern", [4, 11], 2.0), p("log", [-11, 12], 2.0), p("log", [12, 2], 2.0),
        p("stump", [-7, 8], 2.0), p("stump", [9, -2], 2.0),
        p("stepstone", [-2, 12], -1.0), p("stepstone", [-1, 13.5], -1.0), p("lily", [0.5, 10], -1.0), p("lily", [-3, 14], -1.0),
        p("lantern", [-5.5, 0.5], 2.0), p("lantern", [3.5, 3.5], 2.0),
    ],
    "features": [
        f("arch_bridge", 2.0, rect=[-5, 1, 3, 3], dir="ew", note="the old stone arch bridge: deck y 2, an arch down to the water"),
        f("arch_bridge", 2.0, rect=[-6, -14, -3, -12], dir="ew", broken=True, note="a broken bridge upstream: its west half only"),
        f("bridge", 2.0, rect=[4.5, -10.2, 7.5, -7.8], dir="ns", note="the road over the side stream"),
        f("forest", 2.0, rect=[-17, -16, -6, -2], n=9), f("forest", 2.0, rect=[-17, 5, -5, 16], n=9),
        f("forest", 2.0, rect=[4, 5, 17, 16], n=9), f("forest", 3.0, rect=[9, -16, 17, -10], n=4),
        f("forest", 2.0, rect=[-40, -40, 40, -17], n=12), f("forest", 2.0, rect=[-40, 17, 40, 40], n=12),
        f("forest", 2.0, rect=[17, -16, 40, 16], n=10),
    ],
    "exits": [{"at": [-17, 2], "to": "Hillside"}, {"at": [6, -16], "to": "Mossbridge"}],
}


# ---- 2. Mossbridge (the hamlet) --------------------------------------------------------------
def hamlet_tile(x, z):
    # the river: in from the east at z 6, west to x 0, then south out at x 0
    river = (x > -1.5 and 4.5 < z < 7.5) or (abs(x) < 1.6 and z >= 4.5)
    if river:
        return (-1.0, "water")
    y = 2.0 if z > 8 else (3.0 if z > -5 else 4.0)
    near = (x > -2.8 and 3.4 < z < 8.6) or (abs(x) < 2.8 and z >= 3.4)
    look = "rock" if near else floor_look(x, z, 33, 0.0)
    return (y, look)


hamlet = {
    "name": "forest_hamlet", "title": "The Old Forest 2: Mossbridge (the woodcutters' hamlet)",
    "size": [34, 32], "spawn": [6, 13],
    "notes": [
        "Woodcutters' houses on stone terraces over the river (ff1, ff3): plaster and timber under red shingles, grey stone below; gardens, fences, lanterns.",
        "The river comes in from the falls (east), runs west under the hamlet's arch bridge and turns south down to the Gorge; a mill wheel turns in it.",
        "Terraces: y 2 by the south road, 3 along the river, 4 up the north; stairs between.",
        "Exits: south down to the Gorge (y 2), east on to the Citadel Gate (y 3).",
    ],
    "ground": [g([-40, -40, 40, 40], 3.0, "grass", True), g([-1.5, 16, 1.5, 40], -1.0, "water", True),
               g([17, 4.5, 40, 7.5], -1.0, "water", True)]
    + rows((34, 32), hamlet_tile)
    + [g([5, 10, 7, 16], 2.0, "dirt"), g([5, -4, 7, 4], 3.0, "cobble"), g([-12, -6, 17, -2], 3.0, "cobble"),
       g([-12, -15, -10, -6], 4.0, "cobble"), g([2, -15, 4, -6], 4.0, "cobble")],
    "steps": [st([5, 8, 7, 10], 2.0, 3.0, "n"), st([-12, -8, -10, -6], 3.0, 4.0, "n"), st([2, -8, 4, -6], 3.0, 4.0, "n")],
    "houses": [
        house([-15, -14, -11, -10], 4.0, 2, [-13, -10, "s"]), house([-7, -15, -2, -11], 4.0, 2, [-4.5, -11, "s"]),
        house([6, -15, 10, -11], 4.0, 1, [8, -11, "s"], look="stone"), house([12, -15, 16, -10], 4.0, 2, [14, -10, "s"]),
        house([-15, -1, -11, 3], 3.0, 1, [-13, -1, "n"], look="stone"), house([9, 0, 13, 4], 3.0, 2, [11, 0, "n"]),
        house([10, 10, 14, 14], 2.0, 1, [10, 12, "w"]),
    ],
    "walls": [
        {"rect": [-10, 9, -3, 9.3], "y0": 2.0, "h": 0.9, "look": "fence"},
        {"rect": [-16, 4, -5, 4.3], "y0": 3.0, "h": 0.9, "look": "fence"},
    ],
    "props": [
        p("bed", [-9, -9], 4.0), p("bed", [0, -12], 4.0), p("bed", [-8, 1], 3.0),
        p("lantern", [4.4, -3], 3.0), p("lantern", [7.6, 4], 3.0), p("lantern", [-9.6, -6.4], 3.0), p("lantern", [15, -6.4], 3.0),
        p("crate", [14, 1], 3.0), p("barrel", [8.4, 1.5], 3.0), p("well", [-3, -4], 3.0),
        p("fern", [-14, 12], 2.0), p("fern", [15, 8.5], 2.0), p("stump", [-6, 13], 2.0), p("log", [-12, 14], 2.0),
        p("boulder", [3, 13], 2.0), p("tree", [-6, -6], 4.0), p("tree", [16, 1], 3.0),
    ],
    "features": [
        f("arch_bridge", 3.0, rect=[5, 4, 7, 8], dir="ns", note="the hamlet's arch bridge over the river"),
        f("bridge", 2.0, rect=[-2.5, 11, 2.5, 13], dir="ew", look="wood", note="a footbridge to the west gardens"),
        f("waterwheel", -1.0, at=[11.5, 6], r=1.4, note="the mill's wheel"),
        f("forest", 2.0, rect=[-17, 9, -4, 16], n=5), f("forest", 3.0, rect=[-17, -4, -12, 3], n=2),
        f("forest", 3.0, rect=[-40, -40, 40, -17], n=14), f("forest", 3.0, rect=[-40, -16, -17, 40], n=10),
        f("forest", 3.0, rect=[17, -16, 40, 4], n=8), f("forest", 3.0, rect=[17, 8, 40, 40], n=8),
    ],
    "exits": [{"at": [6, 16], "to": "The Gorge"}, {"at": [17, -4], "to": "The Citadel Gate"}],
}


# ---- 3. The Citadel Gate -----------------------------------------------------------------------
POOL_C = (6.0, 1.0)


def gate_tile(x, z):
    dp = math.hypot(x - POOL_C[0], (z - POOL_C[1]) * 1.15) + 0.6 * jitter(int(x + 50), int(z + 50), 4)
    # the river out of the pool: south-west to the west edge at z 6
    t = max(0.0, min(1.0, (x + 17.0) / (POOL_C[0] + 17.0)))
    rz = 6.0 + (POOL_C[1] - 6.0) * t * t
    in_river = x < POOL_C[0] and abs(z - rz) < 1.6
    if dp < 3.6 or in_river:
        return (-1.0, "water")
    high = z < -8 or (x > 2 and z < -4)
    y = 5.0 if high else 3.0
    # the stream on the high terrace: in from the east at z -9, west to x 6, south to the lip
    if high and ((abs(z + 9.0) < 1.0 and x > 5.0) or (abs(x - 6.0) < 1.0 and -10.0 < z < -4)):
        return (y - 0.5, "stream")
    if abs(x - 6.0) < 1.0 and -4.0 <= z < -2.0:
        return (2.5, "stream")  # (below the fall's first drop, on to the pool)
    near = dp < 5.0 or (in_river is False and x < POOL_C[0] and abs(z - rz) < 2.8)
    look = "rock" if near else floor_look(x, z, 47, 0.2 if high else 0.0)
    return (y, look)


gate = {
    "name": "forest_gate", "title": "The Old Forest 3: The Citadel Gate",
    "size": [34, 32], "spawn": [-14, -4],
    "notes": [
        "The deep forest's heart (ff4, ff6): a stream on the high terrace (y 5) runs through the old weir - the forked gate the citadel's wheel waits on (permivor-dungeons) - and falls five metres into a green pool; the river leaves it west for Mossbridge.",
        "A plank bridge on posts crosses the river below the pool to a lookout; stone stairs climb to the high terrace.",
        "The Citadel Gate: pale limestone spires round a carved arch at the north edge, roots and moss hanging over it, lanterns either side - the way down into the forest citadel (a placeholder exit for now).",
        "Exits: west back to Mossbridge (y 3), north through the gate (the citadel).",
    ],
    "ground": [g([-40, -40, 40, 40], 3.0, "grass", True), g([-40, -40, 40, -4], 5.0, "grass", True),
               g([-40, 4.5, -17, 7.5], -1.0, "water", True)]
    + rows((34, 32), gate_tile)
    + [g([-17, -5, 0, -3], 3.0, "dirt"), g([3, -16, 5, -11], 5.0, "flagstone"), g([2, -11, 5, -8], 5.0, "dirt")],
    "steps": [st([0, -8, 2, -4], 3.0, 5.0, "n")],
    "props": [
        p("boulder", [-6, -10], 3.0), p("boulder", [12, 8], 3.0), p("boulder", [3, 4], -1.0), p("boulder", [9, -1], -1.0),
        p("fern", [-11, -9], 3.0), p("fern", [-3, 12], 3.0), p("fern", [14, -6], 5.0), p("fern", [10, 11], 3.0),
        p("log", [-9, 11], 3.0), p("stump", [13, 13], 3.0), p("lily", [5, 3], -1.0), p("lily", [8, -0.5], -1.0),
        p("lantern", [2.4, -14], 5.0), p("lantern", [5.6, -14], 5.0), p("lantern", [-0.6, -3.2], 3.0),
        p("bench", [-8, 13], 3.0),
    ],
    "features": [
        f("bridge", 3.0, rect=[-9, 2, -7, 10], dir="ns", look="wood", note="a plank bridge over the river to the lookout"),
        f("weir", 4.5, rect=[12, -10, 14, -8], note="the forked gate: a stone weir across the stream, its slab gate down"),
        f("rock_gate", 5.0, at=[4, -15], note="the citadel's carved gate: pale spires round a dark arch"),
        f("forest", 3.0, rect=[-17, -16, -2, -6], n=6), f("forest", 3.0, rect=[-17, 9, -10, 16], n=3),
        f("forest", 3.0, rect=[-4, 8, 17, 16], n=6), f("forest", 5.0, rect=[8, -16, 17, -11], n=3),
        f("forest", 5.0, rect=[-40, -40, 40, -17], n=14), f("forest", 3.0, rect=[17, -16, 40, 40], n=12),
        f("forest", 3.0, rect=[-40, 17, 40, 40], n=10),
    ],
    "exits": [{"at": [-17, -4], "to": "Mossbridge"}, {"at": [4, -16], "to": "Forest Citadel (inside)"}],
}

for m in (gorge, hamlet, gate):
    json.dump(m, open(os.path.join(OUT, m["name"] + ".json"), "w"), indent=1)
print("ok")
