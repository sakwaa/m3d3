import json, os, sys

# (the maps are designed in LDtk now - references/zones/world.ldtk, tools/ldtk/README.md; this
# script made the first drafts and would overwrite the LDtk-imported plans: FORCE=1 to run it)
if not os.environ.get("FORCE") and os.path.exists(os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../references/zones/world.ldtk")):
    sys.exit("plans come from references/zones/world.ldtk now (tools/ldtk); FORCE=1 to overwrite them anyway")
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../references/zones/bay")
def g(r, y, look, beyond=False):
    d = {"rect": r, "y": y, "look": look}
    if beyond: d["beyond"] = True
    return d
def st(r, a, b, dr): return {"rect": r, "from_y": a, "to_y": b, "dir": dr}
def house(r, y, n, door, roof="terrace", look="bay"): return {"rect": r, "base_y": y, "storeys": n, "roof": roof, "door": door, "look": look}
def p(kind, at, y): return {"kind": kind, "at": at, "y": y}
def f(kind, y, **k):
    d = {"kind": kind, "y": y}; d.update(k); return d

# ---- 1. The Causeway --------------------------------------------------------------------------
causeway = {
 "name": "bay_causeway", "title": "Sunken Bay 1: The Causeway (the way in)",
 "size": [34, 32], "spawn": [6, -13],
 "notes": [
  "Water: shallows everywhere at plan y -0.5 (a 0.28 m wade, walkable, splashes); the river's channel y -1.0 (0.78 m) runs on from Riverside down the west and out to sea. Nothing deeper - no swimming yet.",
  "North: the last grass bank (y 0.5) and the road down from Riverside's south gate. A stone causeway (y 0.5, terracotta tile kerbs, lantern posts) runs out across the shallows to the toll platform.",
  "Toll platform (y 0.5 / 1.0): a small bay house (pale stone, teal bands, stepped flat roof), a boat moored, fish racks. A plank bridge west over the channel to the colonnade islet.",
  "West: a row of drowned columns standing in the shallows, a broken lintel; a willow islet. East: sunken ruin walls just breaking the surface, stepping stones to a reed bed.",
  "Exits: north to Riverside (new south gate on its east bank), south on along the causeway to the Terraces."],
 "ground": [
  g([-34, -32, 34, 32], -0.5, "shallows", True),
  g([-6, -32, -2, 32], -1.0, "channel", True),
  g([-17, -32, 34, -11], 0.5, "grass", True),
  g([-6, -32, -2, -11], -1.0, "channel", True),
  g([4, -32, 8, -11], 0.5, "dirt", True),
  g([5, -11, 8, -2], 0.5, "pavers"),
  g([0, -2, 13, 8], 0.5, "pavers"),
  g([7, 0, 12, 4], 1.0, "pavers"),
  g([5, 8, 8, 32], 0.5, "pavers", True),
  g([-14, -6, -8, 2], 0.0, "pavers"),
  g([-15, 4, -9, 10], 0.5, "grass"),
  g([10, 10, 15, 15], -0.5, "reeds"),
  g([-12, 11, -7, 14], -0.5, "reeds"),
  g([12, -7, 15, -5], 0.0, "pavers"),
 ],
 "steps": [st([7, 4, 9, 5], 0.5, 1.0, "n"), st([-9, 2, -8, 4], 0.0, 0.5, "s")],
 "houses": [house([8, 0, 12, 4], 1.0, 1, [10, 4, "s"])],
 "walls": [
  {"rect": [10, -9, 16, -8], "y0": -0.5, "h": 0.6, "look": "ruin"},
  {"rect": [15, -9, 16, -4], "y0": -0.5, "h": 1.2, "look": "ruin"},
  {"rect": [10, -9, 11, -6], "y0": -0.5, "h": 0.8, "look": "ruin"},
 ],
 "props": [
  p("lantern", [4.5, -9], 0.5), p("lantern", [8.5, -9], 0.5), p("lantern", [4.5, -5], 0.5), p("lantern", [8.5, -5], 0.5),
  p("lantern", [4.5, 10], 0.5), p("lantern", [8.5, 10], 0.5), p("lantern", [4.5, 14], 0.5), p("lantern", [8.5, 14], 0.5),
  p("willow", [-12, 7], 0.5), p("willow", [-15, -14], 0.5), p("willow", [14, -14], 0.5),
  p("rack", [2, 6], 0.5), p("barrel", [1, 0], 0.5), p("crate", [1, 1], 0.5), p("pot", [12.5, -1.5], 0.5),
  p("stepstone", [3, 8.5], -0.5), p("stepstone", [10, 9], -0.5),
  p("stepstone", [14, -3], -0.5), p("stepstone", [15, -1], -0.5), p("chest", [13.5, -6], 0.0),
  p("lily", [-1, 12], -0.5), p("lily", [0, 14], -0.5), p("lily", [16, 6], -0.5), p("lily", [-13, -9], -0.5),
 ],
 "features": [
  f("bridge", 0.5, rect=[-8, -1, 0, 1], dir="ew"),
  f("pillar", -0.5, at=[-14, -9]), f("pillar", -0.5, at=[-11, -9]), f("pillar", -0.5, at=[-14, 13]),
  f("pillar", -0.5, at=[-16, -6]), f("pillar", -0.5, at=[-16, -2]), f("pillar", -0.5, at=[-16, 2]),
  f("lintel", 0.0, rect=[-16.5, -6.5, -15.5, -1.5]),
  f("boat", -0.5, at=[14.5, 2], dir="ns"),
  f("sign", 0.5, at=[3.6, -10.5]),
 ],
 "exits": [{"at": [6, -16], "to": "Riverside"}, {"at": [6.5, 16], "to": "The Terraces"}],
}

# ---- 2. The Terraces (the settlement) ---------------------------------------------------------
terraces = {
 "name": "bay_terraces", "title": "Sunken Bay 2: The Terraces (the settlement)",
 "size": [36, 32], "spawn": [6.5, -13],
 "notes": [
  "The bay folk's town, built in stone above the sea: three platform blocks stepping up (y 0.5, 1.5, 2.5) with shallow canals (y -0.5) between, plank bridges and stairs joining them.",
  "Bay houses: pale stone, teal-banded, stepped flat roofs (look 'bay', roof 'terrace'); the tall house on the top terrace has a spout that falls into the pool below (Waterfall).",
  "The pavilion: an eight-sided open hall on its own platform in the middle of the water (ref 3), reached by stepping stones.",
  "Willows lean out over the canals, roots in the water; reeds and lilies in the canals; lantern posts on the kerbs; fish racks, boats, a jetty.",
  "Exits: north back to the Causeway, west out to the Drowned Shrine across the open water."],
 "ground": [
  g([-36, -32, 36, 32], -0.5, "shallows", True),
  g([5, -32, 8, -12], 0.5, "pavers", True),
  g([1, -12, 14, -2], 0.5, "pavers"),
  g([-14, -12, -3, -3], 1.5, "pavers"),
  g([-13, -11, -9, -7], 1.5, "grass"),
  g([4, 3, 16, 13], 1.5, "pavers"),
  g([9, 6, 16, 13], 2.5, "pavers"),
  g([6, 9, 9, 13], 1.5, "grass"),
  g([-1, 1, 2, 2], 0.5, "pavers"),
  g([-10, 3, -4, 9], 0.5, "pavers"),
  g([-36, 0, -18, 3], 0.0, "pavers", True),
  g([-18, 0, -10, 3], 0.0, "pavers"),
  g([2, 13.5, 6, 16], -0.5, "reeds"),
  g([-16, 9, -11, 13], -0.5, "reeds"),
  g([-2, -12, 1, -6], -1.0, "channel"),
  g([4, 13, 9, 15], -0.5, "pool"),
 ],
 "steps": [
  st([-3, -6, -1, -4], 0.5, 1.5, "w"),
  st([1, -6, 3, -4], 0.5, 0.5, "w"),
  st([6, 1, 8, 3], 0.5, 1.5, "s"),
  st([8, 6, 9, 8], 1.5, 2.5, "e"),
 ],
 "houses": [
  house([-14, -6, -10, -3], 1.5, 1, [-12, -3, "s"]),
  house([-8, -12, -4, -8], 1.5, 2, [-6, -8, "s"]),
  house([10, -12, 14, -8], 0.5, 1, [10, -10, "w"]),
  house([11, 7, 16, 12], 2.5, 2, [11, 9.5, "w"]),
  house([4, 3, 7, 6], 1.5, 1, [7, 4.5, "e"]),
 ],
 "walls": [{"rect": [9, 12.5, 16, 13], "y0": 2.5, "h": 0.6, "look": "kerb"}],
 "props": [
  p("lantern", [4.5, -12], 0.5), p("lantern", [8.5, -12], 0.5), p("lantern", [1.5, -2.5], 0.5), p("lantern", [13.5, -2.5], 0.5),
  p("lantern", [-3.5, -11.5], 1.5), p("lantern", [4.5, 12.5], 1.5), p("lantern", [-9.5, 8.5], 0.5),
  p("willow", [-1, -14], -0.5), p("willow", [17, 2], -0.5), p("willow", [-11, -9], 1.5), p("willow", [7.5, 10.5], 1.5), p("willow", [-15, 6], -0.5),
  p("rack", [3, -11], 0.5), p("rack", [12, -4], 0.5), p("barrel", [13, -6], 0.5), p("crate", [2, -8], 0.5),
  p("stepstone", [-2, 2], -0.5), p("stepstone", [-3, 2], -0.5),
  p("stepstone", [3, 0], -0.5), p("stepstone", [3, -1], -0.5),
  p("lily", [-1, 10], -0.5), p("lily", [17, -6], -0.5), p("lily", [-17, -8], -0.5), p("lily", [0, 12], -0.5),
  p("bench", [-6, 6], 0.5),
 ],
 "features": [
  f("pavilion", 0.5, at=[-7, 6], r=3.0),
  f("bridge", 0.5, rect=[-3, -6, 1, -4], dir="ew"),
  f("bridge", 0.5, rect=[6, -2, 8, 1], dir="ns"),
  f("fall", 2.5, at=[6.5, 13], dir="s"),
  f("jetty", 0.5, rect=[14, -8, 18, -6]),
  f("boat", -0.5, at=[18, -9], dir="ew"),
  f("boat", -0.5, at=[-17, 5], dir="ew"),
  f("pillar", -0.5, at=[-24, -6]), f("pillar", -0.5, at=[-24, 9]),
 ],
 "exits": [{"at": [6.5, -16], "to": "The Causeway"}, {"at": [-18, 1.5], "to": "The Drowned Shrine"}],
}

# ---- 3. The Drowned Shrine ---------------------------------------------------------------------
shrine = {
 "name": "bay_shrine", "title": "Sunken Bay 3: The Drowned Shrine (the open water)",
 "size": [34, 32], "spawn": [15, 1.5],
 "notes": [
  "Open, misty water (ref 4): the shallows go on to the horizon under low mist (GroundMist); patches of channel-deep water (y -1.0) read darker. A drowned colonnade leads out from the Terraces' causeway.",
  "Scattered stone platforms at different heights (y 0.0 to 2.0) - some on the way, some up a hop (0.93 m) or a hang (2.5 m) as rewards (a chest, a view). Tunic-style: the island seen first, the way to it found.",
  "The island: grass and willows round a raised shrine (y 1.5, diamond plinth, twin lantern pillars) - the way into the bay's dungeon later (closed for now). A great fallen stone head lies half sunk beside it.",
  "No exit on: the sea runs out past the map. Exit east back to the Terraces."],
 "ground": [
  g([-34, -32, 34, 32], -0.5, "shallows", True),
  g([-34, -18, -20, -8], -1.0, "channel", True),
  g([-4, 10, 8, 18], -1.0, "channel"),
  g([8, 0, 34, 3], 0.0, "pavers", True),
  g([-12, -9, 0, 5], 0.5, "grass"),
  g([-9, -7, -3, -1], 1.0, "grass"),
  g([-8, -6, -4, -2], 1.5, "pavers"),
  g([-13, 5, -5, 9], 0.5, "grass"),
  g([2, -12, 6, -8], 1.0, "pavers"),
  g([10, -13, 13, -10], 2.0, "pavers"),
  g([-15, -14, -11, -11], 0.5, "pavers"),
  g([4, 6, 7, 9], 0.0, "pavers"),
  g([-20, 8, -16, 12], 1.5, "pavers"),
  g([12, 8, 15, 11], 0.5, "pavers"),
  g([1, -4, 4, -1], -0.5, "reeds"),
 ],
 "steps": [st([-6, -1, -4, 0], 0.5, 1.5, "n"), st([1, 1, 2, 2], 0.0, 0.5, "w")],
 "houses": [],
 "walls": [],
 "props": [
  p("willow", [-11, -7], 0.5), p("willow", [-1, 3], 0.5), p("willow", [-10, 7.5], 0.5), p("willow", [-1, -8], 0.5),
  p("lantern", [-7.5, -1.5], 1.5), p("lantern", [-4.5, -1.5], 1.5),
  p("stepstone", [7, 2], -0.5), p("stepstone", [5, 2.5], -0.5), p("stepstone", [3, 1.5], -0.5),
  p("stepstone", [3, -6], -0.5), p("stepstone", [8, -9], -0.5), p("stepstone", [6, 5], -0.5),
  p("stepstone", [-12, -12], -0.5), p("stepstone", [9, 9], -0.5),
  p("chest", [11.5, -11.5], 2.0), p("chest", [-18, 10], 1.5),
  p("lily", [8, -3], -0.5), p("lily", [-14, 0], -0.5), p("lily", [0, 9], -0.5), p("lily", [16, 14], -0.5),
 ],
 "features": [
  f("shrine", 1.5, at=[-6, -4]),
  f("statue_head", -0.5, at=[-1.5, -4], r=2.0),
  f("pillar", -0.5, at=[10, -2]), f("pillar", -0.5, at=[14, -2]), f("pillar", -0.5, at=[18, -2]),
  f("pillar", -0.5, at=[10, 5]), f("pillar", -0.5, at=[14, 5]), f("pillar", -0.5, at=[18, 5]),
  f("ladder", 0.5, at=[10.5, -10], dir="s"),
  f("mist", -0.5, rect=[-34, -32, 34, 32]),
 ],
 "exits": [{"at": [17, 1.5], "to": "The Terraces"}],
}

# ---- Re-oriented (user 2026-11-30): the bay lies WEST, out of Riverside's west gate ----------
# causeway: (x,z)->(-z,x) (entry north->east); terraces: (x,z)->(-z,-x) (entry east, exit south);
# shrine: (x,z)->(z,-x) (entry north).
def xf(m, f, dirs):
    def pt(a):
        return [round(v, 2) + 0.0 for v in f(a[0], a[1])]
    def rect(r):
        a, b = pt(r[:2]), pt(r[2:])
        return [min(a[0], b[0]), min(a[1], b[1]), max(a[0], b[0]), max(a[1], b[1])]
    m["size"] = [m["size"][1], m["size"][0]]
    m["spawn"] = pt(m["spawn"])
    for key in ("ground", "steps", "walls", "props", "features", "houses", "exits"):
        for o in m.get(key, []):
            if "rect" in o: o["rect"] = rect(o["rect"])
            if "at" in o: o["at"] = pt(o["at"])
            if "dir" in o:
                o["dir"] = {"ew": "ns", "ns": "ew"}.get(o["dir"]) or dirs[o["dir"]]
            if "door" in o:
                x, z, dr = o["door"]; o["door"] = pt([x, z]) + [dirs[dr]]
xf(causeway, lambda x, z: (-z, x), {"n": "e", "s": "w", "e": "s", "w": "n"})
xf(terraces, lambda x, z: (-z, -x), {"n": "e", "s": "w", "e": "n", "w": "s"})
xf(shrine, lambda x, z: (z, -x), {"e": "n", "n": "w", "w": "s", "s": "e"})
# (the causeway's river channel no longer runs on from Riverside: a tide channel in the water only)
causeway["ground"] = [g for g in causeway["ground"] if not (g["look"] == "channel" and g["rect"][2] - g["rect"][0] < 30)]
causeway["notes"] = [
  "Water: shallows everywhere at plan y -0.5 (a 0.28 m wade, walkable, splashes); a tide channel y -1.0 (0.78 m) runs east-west through the bay. Nothing deeper - no swimming yet.",
  "East: the last grass bank (y 0.5) and the road out of Riverside's west gate. A stone causeway (y 0.5, terracotta tile kerbs, lantern posts) runs west across the shallows to the toll platform.",
  "Toll platform (y 0.5 / 1.0): a small bay house (pale stone, teal bands, stepped flat roof), a boat moored, fish racks. A plank bridge north over the channel to the colonnade islet.",
  "North: a row of drowned columns standing in the shallows, a broken lintel; a willow islet. South: sunken ruin walls just breaking the surface, stepping stones, a chest, a reed bed.",
  "Exits: east to Riverside (its west gate - the mines road moves north-west), west on along the causeway to the Terraces."]
terraces["notes"] = [
  "The bay folk's town (the water god's people now), built in stone above the sea: three platform blocks stepping up (y 0.5, 1.5, 2.5) with shallow canals (y -0.5) between, plank bridges and stairs joining them.",
  "Bay houses: pale stone, teal-banded, stepped flat roofs (look 'bay', roof 'terrace'); the tall house on the top terrace has a spout that falls into the pool below (Waterfall).",
  "The pavilion: an eight-sided open hall on its own platform in the water (ref 3), reached by stepping stones.",
  "Willows lean out over the canals, roots in the water; reeds and lilies in the canals; lantern posts on the kerbs; fish racks, boats, a jetty.",
  "Exits: east back to the Causeway, south out to the Drowned Shrine across the open water (towards the south-west corner)."]
shrine["notes"] = [
  "Open, misty water (ref 4): the shallows go on to the horizon under low mist (GroundMist); patches of channel-deep water (y -1.0) read darker. A drowned colonnade leads out from the Terraces' causeway.",
  "Scattered stone platforms at different heights (y 0.0 to 2.0) - some on the way, some up a hop (0.93 m) or a hang (2.5 m) as rewards (a chest, a view). Tunic-style: the island seen first, the way to it found.",
  "The island: grass and willows round a raised shrine (y 1.5, diamond plinth, twin lantern pillars) - the way down into the water god's temple, a Permivor (a drowned tide machine), closed for now. A great fallen stone head lies half sunk beside it.",
  "Exit north back to the Terraces. South and east: the south-west corner (between the bay and the desert), to come."]
shrine["exits"][0]["to"] = "The Terraces"

# ---- The metal west (user 2026-11-30): the bay is the metal god's - a shipyard and port for
# shallow-draft iron vessels (industry, welding, boats); the water god stays north (snow, ice).
def drop(m, key, test):
    m[key] = [o for o in m[key] if not test(o)]
# Terraces -> the Yard
drop(terraces, "ground", lambda o: o["look"] == "reeds" and o["rect"][1] > 5)
for o in terraces["ground"]:
    if o["look"] == "pavers" and o["rect"] == [-9.0, 4.0, -3.0, 10.0]:
        o["rect"] = [-14.0, 10.0, -8.0, 16.0]
drop(terraces, "props", lambda o: o["kind"] == "bench" or (o["kind"] == "lantern" and o["at"][0] < -8 and o["at"][1] > 5) or (o["kind"] == "willow" and o["at"][0] < -10 and o["at"][1] > 10))
for o in terraces["features"]:
    if o["kind"] == "pavilion":
        o["at"] = [-11.0, 13.0]; o["note"] = "the bell hall: the yard's launch bell hangs muffled in it"
    if o["kind"] == "boat":
        o["kind"] = "barge"
for h in terraces["houses"]:
    if h["rect"][0] == -12.0 and h["rect"][1] == -16.0:
        h["look"] = "foundry"; h["roof"] = "flat"
terraces["features"] += [
  f("slipway", -0.5, rect=[-15.0, -4.0, -12.0, 8.0], from_y=1.5, dir="s"),
  f("slipway", -0.5, rect=[-10.0, -4.0, -7.0, 8.0], from_y=1.5, dir="s"),
  f("hull", 0.0, rect=[-14.5, -1.0, -12.5, 6.5], note="half-built: ribs and a few plates"),
  f("hull", 0.0, rect=[-9.5, 0.0, -7.5, 6.5], note="plated, never launched"),
  f("gantry", 0.0, rect=[-16.0, 2.0, -6.0, 3.0]),
  f("chimney", 1.5, at=[-11.0, -15.0]),
  f("crane", 0.5, at=[5.0, -13.0]),
]
terraces["props"] += [p("anchor", [11.0, -3.0], 0.5), p("chain", [10.0, -2.0], 0.5), p("plates", [9.0, -12.0], 0.5),
  p("plates", [4.0, 5.0], 1.5), p("anvil", [-5.0, -10.0], 1.5), p("plates", [-7.0, -8.0], 1.5)]
terraces["name"] = "bay_yard"
shrine["exits"][0]["to"] = "The Yard"
terraces["title"] = "Sunken Bay 2: The Yard (the shipwrights' town)"
terraces["notes"] = [
  "The metal god's people: shipwrights who build shallow-draft iron boats - barges, punts, flat skiffs - for the bay. Their town is three stone platform blocks stepping up (y 0.5, 1.5, 2.5) with canals (y -0.5) between, bridges and stairs.",
  "The yard (west): two slipways down into the water, a hull half-built in ribs and a plated one never launched, a gantry crane over both; the foundry (chimney, cooling water spouting into the pool below); plate stacks, chain, anchors, an anvil.",
  "Grief: the yard has stopped. Torches cold, hulls left on the ways, the launch bell hanging muffled in the bell hall (the eight-sided pavilion out on the water).",
  "Port (east): the harbour crane on the jetty, iron barges moored; bay houses (pale stone, verdigris-teal bands, stepped flat roofs).",
  "Exits: east back to the Causeway, south out to the ship graveyard and the Drowned Shrine."]
# Causeway: a wreck sunk in the channel, barges
causeway["features"] += [f("wreck", -1.0, rect=[-14.0, -7.5, -8.0, -4.5], note="an iron barge on its side, deck awash")]
for o in causeway["features"]:
    if o["kind"] == "boat": o["kind"] = "barge"
causeway["notes"][3] += " An iron barge lies wrecked on its side in the channel."
causeway["notes"][2] = causeway["notes"][2].replace("a boat moored", "an iron barge moored")
# Shrine -> the ship graveyard round the metal god's shrine
for o in shrine["ground"]:
    if o["rect"] == [8.0, 16.0, 12.0, 20.0]: o["rect"] = [5.0, 13.0, 9.0, 16.0]
for o in shrine["props"]:
    if o["kind"] == "chest" and o["at"][1] > 15: o["at"] = [7.0, 14.5]
shrine["features"] += [
  f("wreck", -0.5, rect=[-17.0, -1.0, -14.0, 6.0], note="a barge's hull, ribs showing"),
  f("wreck", -1.0, rect=[11.0, -6.0, 14.0, 2.0], note="a big hull half sunk, its deck a platform (y 0.5)"),
  f("wreck", -0.5, rect=[11.0, 8.0, 15.0, 11.0], note="a punt, bow up"),
]
shrine["title"] = "Sunken Bay 3: The Drowned Shrine (the ship graveyard)"
shrine["notes"] = [
  "Open, misty water (ref 4): the shallows go on to the horizon under low mist (GroundMist); patches of channel-deep water (y -1.0) read darker. A drowned colonnade leads out from the Yard.",
  "The ship graveyard: rusting iron hulls the bay folk can't bear to break up, half sunk; the big one's deck is a platform to climb.",
  "Scattered stone platforms at different heights (y 0.0 to 2.0) - some on the way, some up a hop (0.93 m) or a hang (2.5 m) as rewards (chests). The island seen first, the way to it found.",
  "The island: grass and willows round a raised shrine (y 1.5, plinth, twin lantern pillars) - the way down into the metal god's temple, a Permivor (a dead tide-driven dry dock), closed for now. A great fallen stone head lies half sunk beside it.",
  "Exit north back to the Yard. South and east: the south-west corner (between the bay and the desert), to come."]
for e in causeway["exits"]:
    if e["to"] == "The Terraces": e["to"] = "The Yard"
# (north: up to the snow ruins - user 2026-11-30; a stone path out over the shallows to it)
causeway["exits"].append({"at": [0.0, -17.0], "to": "The Meltwater Steps"})
causeway["ground"].append({"rect": [-1.5, -34.0, 1.5, -12.0], "y": 0.0, "look": "pavers", "beyond": True})
# (a really tall climbable hexagonal basalt column in the shallows near the spawn - user 2026-12-01)
causeway["features"].append(f("hex_pillar", -0.5, at=[5.0, 7.0], h=24.0, w=3.0, note="a basalt column 24 m tall, its sides climbable"))

for m in (causeway, terraces, shrine):
    json.dump(m, open(os.path.join(OUT, m["name"] + ".json"), "w"), indent=1)
print("ok")
