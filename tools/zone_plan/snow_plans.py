"""The snow ruins north-west of town (user 2026-11-30): a modern take on the terraced snowfields
of a 16-bit world map - grey rock under snow, cold meltwater channels tracing the terrace
edges, ice crystal clusters, ruins of the old waterworks that sent the water down into the
Sunken Bay. Layout principles only; nothing copied.

Writes references/zones/snow/snow_{steps,field,headworks}.json (plan_tactics.py format; the
ground as row runs of 1 m tiles, since the terraces are curved).
  python3 tools/zone_plan/snow_plans.py
"""
import json, math, os, sys

# (the maps are designed in LDtk now - references/zones/world.ldtk, tools/ldtk/README.md; this
# script made the first drafts and would overwrite the LDtk-imported plans: FORCE=1 to run it)
if not os.environ.get("FORCE") and os.path.exists(os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../references/zones/world.ldtk")):
    sys.exit("plans come from references/zones/world.ldtk now (tools/ldtk); FORCE=1 to overwrite them anyway")

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../references/zones/snow")
os.makedirs(OUT, exist_ok=True)


def jitter(i, j, seed):
    """Deterministic -1..1 per tile (the terrace edges' broken outline)."""
    h = (i * 73856093) ^ (j * 19349663) ^ (seed * 83492791)
    h = (h ^ (h >> 13)) * 1274126177 & 0xFFFFFFFF
    return ((h & 0xFFFF) / 65535.0) * 2.0 - 1.0


def rows(size, tile):
    """Ground rects from a per-tile function tile(x, z) -> (y, look): runs merged along x."""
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


def smooth(x, z, cell, seed):
    """Value noise, -1..1, smooth over `cell` metres."""
    gx, gz = x / cell, z / cell
    i, j = math.floor(gx), math.floor(gz)
    fx, fz = gx - i, gz - j
    fx, fz = fx * fx * (3 - 2 * fx), fz * fz * (3 - 2 * fz)
    a = jitter(i, j, seed) * (1 - fx) + jitter(i + 1, j, seed) * fx
    b = jitter(i, j + 1, seed) * (1 - fx) + jitter(i + 1, j + 1, seed) * fx
    return a * (1 - fz) + b * fz


def surface(x, z, seed, rockiness):
    """Snow or bare grey rock (the refs' patchwork): broad patches, ragged a little at the edge."""
    n = smooth(x, z, 5.0, seed) * 0.8 + smooth(x, z, 2.0, seed + 7) * 0.2
    return "rockgrey" if n > 0.75 - rockiness * 1.2 else "snow"


# ---- 1. The Meltwater Steps (south: down to the Causeway) ------------------------------------
# Tiers stepping up northwards (y 0 shore .. 3 at the top), a stepped watercourse cascading down
# them south-west and out over an aqueduct to the bay.
def steps_tile(x, z):
    e = z + 0.8 * jitter(int(x + 50), int(z + 50), 1)
    y = 0.0 if e > 8 else (1.0 if e > -2 else (2.0 if e > -10 else 3.0))
    # the watercourse: a 2-wide trench from the north edge (x -6) bending south-west to x -13
    cx = -6.0 - max(0.0, (z + 4.0)) * 0.45
    if abs(x - cx) < 1.0 and z < 13:
        return (y - 0.5, "melt")
    look = surface(x, z, 11, 0.35 + max(0.0, z) * 0.03)
    if e > 11:
        look = "rockgrey"
    return (y, look)


steps = {
    "name": "snow_steps", "title": "Snow Ruins 1: The Meltwater Steps (down to the bay)",
    "size": [34, 32], "spawn": [0, 13],
    "notes": [
        "North-west of town (user 2026-11-30): the snow thins out down to the bay's shore. Terraces step up northwards (plan y 0 .. 3, 1 m each), grey rock in patches through the snow.",
        "The meltwater course: a 2-wide channel of cold, bright water (WATER tiles, a step under each tier) cascading down every tier's edge (TileTerrain falls), bending south-west to the old aqueduct, which carries it out on arches over the shallows and pours it into the bay.",
        "Ruins of the old waterworks: a roofless sluice house, a broken arch row, snow-capped boulders, a few ice crystal clusters, snow-laden pines; stairs cut in each terrace.",
        "Exits: south to the Causeway (its new north exit), north up to the Snowfield.",
    ],
    "ground": [g([-34, -32, -17, 13], 2.0, "snow", True), g([17, -32, 34, 13], 2.0, "snow", True),
               g([-34, 13, 34, 32], -0.5, "shallows", True), g([-34, -32, 34, -16], 3.0, "snow", True)]
    + rows((34, 32), steps_tile),
    "steps": [st([1, 7, 3, 9], 0.0, 1.0, "n"), st([4, -3, 6, -1], 1.0, 2.0, "n"), st([1, -11, 3, -9], 2.0, 3.0, "n")],
    "houses": [{"rect": [6, -8, 11, -4], "base_y": 2.0, "storeys": 1, "roof": "none", "door": [8.5, -4, "s"], "look": "ruin"}],
    "walls": [
        {"rect": [-3, 3, 4, 3.5], "y0": 1.0, "h": 0.9, "look": "ruin"},
        {"rect": [9, 6, 14, 6.5], "y0": 0.0, "h": 0.7, "look": "ruin"},
    ],
    "props": [
        p("pine", [-15, -12], 3.0), p("pine", [-12, -14], 3.0), p("pine", [13, -13], 3.0), p("pine", [15, -6], 2.0),
        p("pine", [-15, 2], 1.0), p("pine", [12, 3], 1.0), p("pine", [15, 10], 0.0),
        p("boulder", [-2, -6], 2.0), p("boulder", [10, 11], 0.0), p("boulder", [-9, 6], 1.0), p("boulder", [3, -13], 3.0),
        p("crystal", [14, -12], 3.0), p("crystal", [-1, -13], 3.0), p("crystal", [-14, -6], 2.0),
        p("lantern", [1.5, 9.5], 0.0), p("lantern", [4.5, -1], 1.0),
    ],
    "features": [
        f("aqueduct", 0.0, rect=[-17, 12, -12, 14], dir="w", note="arches out over the shallows; the water pours into the bay off its end"),
        f("arches", 1.0, rect=[-4, 4, 6, 5], note="the old aqueduct's broken arch row"),
        f("sluice_ruin", 2.0, at=[8.5, -6], note="roofless sluice house: a rusted gate wheel inside"),
    ],
    "exits": [{"at": [0, 16], "to": "The Causeway"}, {"at": [2, -16], "to": "The Snowfield"}],
}

# ---- 2. The Snowfield (the terraces) ---------------------------------------------------------
# Concentric terraces round a summit north of the map (the refs' horseshoe ridges): base 3,
# tiers 4 / 5 / 6. Each tier's outer rim a 1-tile lip, a meltwater channel just inside it; two
# spillways cascade through every tier down to the base, where a trench carries the water south.
FIELD_C = (2.0, -24.0)
FIELD_R = [(13.0, 6.0), (19.5, 5.0), (26.0, 4.0)]  # (radius, y) - inside the radius, that tier


def field_tier(x, z):
    d = math.hypot(x - FIELD_C[0], z - FIELD_C[1]) + 0.7 * jitter(int(x + 50), int(z + 50), 2)
    for r, y in FIELD_R:
        if d < r:
            return d, r, y
    return d, 99.0, 3.0


def field_tile(x, z):
    d, r, y = field_tier(x, z)
    ang = math.degrees(math.atan2(x - FIELD_C[0], z - FIELD_C[1]))  # 0 = due south of the summit
    # the valley cut into the terraces from the south (where you climb in: the refs' horseshoe)
    if abs(x - 1.0) < 3.0 and z > -3.0 and y > 4.0:
        return (4.0, "snow")
    spill = abs(ang - 38.0) < 2.2 or abs(ang + 30.0) < 2.2
    if y > 3.0:
        if r - d < 1.0:  # the lip
            return (y - 0.5, "melt") if spill else (y, "rockgrey")
        if r - d < 2.2:  # the channel
            return (y - 0.5, "melt")
        if spill and r - d < 2.6:
            return (y - 0.5, "melt")
    else:
        # base: the spillways' foot and the trench south along x -9 / x 13
        if spill and d < 28.5:
            return (2.5, "melt")
        if (abs(x + 9.0) < 1.0 or abs(x - 13.0) < 1.0) and d >= 26.0:
            return (2.5, "melt")
    return (y, surface(x, z, 22, 0.3))


field = {
    "name": "snow_field", "title": "Snow Ruins 2: The Snowfield (the terraces)",
    "size": [34, 32], "spawn": [2, 13],
    "notes": [
        "The terraces: concentric snow-and-rock tiers (plan y 3 base, 4, 5, 6) round a summit north of the map, broken outlines. Every tier's rim a stone lip with a meltwater channel just inside it - the cold bright lines tracing the curves.",
        "Two spillways cascade through every tier (falls) to the base, where trenches carry the water on south to the Steps. A valley cut into the tiers from the south is the way in; stairs climb out of it.",
        "Ice crystal fields on the upper tiers (clusters of pale blue prisms), standing stones snow-capped, a ruined channel-head at the top: the old waterworks that fed the bay.",
        "The look: the ground bends away to the horizon here (a vertex bend, this area only) under a streaked aurora sky.",
        "Exits: south down to the Steps, east to the Headworks.",
    ],
    "ground": [g([-34, -34, 34, 34], 3.0, "snow", True)] + rows((34, 32), field_tile),
    "steps": [st([-2, -4, 0, -2], 4.0, 5.0, "n"), st([4, -10, 6, -8], 5.0, 6.0, "n"), st([-14, 2, -12, 4], 3.0, 4.0, "n")],
    "houses": [],
    "walls": [],
    "props": [
        p("crystal", [10, -12], 6.0), p("crystal", [12, -14], 6.0), p("crystal", [8, -15], 6.0), p("crystal", [-6, -14], 6.0),
        p("crystal", [-12, -6], 5.0), p("crystal", [14, -4], 5.0), p("crystal", [-15, 4], 4.0), p("crystal", [15, 6], 4.0),
        p("stone", [-4, 4], 4.0), p("stone", [6, 3], 4.0), p("stone", [-8, -9], 5.0), p("stone", [0, -13], 6.0),
        p("pine", [-16, 13], 3.0), p("pine", [15, 14], 3.0), p("boulder", [-11, 12], 3.0), p("boulder", [9, 12], 3.0),
        p("chest", [11, -13.5], 6.0),
    ],
    "features": [
        f("channel_head", 6.0, at=[2, -14], note="ruined stone basin where the channels begin; the water wells up through it"),
        f("arches", 5.0, rect=[-10, -11, -4, -10], note="broken arches along the second tier"),
    ],
    "exits": [{"at": [0, 16], "to": "The Meltwater Steps"}, {"at": [17, 2], "to": "The Headworks"}],
}

# ---- 3. The Headworks (the dam) --------------------------------------------------------------
def head_tile(x, z):
    # a frozen reservoir behind a ruined dam wall (north), the channels leaving it south-west
    if -12 <= x <= 12 and -15 <= z <= -5:
        return (4.0, "ice")  # the reservoir, frozen over (walkable ice)
    if -13 <= x <= 13 and -6 <= z <= -4:
        return (6.0, "pavers")  # the dam's crest walk
    e = z + 0.8 * jitter(int(x + 50), int(z + 50), 3)
    y = 4.0 if e > 6 else 5.0
    if x < -9.0:
        y = 3.0  # (the west edge at the Snowfield's base: the way in)
    # the outflow channel (frozen while the sluices are shut): down from the dam, then west to the Snowfield
    if (abs(x + 4.0) < 1.0 and -4 < z < 5.0) or (abs(z - 4.0) < 1.0 and x < -3.0):
        return (y - 0.5, "melt")
    return (y, surface(x, z, 33, 0.35))


headworks = {
    "name": "snow_headworks", "title": "Snow Ruins 3: The Headworks (the dam)",
    "size": [34, 32], "spawn": [-15, 2],
    "notes": [
        "Where the water was taken off the river's source and sent west: a reservoir behind a ruined dam wall, frozen over (walkable ice), its sluice gates rusted shut. The outflow channel below runs dry and iced.",
        "A Permivor-style machine to restore later: the sluices (ScrewGate / MachineWater / Capstan props, MachineBus channels) - open them and the meltwater runs on down the Snowfield's channels to the bay.",
        "The dam's crest walk (y 6) with the gate housings; snowfield and rock round about (y 4 / 5), ice crystals, pines; the water god's country lies on past the reservoir to the north-east.",
        "Exits: west to the Snowfield, north-east the river's source (outside, the water god's town - later).",
    ],
    "ground": [g([-34, -34, 34, 34], 4.0, "snow", True)] + rows((34, 32), head_tile),
    "steps": [st([-9, -1, -7, 1], 3.0, 5.0, "e"), st([-8, 7, -6, 9], 3.0, 4.0, "e"), st([-6, -3, -4, -1], 5.0, 6.0, "n"), st([13, -3, 15, -1], 5.0, 6.0, "n"), st([-2, 5, 0, 7], 4.0, 5.0, "n")],
    "houses": [{"rect": [-2, -7, 2, -4], "base_y": 6.0, "storeys": 1, "roof": "none", "door": [0, -4, "s"], "look": "ruin"}],
    "walls": [{"rect": [-13, -4, 13, -3.5], "y0": 6.0, "h": 0.9, "look": "ruin"}],
    "props": [
        p("crystal", [14, -12], 4.0), p("crystal", [-15, -13], 4.0), p("crystal", [10, 10], 4.0), p("crystal", [-10, 12], 4.0),
        p("pine", [15, 8], 4.0), p("pine", [-14, 9], 4.0), p("pine", [15, -6], 5.0), p("boulder", [6, 8], 4.0),
        p("lantern", [-1.5, -3], 6.0), p("lantern", [1.5, -3], 6.0),
    ],
    "features": [
        f("sluice", 6.0, at=[-4, -4], note="ScrewGate over the outflow - shut, rusted"),
        f("sluice", 6.0, at=[6, -4], note="the second gate, its capstan seized"),
        f("capstan", 6.0, at=[2.5, -5]),
        f("no_climb", 4.0, rect=[-13, -16, 13, -15]),
    ],
    "exits": [{"at": [-17, 2], "to": "The Snowfield"}, {"at": [17, 6], "to": "River source (outside)"}],
}

for m in (steps, field, headworks):
    json.dump(m, open(os.path.join(OUT, m["name"] + ".json"), "w"), indent=1)
print("ok")
