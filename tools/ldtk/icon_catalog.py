"""The icon catalog: a plan holding one of every prop, feature, house look and wall look, laid out
in rows on open grass (references/zones/ldtk/icon_catalog.json + icon_cells.json: each icon's
cell in plan metres). The builder builds it (CATALOG=...), tests/ldtk/icon_sheet renders it from
straight above, and this cuts the icons: icon_sheet.png + icon_sheet.json (pixel rects), which
assets.py uses for the LDtk icons.

  python3 tools/ldtk/icon_catalog.py plan     write the catalog plan
  python3 tools/ldtk/icon_catalog.py cut      cut the render into icons
  tools/ldtk/icons.sh                         all of it: plan, build, render, cut, refresh LDtk
"""
import json, os, sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import catalog as C

ROW_W = 64.0
GAP = 1.0
PLAN = os.path.join(C.ASSETS, "icon_catalog.json")
CELLS = os.path.join(C.ASSETS, "icon_cells.json")
RENDER = os.environ.get("ICON_RENDER", os.path.join(C.ASSETS, "icon_render.png"))
RENDER_INFO = RENDER[:-4] + ".json"


def layout():
    items = []  # (name, w, d)
    for k in C.PROP_KINDS:
        items.append(("prop:" + k, 3.0, 3.0) if k not in ("stall", "rack", "line", "cart") else ("prop:" + k, 4.0, 3.0))
    for k, size in C.FEATURE_KINDS.items():
        if k in ("forest", "mist", "no_climb"):
            w, d = (6.0, 6.0) if k == "forest" else (3.0, 3.0)
        elif size:
            w, d = float(size[0]), float(size[1])
        else:
            w, d = 5.0, 5.0
        items.append(("feature:" + k, w + 1.0, d + 1.0))
    for k in C.HOUSE_LOOKS:
        items.append(("house:" + k, 6.0, 5.0))
    for k in C.WALL_LOOKS:
        items.append(("wall:" + k, 5.0, 2.0))
    cells = {}
    x = z = 0.0
    row_d = 0.0
    for name, w, d in items:
        if x + w > ROW_W:
            x = 0.0
            z += row_d + GAP
            row_d = 0.0
        cells[name] = [x, z, x + w, z + d]
        x += w + GAP
        row_d = max(row_d, d)
    W = ROW_W
    D = z + row_d
    # (centred on the map's middle, as plans are)
    for k, r in cells.items():
        cells[k] = [r[0] - W / 2, r[1] - D / 2, r[2] - W / 2, r[3] - D / 2]
    return cells, (int(W) + 2, int(D) + 2)


def plan():
    cells, size = layout()
    pl = {"name": "icon_catalog", "title": "Icon catalog", "size": list(size), "spawn": [0, 0], "notes": [],
          "ground": [{"rect": [-size[0], -size[1], size[0], size[1]], "y": 0.0, "look": "grass", "beyond": True},
                     {"rect": [-size[0] / 2, -size[1] / 2, size[0] / 2, size[1] / 2], "y": 0.0, "look": "grass"}],
          "steps": [], "houses": [], "walls": [], "props": [], "features": [], "exits": []}
    for name, r in cells.items():
        group, kind = name.split(":")
        cx, cz = (r[0] + r[2]) / 2, (r[1] + r[3]) / 2
        if group == "prop":
            if kind in ("stall", "rack", "line", "bench", "cart"):
                pl["props"].append({"kind": kind, "rect": [cx - 1.4, cz - 0.6, cx + 1.4, cz + 0.6], "y": 0.0})
            else:
                pl["props"].append({"kind": kind, "at": [cx, cz], "y": 0.0})
        elif group == "feature":
            size_ = C.FEATURE_KINDS[kind]
            f = {"kind": kind, "y": 0.0}
            if kind in ("forest", "mist", "no_climb"):
                f["rect"] = [r[0] + 0.5, r[1] + 0.5, r[2] - 0.5, r[3] - 0.5]
                if kind == "forest":
                    f["n"] = 3
            elif size_:
                f["rect"] = [r[0] + 0.5, r[1] + 0.5, r[2] - 0.5, r[3] - 0.5]
            else:
                f["at"] = [cx, cz]
            defaults = {"bridge": {"dir": "ew"}, "arch_bridge": {"dir": "ew"}, "gateway": {"dir": "s"}, "amphitheatre": {"radii": [1.5, 2.2]},
                        "waterwheel": {"r": 1.2}, "kiln": {"r": 1.0}, "hedge": {"h": 1.2}, "boat": {"dir": "ns"}, "barge": {"dir": "s"},
                        "fall": {"dir": "s"}, "slipway": {"dir": "s", "from_y": 0.0}, "aqueduct": {"dir": "w"}, "sand_flow": {"dir": "s"},
                        "ladder": {"dir": "s", "height": 2.0}, "pavilion": {"r": 2.0}, "statue_head": {"r": 1.5}, "hex_pillar": {"h": 3.0, "w": 1.5}}
            f.update(defaults.get(kind, {}))
            pl["features"].append(f)
        elif group == "house":
            pl["houses"].append({"rect": [r[0] + 0.5, r[1] + 0.5, r[2] - 0.5, r[3] - 0.5], "base_y": 0.0, "storeys": 1,
                                 "roof": {"adobe": "adobe", "ruin": "none", "bay": "terrace", "foundry": "terrace", "plank": "flat"}.get(kind, "gable"),
                                 "door": [cx, r[3] - 0.5, "s"], "look": kind})
        elif group == "wall":
            pl["walls"].append({"rect": [r[0] + 0.5, cz - 0.15, r[2] - 0.5, cz + 0.15], "y0": 0.0, "h": 1.0, "look": kind})
    os.makedirs(C.ASSETS, exist_ok=True)
    json.dump(pl, open(PLAN, "w"), indent=1)
    # (the same ground with nothing on it: rendered too, the difference is the icons' alpha)
    empty = dict(pl, houses=[], walls=[], props=[], features=[])
    json.dump(empty, open(PLAN.replace(".json", "_empty.json"), "w"), indent=1)
    json.dump({"cells": cells, "size": size}, open(CELLS, "w"), indent=1)
    print("catalog plan:", PLAN, "size", size, len(cells), "icons")


def cut():
    """icon_render.png (straight down over the catalog; icon_render.json: the plan rect it shows)
    -> icon_sheet.png + icon_sheet.json (each icon's pixel rect in the sheet)."""
    from PIL import Image
    info = json.load(open(RENDER_INFO))
    cells = json.load(open(CELLS))["cells"]
    im = Image.open(RENDER).convert("RGBA")
    # (the ground under the catalog renders pure black - keyed out; the objects never reach it)
    from PIL import ImageFilter
    mask = im.convert("RGB").point(lambda v: 255 if v > 10 else 0).convert("L").point(lambda v: 255 if v > 0 else 0)
    mask = mask.filter(ImageFilter.MinFilter(3)).filter(ImageFilter.MaxFilter(3))
    im.putalpha(mask)
    x0, z0, x1, z1 = info["rect"]
    sx = im.width / (x1 - x0)
    sz = im.height / (z1 - z0)
    out = {}
    tiles = []
    for name, r in cells.items():
        box = (int((r[0] - x0) * sx), int((r[1] - z0) * sz), int((r[2] - x0) * sx), int((r[3] - z0) * sz))
        t = im.crop(box)
        bb = t.getchannel("A").getbbox()
        if not bb:
            continue  # (nothing seen from above: the lettered icon stands in)
        t = t.crop((max(0, bb[0] - 2), max(0, bb[1] - 2), min(t.width, bb[2] + 2), min(t.height, bb[3] + 2)))
        tiles.append((name, t))
    cols = 10
    cw = max(t.width for _, t in tiles)
    ch = max(t.height for _, t in tiles)
    sheet = Image.new("RGBA", (cols * cw, ((len(tiles) + cols - 1) // cols) * ch), (0, 0, 0, 0))
    for i, (name, t) in enumerate(tiles):
        x, y = (i % cols) * cw, (i // cols) * ch
        sheet.paste(t, (x, y))
        out[name] = [x, y, t.width, t.height]
    sheet.save(os.path.join(C.ASSETS, "icon_sheet.png"))
    json.dump(out, open(os.path.join(C.ASSETS, "icon_sheet.json"), "w"), indent=1)
    print("icon sheet:", len(out), "icons")


if __name__ == "__main__":
    {"plan": plan, "cut": cut}[sys.argv[1] if len(sys.argv) > 1 else "plan"]()
