"""The design files' tile sets (references/zones/ldtk/*.png), made from the game's own data:
  ground.png  - a swatch per ground look (catalog.LOOKS: the look's pixel texture, tinted)
  heights.png - a see-through shade per height step, labelled with its height (dark low, light high)
  icons.png   - an icon per prop / feature / house / wall look: cut from icon_sheet.png, the game's
                top-down render of them all (tests/ldtk/icon_sheet - run it to refresh), or a
                lettered disc where the sheet hasn't got one yet.
  python3 tools/ldtk/assets.py
"""
import json, os, sys
from PIL import Image, ImageDraw, ImageFont

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import catalog as C

T = C.PX  # ground and height tiles: one metre
ICON = 64  # icon tiles
COLS = 8


def _font(size):
    for f in ("/System/Library/Fonts/Supplemental/Arial Bold.ttf", "/System/Library/Fonts/Helvetica.ttc", "/Library/Fonts/Arial.ttf"):
        if os.path.exists(f):
            return ImageFont.truetype(f, size)
    return ImageFont.load_default()


def swatch(look):
    name, tex, tint = look
    if tex and os.path.exists(os.path.join(C.TEXTURES, tex + ".png")):
        im = Image.open(os.path.join(C.TEXTURES, tex + ".png")).convert("RGB").resize((T, T), Image.NEAREST)
        px = im.load()
        for y in range(T):
            for x in range(T):
                r, g, b = px[x, y]
                px[x, y] = (min(255, int(r * tint[0])), min(255, int(g * tint[1])), min(255, int(b * tint[2])))
        return im
    # (water: a flat colour, a few lighter ripple dashes)
    c = tuple(int(255 * v) for v in tint)
    im = Image.new("RGB", (T, T), c)
    d = ImageDraw.Draw(im)
    lc = tuple(min(255, int(v * 1.3) + 20) for v in c)
    for (x, y) in ((6, 9), (22, 17), (10, 28), (27, 33)):
        d.line([(x, y), (x + 7, y)], fill=lc, width=2)
    return im


def ground_png():
    n = len(C.LOOKS)
    rows = (n + COLS - 1) // COLS
    out = Image.new("RGBA", (COLS * T, rows * T), (0, 0, 0, 0))
    for i, lk in enumerate(C.LOOKS):
        out.paste(swatch(lk), ((i % COLS) * T, (i // COLS) * T))
    return out


def heights_png():
    rows = (C.H_COUNT + COLS - 1) // COLS
    out = Image.new("RGBA", (COLS * T, rows * T), (0, 0, 0, 0))
    font = _font(11)
    for v in range(1, C.H_COUNT + 1):
        y = C.h_of(v)
        t = (v - 1) / (C.H_COUNT - 1)
        # (low: dark shade, high: light; the ground look shows through)
        tile = Image.new("RGBA", (T, T), (0, 0, 0, 0))
        d = ImageDraw.Draw(tile)
        if y < 0:
            d.rectangle([0, 0, T - 1, T - 1], fill=(10, 20, 60, 110))
        else:
            k = min(1.0, y / 8.0)
            d.rectangle([0, 0, T - 1, T - 1], fill=(int(255 * k), int(255 * k), int(255 * k), int(40 + 70 * abs(k - 0.4))))
        label = ("%g" % y)
        d.text((3, 2), label, font=font, fill=(255, 255, 255, 230), stroke_width=2, stroke_fill=(0, 0, 0, 230))
        i = v - 1
        out.paste(tile, ((i % COLS) * T, (i // COLS) * T))
    return out


def icon_names():
    """Every icon, in tile order: props, features, house looks, wall looks, then the markers."""
    names = ["prop:" + k for k in C.PROP_KINDS] + ["feature:" + k for k in C.FEATURE_NAMES]
    names += ["house:" + k for k in C.HOUSE_LOOKS] + ["wall:" + k for k in C.WALL_LOOKS]
    names += ["mark:exit", "mark:spawn", "mark:steps", "mark:beyond"]
    names += ["dir:" + d for d in C.FEATURE_DIRS]
    return names


def _glyph(name):
    kind = name.split(":")[1]
    im = Image.new("RGBA", (ICON, ICON), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    if name.startswith("dir:"):
        arrows = {"n": [(32, 8), (52, 40), (12, 40)], "s": [(32, 56), (52, 24), (12, 24)], "e": [(56, 32), (24, 12), (24, 52)],
                  "w": [(8, 32), (40, 12), (40, 52)]}
        if kind in arrows:
            d.polygon(arrows[kind], fill=(255, 230, 120, 255), outline=(40, 30, 10, 255))
        else:
            d.ellipse([16, 16, 48, 48], outline=(255, 230, 120, 255), width=4)
            d.text((22, 22), kind[:2], font=_font(14), fill=(255, 230, 120, 255))
        return im
    col = C.PROP_COLOURS.get(kind, (150 + hash(kind) % 80, 120 + hash(kind[::-1]) % 100, 110 + hash(kind + "x") % 120))
    if name.startswith("mark:"):
        col = {"exit": (230, 90, 60), "spawn": (240, 240, 240), "steps": (200, 190, 170), "beyond": (90, 140, 110)}[kind]
    d.ellipse([4, 4, ICON - 5, ICON - 5], fill=col + (235,), outline=(20, 20, 20, 255), width=3)
    d.text((ICON // 2, ICON // 2), kind[:3], font=_font(15), fill=(255, 255, 255, 255), anchor="mm", stroke_width=2, stroke_fill=(0, 0, 0, 255))
    return im


def icons_png():
    names = icon_names()
    rows = (len(names) + COLS - 1) // COLS
    out = Image.new("RGBA", (COLS * ICON, rows * ICON), (0, 0, 0, 0))
    sheet_path = os.path.join(C.ASSETS, "icon_sheet.png")
    sheet_idx = os.path.join(C.ASSETS, "icon_sheet.json")
    sheet = Image.open(sheet_path).convert("RGBA") if os.path.exists(sheet_path) and os.path.exists(sheet_idx) else None
    cells = json.load(open(sheet_idx)) if sheet else {}
    for i, n in enumerate(names):
        im = None
        if sheet and n in cells:
            x, y, w, h = cells[n]
            im = sheet.crop((x, y, x + w, y + h))
            im.thumbnail((ICON, ICON), Image.LANCZOS)
            pad = Image.new("RGBA", (ICON, ICON), (0, 0, 0, 0))
            pad.paste(im, ((ICON - im.width) // 2, (ICON - im.height) // 2))
            im = pad
        if im is None:
            im = _glyph(n)
        out.paste(im, ((i % COLS) * ICON, (i // COLS) * ICON))
    return out, names


def icon_rect(name, names=None):
    names = names or icon_names()
    i = names.index(name)
    return {"x": (i % COLS) * ICON, "y": (i // COLS) * ICON, "w": ICON, "h": ICON}


# (maps only the Godot map editor opens - not LDtk's: their own builders, own plan formats beside
# the grid; id: (set, plan under references/zones, centre - far from the world's maps))
EDITOR_MAPS = {"tiers": ("tiers", "tiers_test.json", (0, 1000)), "vale": ("forest", "forest/forest_vale.json", (400, -400))}


def build():
    os.makedirs(C.ASSETS, exist_ok=True)
    ground_png().save(os.path.join(C.ASSETS, "ground.png"))
    heights_png().save(os.path.join(C.ASSETS, "heights.png"))
    icons, names = icons_png()
    icons.save(os.path.join(C.ASSETS, "icons.png"))
    # (for the Godot map editor: the looks in order, their swatch's place and average colour)
    looks = [{"name": l[0], "tile": i, "colour": list(swatch(l).resize((1, 1), Image.BOX).getpixel((0, 0)))} for i, l in enumerate(C.LOOKS)]
    json.dump({"looks": looks, "tile": T, "cols": COLS, "water": sorted(C.WATER_LOOKS), "props": C.PROP_KINDS,
               "features": C.FEATURE_NAMES, "icons": names, "icon": ICON,
               "feature_sizes": C.FEATURE_KINDS, "feature_defaults": C.FEATURE_DEFAULTS, "rect_props": C.RECT_PROPS,
               "house_looks": C.HOUSE_LOOKS, "roofs": C.ROOFS, "wall_looks": C.WALL_LOOKS, "dirs": C.DIRS, "feature_dirs": C.FEATURE_DIRS,
               "maps": [{"id": m, "set": v[0], "path": "res://references/zones/" + v[1], "centre": list(v[2])} for m, v in list(C.MAPS.items()) + list(EDITOR_MAPS.items())]}, open(os.path.join(C.ASSETS, "catalog.json"), "w"), indent=1)
    return names


if __name__ == "__main__":
    build()
    print("tile sets ->", C.ASSETS)
