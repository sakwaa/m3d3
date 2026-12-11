"""What the map design files (references/zones/world.ldtk) can hold: the maps, ground looks,
heights, props, features, houses, walls - one list each, the single source for the tile sets,
the LDtk definitions, the importer and the previews.

IDs are positions in these lists: only ever append (a removed entry stays, marked "retired"), so
painted maps keep their meaning. New kinds the builder (tests/pixel/setup_market_tactics.gd)
learns get added here, then `python3 tools/ldtk/ldtk_project.py` refreshes the project.
"""
import os

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "../.."))
REF = os.path.join(ROOT, "references/zones")
LDTK = os.path.join(REF, "world.ldtk")
ASSETS = os.path.join(REF, "ldtk")  # (tile set images, next to the project)
TEXTURES = os.path.join(ROOT, "game/pixel/textures")

PX = 40  # LDtk pixels per metre (a 1 m tile; 2.5 cm steps for objects)

# --- Maps ------------------------------------------------------------------------------------
# map id -> (set, plan file relative to references/zones, world centre (plan x east, z south)).
# The layout mirrors setup_market_tactics.gd LAYOUT; a map added in LDtk with a new id gets a
# plan file in its set's folder (see plan_path).
SETS = ["town", "desert", "bay", "snow", "forest", "fog"]
MAPS = {
    "green": ("town", "market_tactics_green.json", (0, 0)),
    "plaza": ("town", "market_tactics_plaza.json", (54, -2)),
    "lanes": ("town", "market_tactics_lanes.json", (-50, 0)),
    "riverside": ("town", "market_tactics_riverside.json", (-102, -4)),
    "hillside": ("town", "market_tactics_hillside.json", (114, -6)),
    "mill": ("town", "market_tactics_mill.json", (28, -50)),
    "kiln": ("town", "market_tactics_kiln.json", (0, 50)),
    "edge": ("desert", "desert/desert_edge.json", (0, 133)),
    "oasis": ("desert", "desert/desert_oasis.json", (0, 168)),
    "mesas": ("desert", "desert/desert_mesas.json", (38, 168)),
    "causeway": ("bay", "bay/bay_causeway.json", (-190, -10)),
    "yard": ("bay", "bay/bay_yard.json", (-226, 3)),
    "shrine": ("bay", "bay/bay_shrine.json", (-229, 42)),
    "steps": ("snow", "snow/snow_steps.json", (-190, -47)),
    "field": ("snow", "snow/snow_field.json", (-190, -83)),
    "headworks": ("snow", "snow/snow_headworks.json", (-152, -83)),
    "gorge": ("forest", "forest/forest_gorge.json", (207, -2)),
    "hamlet": ("forest", "forest/forest_hamlet.json", (207, -38)),
    "gate": ("forest", "forest/forest_gate.json", (245, -38)),
    "fog_s": ("fog", "fog/fog_s.json", (0, 94)),
    "fog_w": ("fog", "fog/fog_w.json", (-150, -4)),
    "fog_e": ("fog", "fog/fog_e.json", (166, 0)),
    "fog_n": ("fog", "fog/fog_n.json", (54, -94)),
}
SET_PREFIX = {"town": "market_tactics_", "desert": "desert/desert_", "bay": "bay/bay_", "snow": "snow/snow_", "forest": "forest/forest_", "fog": "fog/"}


def plan_path(m, set_=None):
    if m in MAPS:
        return os.path.join(REF, MAPS[m][1])
    return os.path.join(REF, SET_PREFIX[set_ or "town"] + m + ".json")


# --- Heights ---------------------------------------------------------------------------------
# IntGrid value v <-> plan height y = H_MIN + (v - 1) * 0.5 (v 1..H_COUNT)
H_MIN = -2.0
H_COUNT = 33  # (-2 .. 14 m)


def h_value(y):
    return max(1, min(H_COUNT, int(round((y - H_MIN) / 0.5)) + 1))


def h_of(v):
    return H_MIN + (v - 1) * 0.5


# --- Ground looks (IntGrid value = index + 1) -------------------------------------------------
# name: (swatch texture or None, tint (multiplies the texture / flat colour), plan colour)
LOOKS = [
    ("grass", "grass/grass_meadow", (0.8, 1.0, 0.62)),
    ("dirt", "ground/brown_earth_2", (1.0, 0.95, 0.85)),
    ("cobble", "rock/cobblestone_square", (1.0, 1.0, 1.0)),
    ("flagstone", "rock/stone_blocks_granite", (1.1, 1.08, 1.02)),
    ("stone", "rock/stone_blocks_granite", (0.95, 0.95, 1.0)),
    ("plank", "wood/wood_planks_8", (0.95, 0.82, 0.68)),
    ("sand", "ground/sand_beach", (1.0, 1.0, 1.0)),
    ("water", None, (0.25, 0.45, 0.75)),
    ("rock", "rock/stone_3", (0.95, 0.97, 1.0)),
    ("deadsand", "ground/sand_ripples", (1.3, 1.22, 1.05)),
    ("shiftsand", "ground/sand_ripples", (1.25, 1.0, 0.78)),
    ("hardpan", "ground/dirt_ground", (0.95, 0.85, 0.72)),
    ("clay", "ground/brown_earth_1", (1.1, 0.86, 0.72)),
    ("reeds", "grass/ground_cover_2", (0.75, 0.9, 0.55)),
    ("shallows", "ground/sand_2", (0.55, 0.85, 0.85)),
    ("channel", None, (0.2, 0.5, 0.6)),
    ("pool", None, (0.3, 0.6, 0.7)),
    ("pavers", "ground/stone_blocks_sandstone", (1.0, 1.0, 1.0)),
    ("snow", "rock/marble_1", (1.6, 1.7, 1.95)),
    ("rockgrey", "rock/stone_3", (1.05, 1.1, 1.3)),
    ("melt", None, (0.47, 0.82, 0.95)),
    ("ice", "rock/marble_3", (1.2, 1.5, 1.9)),
    ("stream", None, (0.24, 0.55, 0.52)),
]
LOOK_NAMES = [l[0] for l in LOOKS]
WATER_LOOKS = {"water", "channel", "pool", "melt", "stream", "shallows"}

# --- Objects -----------------------------------------------------------------------------------
PROP_KINDS = ["crate", "barrel", "sack", "stall", "lamp", "bench", "line", "pot", "tree", "well", "cart", "bed",
              "rack", "postbox", "boulder", "fern", "log", "stump", "stepstone", "lily", "lantern", "willow",
              "chest", "anchor", "chain", "plates", "anvil", "pine", "crystal", "stone", "palm", "agave", "jar",
              "cactus", "bones", "deadtree"]
# feature kind -> default size in metres (w, d) for a rect feature, or None for a point one
FEATURE_KINDS = {
    "bridge": (4, 2), "arch_bridge": (6, 2), "jetty": (2, 5), "boat": None, "belltower": None, "gateway": None,
    "forest": (8, 8), "amphitheatre": None, "fountain": None, "waterwheel": None, "kiln": None, "hedge": (4, 1),
    "weir": (2, 2), "rock_gate": None, "pillar": None, "hex_pillar": None, "lintel": (4, 1), "barge": None,
    "sign": None, "wreck": (5, 3), "pavilion": None, "fall": None, "slipway": (4, 8), "hull": (4, 9),
    "gantry": (6, 3), "chimney": None, "crane": None, "shrine": None, "statue_head": None, "ladder": None,
    "mist": (8, 8), "aqueduct": (6, 2), "arches": (8, 1), "sluice_ruin": None, "sluice": None, "capstan": None,
    "no_climb": (2, 2), "channel_head": None, "tent": (3, 3), "campfire": None, "spring": None, "skiff": None,
    "arch": (4, 1), "column": None, "spire": None, "rock_arch": (5, 2), "temple_gate": (6, 2), "sand_flow": (4, 8),
    # (set pieces: a designed corner the builder expands into props, walls and features; a monument
    # far bigger than the player, past the north edge)
    "setpiece": (12, 9), "monument": None,
    # (the cleaning wild - references/style/nausicaa_study.md: plants, its bugs, spores in the air)
    "wild": (10, 10),
}
FEATURE_NAMES = list(FEATURE_KINDS.keys())
HOUSE_LOOKS = ["plaster", "stone", "lime", "plank", "ruin", "adobe", "bay", "foundry"]
ROOFS = ["gable", "gable_ew", "gable_ns", "flat", "none", "terrace", "adobe", "dome"]
WALL_LOOKS = ["stone", "fence", "kerb", "ruin"]
DIRS = ["n", "e", "s", "w"]
FEATURE_DIRS = ["auto", "n", "e", "s", "w", "ew", "ns"]
# props laid out as a rect (the rest stand at a point)
RECT_PROPS = ["stall", "rack", "line", "bench", "cart"]
# a new feature's settings past kind / rect or at / y (the icon catalog and the map editor's Place)
FEATURE_DEFAULTS = {"bridge": {"dir": "ew"}, "arch_bridge": {"dir": "ew"}, "gateway": {"dir": "s"}, "amphitheatre": {"radii": [1.5, 2.2]},
                    "waterwheel": {"r": 1.2}, "kiln": {"r": 1.0}, "hedge": {"h": 1.2}, "boat": {"dir": "ns"}, "barge": {"dir": "s"},
                    "fall": {"dir": "s"}, "slipway": {"dir": "s", "from_y": 0.0}, "aqueduct": {"dir": "w"}, "sand_flow": {"dir": "s"},
                    "ladder": {"dir": "s", "height": 2.0}, "pavilion": {"r": 2.0}, "statue_head": {"r": 1.5}, "hex_pillar": {"h": 3.0, "w": 1.5},
                    "forest": {"n": 3},
                    # (designs: setpiece market / allotments / yard / landing / orchard / grain_yard / pottery;
                    # monument dead_machine / great_wheel / sun_mast / keel / strider)
                    "setpiece": {"design": "market"}, "monument": {"design": "dead_machine", "r": 7.0, "tilt": 14}}

# the plan colours of the props (from plan_tactics.py), for fallback icons
PROP_COLOURS = {"tree": (70, 130, 70), "willow": (90, 150, 90), "pine": (60, 100, 80), "palm": (110, 160, 70),
                "boulder": (130, 130, 136), "stone": (140, 140, 146), "crystal": (150, 200, 240), "lantern": (240, 200, 90),
                "lamp": (240, 200, 90), "crate": (160, 110, 60), "barrel": (120, 80, 50)}
