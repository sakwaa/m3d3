"""Writes the starter graybox: references/zones/graybox/sample_town.vox - the locked palette, the
four layers (terrain / objects / zones / markers), the zone names (<name>.zones.json) and a small town block to copy from: three
zones (a square, lanes east of it, a raised terrace north of both), gateways between them,
steps up to the terrace, houses, walls, trees, lamps, a stall and a fountain.

    python3 tools/graybox/make_template.py [out.vox]
"""
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
sys.path.insert(0, HERE)
import vox  # noqa: E402
import palette as P  # noqa: E402

W, D = 56, 36          # cells east, north
TERRACE_Y = 24         # the terrace starts this far north
TERRACE_Z = 2          # its top voxel (1 m up)


def look(n):
    return P.slot("look", n)


def main(out):
    sc = vox.Scene()
    sc.palette = P.rgba()
    for name in ("terrain", "objects", "zones", "markers"):
        sc.layer_id(name)

    # --- terrain ---
    t = {}
    for x in range(W):
        for y in range(D):
            if y >= TERRACE_Y:
                for z in range(TERRACE_Z):
                    t[(x, y, z)] = look("rock")
                t[(x, y, TERRACE_Z)] = look("grass")
            else:
                top = "grass"
                if 6 <= x <= 21 and 6 <= y <= 17:
                    top = "cobble"
                elif x >= 22 and 10 <= y <= 13:
                    top = "dirt"
                elif x >= 28 and 28 <= x and (x - 28) % 9 == 4 and y < 10:
                    top = "dirt"   # (lanes south off the main lane)
                if 40 <= x <= 45 and 2 <= y <= 5:
                    top = "water"
                t[(x, y, 0)] = look(top)
    # steps up to the terrace: two cells deep, four wide, at the square's north edge
    for x in range(12, 16):
        for y in (22, 23):
            t[(x, y, 0)] = P.STEPS
    sc.objects.append(vox.Obj("terrain", "terrain", t))

    # --- objects ---
    def box(name, layer, x0, y0, x1, y1, z0, z1, s):
        sc.objects.append(vox.Obj(name, layer, {(x, y, z): s for x in range(x0, x1 + 1) for y in range(y0, y1 + 1) for z in range(z0, z1 + 1)}))

    h = lambda n: P.slot("house", n)  # noqa: E731
    box("", "objects", 1, 1, 4, 4, 1, 5, h("plaster"))                               # 1 storey
    box("", "objects", 1, 15, 5, 19, 1, 9, h("stone"))                              # 2 storeys
    box("", "objects", 6, 17, 6, 17, 1, 2, P.DOOR)                                   # its door: east, onto the square
    for x0, x1, lk in ((30, 33, "plank"), (35, 38, "lime"), (41, 45, "plaster")):
        box("", "objects", x0, 15, x1, 18, 1, 5, h(lk))                              # north of the lane
    box("", "objects", 30, 5, 34, 8, 1, 9, h("plaster"))                             # south of the lane
    box("", "objects", 32, 9, 32, 9, 1, 2, P.DOOR)                                   # door north, on the lane
    box("", "objects", 48, 5, 53, 9, 1, 8, h("stone"))
    box("", "objects", 50, 10, 50, 10, 1, 2, P.DOOR)
    box("", "objects", 30, 28, 34, 31, TERRACE_Z + 1, TERRACE_Z + 5, h("ruin"))      # on the terrace
    w = lambda n: P.slot("wall", n)  # noqa: E731
    box("", "objects", 2, 20, 10, 20, 1, 2, w("stone"))                              # 1 m wall
    box("", "objects", 39, 1, 46, 1, 1, 2, w("fence"))
    box("", "objects", 39, 6, 46, 6, 1, 2, w("fence"))
    box("", "objects", 24, 25, 24, 33, TERRACE_Z + 1, TERRACE_Z + 2, w("ruin"))
    pr = lambda n: P.slot("prop", n)  # noqa: E731
    for x, y in ((6, 20), (20, 20), (8, 2), (26, 2)):
        box("", "objects", x, y, x, y, 1, 3, pr("tree"))
    for x, y in ((5, 30), (12, 33), (18, 28), (40, 33), (47, 27), (52, 31)):
        box("", "objects", x, y, x, y, TERRACE_Z + 1, TERRACE_Z + 3, pr("pine"))
    for x in (24, 32, 40, 48):
        box("", "objects", x, 14, x, 14, 1, 3, pr("lamp"))
    box("", "objects", 9, 8, 11, 8, 1, 1, pr("stall"))
    for x, y in ((29, 9), (36, 9), (37, 9)):
        box("", "objects", x, y, x, y, 1, 1, pr("barrel"))
    box("", "objects", 13, 11, 14, 12, 1, 1, P.slot("feature", "fountain"))

    # --- zones (painted a voxel under the ground: hide the terrain layer to see them) ---
    def zone(k, x0, y0, x1, y1):
        box("", "zones", x0, y0, x1, y1, -1, -1, P.ZONE0 + k)

    zone(0, 0, 0, 27, TERRACE_Y - 1)
    zone(1, 28, 0, W - 1, TERRACE_Y - 1)
    zone(2, 0, TERRACE_Y, W - 1, D - 1)
    names = {"zone1": {"name": "square", "title": "Graybox Square", "set": "town"},
             "zone2": {"name": "lanes", "title": "Graybox Lanes", "set": "town"},
             "zone3": {"name": "terrace", "title": "Graybox Terrace", "set": "town"}}
    with open(out[:-4] + ".zones.json", "w") as f:
        json.dump(names, f, indent=1)

    # --- markers ---
    box("", "markers", 27, 11, 27, 12, 1, 3, P.GATEWAY)                    # square <-> lanes, on the lane
    box("", "markers", 13, TERRACE_Y, 14, TERRACE_Y, TERRACE_Z + 1, TERRACE_Z + 3, P.GATEWAY)  # square <-> terrace, top of the steps
    box("", "markers", 14, 3, 14, 3, 1, 1, P.SPAWN)
    box("", "markers", 40, 12, 40, 12, 1, 1, P.SPAWN)
    box("", "markers", 28, 30, 28, 30, TERRACE_Z + 1, TERRACE_Z + 1, P.SPAWN)

    vox.write(sc, out)
    print("wrote", os.path.relpath(out, ROOT), "-", len(sc.objects), "objects")


if __name__ == "__main__":
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(ROOT, "references", "zones", "graybox", "sample_town.vox")
    os.makedirs(os.path.dirname(out), exist_ok=True)
    main(out)
