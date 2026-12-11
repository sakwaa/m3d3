"""The graybox palette: what each MagicaVoxel colour slot means. LOCKED - append only.

Slots are fixed ranges, each kind's entries at the position its name has in the builder's lists
(tools/ldtk/catalog.py - append-only too), so a saved .vox keeps its meaning as lists grow:

    1-32     ground looks  (terrain layer: a column's top voxel = its look and height)
    33       steps         (terrain layer: stairs between two heights, up toward the higher side)
    34       door          (objects layer: against a house's wall, on the ground - its door)
    40-55    house looks   (objects layer: a solid of one colour = one house; storeys from height)
    56-63    wall looks    (objects layer: one wall run per straight piece)
    64-127   props         (objects layer: one voxel column = one prop; a RECT prop's blob = its rect)
    128-191  features      (objects layer: a blob = one feature, its rect; dir from its long side)
    192      gateway       (markers layer: on a zone boundary - an exit each side)
    193      spawn         (markers layer: where a zone's player starts)
    200-255  zones         (zones layer: paint each zone's cells; names in <world>.zones.json)

No settings ride on object names (MagicaVoxel 0.99.6 on the Mac has no way to name them): the
shapes and colours say it all; zone names / titles go in the side file.

`python3 tools/graybox/palette.py` writes palette.png (MagicaVoxel: palette > load) and
legend.png beside it.
"""
import colorsys
import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "ldtk"))
import catalog as C  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))
LOOK0, STEPS, DOOR, HOUSE0, WALL0, PROP0, FEATURE0 = 1, 33, 34, 40, 56, 64, 128
GATEWAY, SPAWN = 192, 193
ZONE0, ZONE_N = 200, 56

# Ground swatches (read at a glance in MagicaVoxel; looks not listed get a hashed colour).
LOOK_RGB = {
    "grass": (96, 160, 64), "dirt": (150, 112, 72), "cobble": (150, 150, 150), "flagstone": (184, 178, 160),
    "stone": (128, 128, 140), "plank": (176, 128, 80), "sand": (226, 204, 150), "water": (52, 104, 196),
    "rock": (100, 100, 108), "deadsand": (236, 214, 168), "shiftsand": (232, 186, 120), "hardpan": (180, 148, 108),
    "clay": (186, 110, 80), "reeds": (120, 150, 70), "shallows": (100, 180, 190), "channel": (40, 110, 150),
    "pool": (70, 150, 180), "pavers": (210, 190, 150), "snow": (240, 244, 250), "rockgrey": (150, 156, 176),
    "melt": (120, 210, 240), "ice": (190, 220, 245), "stream": (60, 140, 130),
}
HOUSE_RGB = {"plaster": (236, 220, 190), "stone": (170, 160, 150), "lime": (240, 240, 226), "plank": (160, 110, 70),
             "ruin": (120, 110, 100), "adobe": (210, 150, 100), "bay": (110, 130, 150), "foundry": (90, 80, 80)}
WALL_RGB = {"stone": (110, 100, 96), "fence": (140, 96, 56), "kerb": (190, 190, 180), "ruin": (96, 90, 84)}
TREES = {"tree", "willow", "pine", "palm", "deadtree", "fern", "stump", "log", "agave", "cactus", "lily"}


def _hashed(name, s=0.55, v=0.8):
    h = (sum(ord(c) * (i + 1) for i, c in enumerate(name)) % 360) / 360.0
    r, g, b = colorsys.hsv_to_rgb(h, s, v)
    return (int(r * 255), int(g * 255), int(b * 255))


def entries():
    """[(slot, kind, name, (r, g, b))] for every slot in use."""
    out = []
    for i, n in enumerate(C.LOOK_NAMES):
        out.append((LOOK0 + i, "look", n, LOOK_RGB.get(n) or _hashed(n)))
    out.append((STEPS, "steps", "steps", (230, 200, 60)))
    out.append((DOOR, "door", "door", (70, 40, 20)))
    for i, n in enumerate(C.HOUSE_LOOKS):
        out.append((HOUSE0 + i, "house", n, HOUSE_RGB.get(n) or _hashed(n)))
    for i, n in enumerate(C.WALL_LOOKS):
        out.append((WALL0 + i, "wall", n, WALL_RGB.get(n) or _hashed(n)))
    for i, n in enumerate(C.PROP_KINDS):
        out.append((PROP0 + i, "prop", n, _hashed(n, 0.6, 0.55) if n in TREES else _hashed(n, 0.75, 0.95)))
    for i, n in enumerate(C.FEATURE_KINDS):
        r, g, b = colorsys.hsv_to_rgb((i * 0.618034 + 0.8) % 1.0, 0.7, 0.85)
        out.append((FEATURE0 + i, "feature", n, (int(r * 255), int(g * 255), int(b * 255))))
    out.append((GATEWAY, "gateway", "gateway", (255, 40, 40)))
    out.append((SPAWN, "spawn", "spawn", (255, 255, 0)))
    for k in range(ZONE_N):
        r, g, b = colorsys.hsv_to_rgb((k * 0.618034) % 1.0, 0.45, 0.95)
        out.append((ZONE0 + k, "zone", "zone%d" % (k + 1), (int(r * 255), int(g * 255), int(b * 255))))
    for slot, kind, name, _ in out:
        assert 1 <= slot <= 255, (slot, kind, name)
    assert len(C.LOOK_NAMES) <= STEPS - LOOK0 and len(C.HOUSE_LOOKS) <= WALL0 - HOUSE0
    assert len(C.WALL_LOOKS) <= PROP0 - WALL0 and len(C.PROP_KINDS) <= FEATURE0 - PROP0
    assert len(C.FEATURE_KINDS) <= GATEWAY - FEATURE0
    return out


def by_slot():
    return {s: (k, n) for s, k, n, _ in entries()}


def slot(kind, name):
    for s, k, n, _ in entries():
        if k == kind and n == name:
            return s
    raise KeyError("%s %s" % (kind, name))


def rgba():
    pal = [(0, 0, 0, 255)] * 256
    for i in range(1, 256):
        pal[i] = (40, 40, 40, 255)  # (unused slots: dark grey)
    for s, _, _, c in entries():
        pal[s] = (c[0], c[1], c[2], 255)
    return pal


def write_images():
    from PIL import Image, ImageDraw
    pal = rgba()
    img = Image.new("RGBA", (256, 1))
    for i in range(1, 256):
        img.putpixel((i - 1, 0), pal[i])
    img.save(os.path.join(HERE, "palette.png"))
    rows = entries()
    cols = 4
    per = (len(rows) + cols - 1) // cols
    W, H = 230, 16
    leg = Image.new("RGB", (cols * W, per * H + 4), (24, 24, 28))
    d = ImageDraw.Draw(leg)
    for k, (s, kind, name, c) in enumerate(rows):
        x, y = (k // per) * W, (k % per) * H + 2
        d.rectangle((x + 4, y + 1, x + 18, y + 13), fill=c)
        d.text((x + 24, y + 2), "%3d %s %s" % (s, kind, name), fill=(230, 230, 230))
    leg.save(os.path.join(HERE, "legend.png"))
    print("wrote palette.png, legend.png (%d slots)" % len(rows))


if __name__ == "__main__":
    write_images()
