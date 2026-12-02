"""Makes / refreshes the map design project, references/zones/world.ldtk (LDtk 1.5.3).

  python3 tools/ldtk/ldtk_project.py              refresh: tile sets + definitions from catalog.py;
                                                 maps in catalog.MAPS not in the project yet are
                                                 brought in from their plan JSON; painted maps kept
  python3 tools/ldtk/ldtk_project.py --reexport gorge hamlet
                                                 replace those maps from their plan JSON

The project: one level per map, placed on the world canvas where the map lies (Free layout, 40 px
a metre, plan x east -> right, plan z south -> down). Layers, top to bottom:
  Entities - Prop, Feature, House, Wall, Steps, Exit, Spawn, Beyond (ground past the map's edge)
  Height   - IntGrid: a value per 0.5 m step (catalog.h_value), drawn as labelled shades
  Ground   - IntGrid: a value per ground look, drawn with the look's swatch
Objects take their height from the Height layer under them; a "y" (base_y, y0, from_y, to_y)
set on one overrides it. Definitions keep their uids across refreshes (matched by identifier),
so painted maps survive new kinds being added.
"""
import copy, json, os, sys, uuid

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import catalog as C
import assets

TPL = json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "templates.json")))
PX = C.PX


def iid():
    return str(uuid.uuid4())


class Uids:
    """uids by key ("layer:Height", "field:Prop.kind", ...): an existing project's kept."""

    def __init__(self, old):
        self.map = {}
        self.next = 1
        if old:
            d = old["defs"]
            for t in d["tilesets"]:
                self.map["tileset:" + t["identifier"]] = t["uid"]
            for e in d["enums"]:
                self.map["enum:" + e["identifier"]] = e["uid"]
            for l in d["layers"]:
                self.map["layer:" + l["identifier"]] = l["uid"]
                for g in l["autoRuleGroups"]:
                    self.map["group:%s.%s" % (l["identifier"], g["name"])] = g["uid"]
                    for r in g["rules"]:
                        self.map["rule:%s.%s.%s" % (l["identifier"], g["name"], r["pattern"][0])] = r["uid"]
            for e in d["entities"]:
                self.map["entity:" + e["identifier"]] = e["uid"]
                for f in e["fieldDefs"]:
                    self.map["field:%s.%s" % (e["identifier"], f["identifier"])] = f["uid"]
            for f in d["levelFields"]:
                self.map["levelfield:" + f["identifier"]] = f["uid"]
            for lv in old["levels"]:
                self.map["level:" + lv["identifier"]] = lv["uid"]
            self.next = max(old.get("nextUid", 1), max(self.map.values(), default=0) + 1)

    def __call__(self, key):
        if key not in self.map:
            self.map[key] = self.next
            self.next += 1
        return self.map[key]


def hexcol(c):
    return "#%02X%02X%02X" % tuple(int(v) for v in c[:3])


def intcol(c):
    return (int(c[0]) << 16) | (int(c[1]) << 8) | int(c[2])


# --- Definitions -------------------------------------------------------------------------------

def tileset(uid, ident, png, grid):
    from PIL import Image
    im = Image.open(os.path.join(C.ASSETS, png))
    t = copy.deepcopy(TPL["tileset"])
    t.update({"identifier": ident, "uid": uid, "relPath": "ldtk/" + png, "pxWid": im.width, "pxHei": im.height,
              "tileGridSize": grid, "__cWid": im.width // grid, "__cHei": im.height // grid, "spacing": 0, "padding": 0,
              "tags": [], "tagsSourceEnumUid": None, "enumTags": [], "customData": [], "savedSelections": [],
              "cachedPixelData": None, "embedAtlas": None})
    return t


def enum(uid, ident, values, icons_uid=None, icon_prefix=None, names=None, colours=None):
    e = copy.deepcopy(TPL["enum"])
    vals = []
    for i, v in enumerate(values):
        tv = {"id": v, "tileRect": None, "color": intcol(colours[i]) if colours else 0x808080}
        if icons_uid is not None and icon_prefix and (icon_prefix + v) in names:
            r = assets.icon_rect(icon_prefix + v, names)
            r["tilesetUid"] = icons_uid
            tv["tileRect"] = r
        vals.append(tv)
    e.update({"identifier": ident, "uid": uid, "values": vals, "iconTilesetUid": icons_uid, "externalRelPath": None,
              "externalFileChecksum": None, "tags": []})
    return e


def fdef(uid, ident, kind, enum_def=None, null=True, display="ValueOnly", default=None):
    tkey = {"Int": "Int", "Float": "Float", "String": "String", "Multilines": "Multilines", "Bool": "Bool"}.get(kind, "LocalEnum.SomeEnum")
    f = copy.deepcopy(TPL["fields"][tkey])
    f.update({"identifier": ident, "uid": uid, "canBeNull": null, "editorDisplayMode": display, "editorAlwaysShow": False,
              "editorShowInWorld": False, "defaultOverride": default, "isArray": False, "doc": None})
    if enum_def:
        f["type"] = "F_Enum(%d)" % enum_def["uid"]
        f["__type"] = "LocalEnum." + enum_def["identifier"]
    return f


def edef(uid, ident, w, h, colour, fields, resizable=True, pivot=(0.5, 0.5), icons_uid=None, icon=None, names=None,
         render="Tile", out_of_bounds=False, hollow=False, show_name=False, fill=0.6):
    e = copy.deepcopy(TPL["entity"])
    e.update({"identifier": ident, "uid": uid, "width": w, "height": h, "resizableX": resizable, "resizableY": resizable,
              "color": colour, "renderMode": render, "showName": show_name, "pivotX": pivot[0], "pivotY": pivot[1],
              "tilesetId": icons_uid if icon else None, "tileRenderMode": "FitInside", "allowOutOfBounds": out_of_bounds,
              "hollow": hollow, "fillOpacity": fill, "maxCount": 0, "tags": [], "doc": None, "minWidth": None,
              "minHeight": None, "maxWidth": None, "maxHeight": None, "keepAspectRatio": False, "nineSliceBorders": []})
    if icon:
        r = assets.icon_rect(icon, names)
        r["tilesetUid"] = icons_uid
        e["tileRect"] = r
        e["uiTileRect"] = r
    else:
        e["tileRect"] = None
        e["uiTileRect"] = None
    e["fieldDefs"] = fields
    return e


def layer(uid, ident, kind, grid=PX, tileset_uid=None, values=None, groups=None, opacity=1.0):
    t = copy.deepcopy(TPL["layer_entities"] if kind == "Entities" else TPL["layer_intgrid"])
    t.update({"identifier": ident, "uid": uid, "gridSize": grid, "displayOpacity": opacity, "tilesetDefUid": tileset_uid,
              "intGridValues": values or [], "intGridValuesGroups": [], "autoRuleGroups": groups or [], "doc": None,
              "autoSourceLayerDefUid": None, "uiColor": None})
    return t


def tile_rules(uids, layer_ident, values, tile_of):
    """One rule group: each IntGrid value draws its tile (1x1 pattern)."""
    g = copy.deepcopy(TPL["rule_group"])
    g.update({"uid": uids("group:%s.tiles" % layer_ident), "name": "tiles", "active": True})
    rules = []
    for v in values:
        r = copy.deepcopy(TPL["rule"])
        r.update({"uid": uids("rule:%s.tiles.%d" % (layer_ident, v)), "size": 1, "pattern": [v], "tileRectsIds": [[tile_of(v)]],
                  "xModulo": 1, "yModulo": 1, "xOffset": 0, "yOffset": 0, "breakOnMatch": True, "chance": 1, "alpha": 1,
                  "checker": "None", "tileMode": "Single", "flipX": False, "flipY": False, "perlinActive": False,
                  "outOfBoundsValue": None, "invalidated": False})
        rules.append(r)
    g["rules"] = rules
    return g


def defs(uids, names):
    D = {}
    ts_ground = tileset(uids("tileset:Ground"), "Ground", "ground.png", PX)
    ts_heights = tileset(uids("tileset:Heights"), "Heights", "heights.png", PX)
    ts_icons = tileset(uids("tileset:Icons"), "Icons", "icons.png", assets.ICON)
    D["tilesets"] = [ts_ground, ts_heights, ts_icons]
    iu = ts_icons["uid"]
    look_cols = [assets.swatch(l).resize((1, 1)).getpixel((0, 0)) for l in C.LOOKS]
    E = {
        "Look": enum(uids("enum:Look"), "Look", C.LOOK_NAMES, colours=look_cols),
        "PropKind": enum(uids("enum:PropKind"), "PropKind", C.PROP_KINDS, iu, "prop:", names),
        "FeatureKind": enum(uids("enum:FeatureKind"), "FeatureKind", C.FEATURE_NAMES, iu, "feature:", names),
        "HouseLook": enum(uids("enum:HouseLook"), "HouseLook", C.HOUSE_LOOKS, iu, "house:", names),
        "Roof": enum(uids("enum:Roof"), "Roof", C.ROOFS),
        "WallLook": enum(uids("enum:WallLook"), "WallLook", C.WALL_LOOKS, iu, "wall:", names),
        "Dir": enum(uids("enum:Dir"), "Dir", C.DIRS, iu, "dir:", names),
        "FeatureDir": enum(uids("enum:FeatureDir"), "FeatureDir", C.FEATURE_DIRS, iu, "dir:", names),
        "Set": enum(uids("enum:Set"), "Set", C.SETS),
    }
    D["enums"] = list(E.values())
    D["externalEnums"] = []

    def F(ent, ident, kind, enum_name=None, **k):
        return fdef(uids("field:%s.%s" % (ent, ident)), ident, kind, E.get(enum_name), **k)

    ents = [
        edef(uids("entity:Prop"), "Prop", PX, PX, "#E8C060", [
            F("Prop", "kind", "Enum", "PropKind", null=False, display="EntityTile"),
            F("Prop", "y", "Float"), F("Prop", "params", "String")], icons_uid=iu, icon="prop:crate", names=names),
        edef(uids("entity:Feature"), "Feature", PX * 2, PX * 2, "#60A0E8", [
            F("Feature", "kind", "Enum", "FeatureKind", null=False, display="EntityTile"),
            F("Feature", "dir", "Enum", "FeatureDir"), F("Feature", "look", "String"), F("Feature", "y", "Float"),
            F("Feature", "note", "String"), F("Feature", "params", "String")], icons_uid=iu, icon="feature:bridge", names=names,
            out_of_bounds=True),
        edef(uids("entity:House"), "House", PX * 5, PX * 4, "#D87850", [
            F("House", "look", "Enum", "HouseLook", null=False, display="EntityTile"),
            F("House", "storeys", "Int", null=False, default={"id": "V_Int", "params": [1]}),
            F("House", "roof", "Enum", "Roof", null=False), F("House", "door_side", "Enum", "Dir", null=False),
            F("House", "door_at", "Float"), F("House", "base_y", "Float")], pivot=(0, 0), icons_uid=iu, icon="house:plaster",
            names=names, show_name=False),
        edef(uids("entity:Wall"), "Wall", PX * 4, PX // 4 * 1, "#A0A0A8", [
            F("Wall", "look", "Enum", "WallLook", null=False), F("Wall", "h", "Float", null=False, default={"id": "V_Float", "params": [1.0]}),
            F("Wall", "y0", "Float")], pivot=(0, 0), render="Rectangle"),
        edef(uids("entity:Steps"), "Steps", PX * 2, PX * 2, "#C8BEAA", [
            F("Steps", "dir", "Enum", "Dir", null=False, display="EntityTile"), F("Steps", "from_y", "Float"),
            F("Steps", "to_y", "Float")], pivot=(0, 0), icons_uid=iu, icon="mark:steps", names=names),
        edef(uids("entity:Exit"), "Exit", PX, PX, "#E85A3C", [
            F("Exit", "to", "String", null=False, display="NameAndValue")], resizable=False, icons_uid=iu, icon="mark:exit",
            names=names),
        edef(uids("entity:Spawn"), "Spawn", PX, PX, "#F0F0F0", [], resizable=False, icons_uid=iu, icon="mark:spawn", names=names),
        edef(uids("entity:Beyond"), "Beyond", PX * 8, PX * 8, "#5A8C6E", [
            F("Beyond", "look", "Enum", "Look", null=False, display="NameAndValue"), F("Beyond", "y", "Float", null=False)],
            pivot=(0, 0), render="Rectangle", out_of_bounds=True, hollow=True, fill=0.15),
    ]
    for e in ents:
        if e["identifier"] == "Wall":
            e["tileRect"] = None
    D["entities"] = ents
    hvals = [{"value": v, "identifier": ("h%g" % C.h_of(v)).replace("-", "m").replace(".", "_"),
              "color": hexcol([int(255 * (v - 1) / (C.H_COUNT - 1))] * 3), "tile": None, "groupUid": 0} for v in range(1, C.H_COUNT + 1)]
    gvals = [{"value": i + 1, "identifier": n, "color": hexcol(look_cols[i]), "tile": {"tilesetUid": ts_ground["uid"], "x": (i % assets.COLS) * PX,
              "y": (i // assets.COLS) * PX, "w": PX, "h": PX}, "groupUid": 0} for i, n in enumerate(C.LOOK_NAMES)]
    D["layers"] = [
        layer(uids("layer:Entities"), "Entities", "Entities"),
        layer(uids("layer:Height"), "Height", "IntGrid", tileset_uid=ts_heights["uid"], values=hvals, opacity=0.85,
              groups=[tile_rules(uids, "Height", range(1, C.H_COUNT + 1), lambda v: v - 1)]),
        layer(uids("layer:Ground"), "Ground", "IntGrid", tileset_uid=ts_ground["uid"], values=gvals,
              groups=[tile_rules(uids, "Ground", range(1, len(C.LOOKS) + 1), lambda v: v - 1)]),
    ]
    D["levelFields"] = [
        fdef(uids("levelfield:name"), "name", "String", null=False, display="Hidden"),
        fdef(uids("levelfield:title"), "title", "String", null=False),
        fdef(uids("levelfield:set"), "set", "Enum", E["Set"], null=False),
        fdef(uids("levelfield:notes"), "notes", "Multilines", display="Hidden"),
    ]
    return D, E


# --- Instances -----------------------------------------------------------------------------------

def finst(fd, value):
    t = fd["__type"]
    f = {"__identifier": fd["identifier"], "__type": t, "__value": value, "__tile": None, "defUid": fd["uid"]}
    if value is None:
        f["realEditorValues"] = [None]
    else:
        vid = {"Int": "V_Int", "Float": "V_Float", "Bool": "V_Bool"}.get(t, "V_String")
        f["realEditorValues"] = [{"id": vid, "params": [value]}]
    return f


def einst(D, ident, px, w, h, values, level_px):
    ed = next(e for e in D["entities"] if e["identifier"] == ident)
    e = copy.deepcopy(TPL["entity_instance"])
    fields = []
    tile = copy.deepcopy(ed["tileRect"])
    for fd in ed["fieldDefs"]:
        v = values.get(fd["identifier"])
        fi = finst(fd, v)
        if fd["editorDisplayMode"] == "EntityTile" and v is not None:
            enum_uid = int(fd["type"][7:-1])
            en = next(x for x in D["enums"] if x["uid"] == enum_uid)
            tv = next((x for x in en["values"] if x["id"] == v), None)
            if tv and tv["tileRect"]:
                fi["__tile"] = tv["tileRect"]
                tile = tv["tileRect"]
        fields.append(fi)
    x, y = int(round(px[0])), int(round(px[1]))
    e.update({"__identifier": ident, "__grid": [x // PX, y // PX], "__pivot": [ed["pivotX"], ed["pivotY"]], "__tags": [],
              "__tile": tile, "__smartColor": ed["color"], "iid": iid(), "width": max(1, int(round(w))), "height": max(1, int(round(h))),
              "defUid": ed["uid"], "px": [x, y], "fieldInstances": fields,
              "__worldX": x + level_px[0], "__worldY": y + level_px[1]})
    return e


def autotiles(ld, grid, cwid):
    """The tiles LDtk would draw for an IntGrid layer's 1x1 rules (kept up to date on save)."""
    out = []
    rules = {r["pattern"][0]: r for g in ld["autoRuleGroups"] for r in g["rules"]}
    ts_cols = None
    for i, v in enumerate(grid):
        if v == 0 or v not in rules:
            continue
        r = rules[v]
        t = r["tileRectsIds"][0][0]
        ts_cols = ts_cols or assets.COLS
        cx, cy = i % cwid, i // cwid
        out.append({"px": [cx * PX, cy * PX], "src": [(t % ts_cols) * PX, (t // ts_cols) * PX], "f": 0, "t": t, "d": [r["uid"], i], "a": 1})
    return out


def layer_instances(D, lv, grids, entities):
    out = []
    w, h = lv["pxWid"] // PX, lv["pxHei"] // PX
    for ld in D["layers"]:
        tk = "li_Entities" if ld["__type"] == "Entities" else "li_IntGrid"
        li = copy.deepcopy(TPL[tk])
        li.update({"__identifier": ld["identifier"], "__type": ld["__type"], "__cWid": w, "__cHei": h, "__gridSize": PX,
                   "__opacity": ld["displayOpacity"], "iid": iid(), "levelId": lv["uid"], "layerDefUid": ld["uid"],
                   "pxOffsetX": 0, "pxOffsetY": 0, "visible": True, "optionalRules": [], "seed": 1234,
                   "overrideTilesetUid": None, "gridTiles": [], "entityInstances": [], "intGridCsv": [], "autoLayerTiles": []})
        if ld["__type"] == "IntGrid":
            ts = next(t for t in D["tilesets"] if t["uid"] == ld["tilesetDefUid"])
            li["__tilesetDefUid"] = ts["uid"]
            li["__tilesetRelPath"] = ts["relPath"]
            g = grids[ld["identifier"]]
            li["intGridCsv"] = g
            li["autoLayerTiles"] = autotiles(ld, g, w)
        else:
            li["__tilesetDefUid"] = None
            li["__tilesetRelPath"] = None
            li["entityInstances"] = entities
        out.append(li)
    return out


# --- Plans -> levels -------------------------------------------------------------------------

def _in(r, x, z):
    return r[0] <= x <= r[2] and r[1] <= z <= r[3]


def plan_grids(plan):
    """Height and look per tile, as the builder sees them (the top ground rect, stairs at their
    foot) - the map's own tiles only."""
    w, d = plan["size"]
    hg, lg = [], []
    for j in range(d):
        for i in range(w):
            x = -w / 2 + i + 0.5
            z = -d / 2 + j + 0.5
            y, look = 0.0, "grass"
            for g in plan["ground"]:
                if _in(g["rect"], x, z):
                    y, look = float(g["y"]), g["look"]
            for s in plan.get("steps", []):
                if _in(s["rect"], x, z):
                    y = float(s["from_y"])
            hg.append(C.h_value(y))
            lg.append(C.LOOK_NAMES.index(look) + 1 if look in C.LOOK_NAMES else 1)
    return hg, lg


def plan_to_level(D, uids, m, plan, set_, centre):
    w, d = plan["size"]
    lv = copy.deepcopy(TPL["level"])
    wx = int(round((centre[0] - w / 2) * PX))
    wy = int(round((centre[1] - d / 2) * PX))
    lv.update({"identifier": m, "iid": iid(), "uid": uids("level:" + m), "worldX": wx, "worldY": wy, "worldDepth": 0,
               "pxWid": w * PX, "pxHei": d * PX, "bgColor": None, "__bgColor": "#2A2F2A", "useAutoIdentifier": False,
               "__neighbours": [], "externalRelPath": None})
    hg, lg = plan_grids(plan)

    def P(x, z):
        return ((x + w / 2) * PX, (z + d / 2) * PX)

    def gy(x, z):
        i = min(w - 1, max(0, int(x + w / 2)))
        j = min(d - 1, max(0, int(z + d / 2)))
        return C.h_of(hg[j * w + i])

    def over(y, x, z):
        return None if y is None or abs(float(y) - gy(x, z)) < 0.01 else float(y)

    ents = []
    for g in plan["ground"]:
        if g.get("beyond"):
            r = g["rect"]
            ents.append(einst(D, "Beyond", P(r[0], r[1]), (r[2] - r[0]) * PX, (r[3] - r[1]) * PX, {"look": g["look"], "y": float(g["y"])}, (wx, wy)))
    for p in plan.get("props", []):
        known = {"kind", "at", "rect", "y"}
        params = {k: v for k, v in p.items() if k not in known}
        if "rect" in p:
            r = p["rect"]
            cx, cz = (r[0] + r[2]) / 2, (r[1] + r[3]) / 2
            size = (abs(r[2] - r[0]) * PX, abs(r[3] - r[1]) * PX)
        else:
            cx, cz = p["at"]
            size = (PX, PX)
        ents.append(einst(D, "Prop", P(cx, cz), size[0], size[1], {"kind": p["kind"], "y": over(p.get("y"), cx, cz),
                                                                    "params": json.dumps(params) if params else None}, (wx, wy)))
    for f in plan.get("features", []):
        known = {"kind", "at", "rect", "y", "dir", "look", "note"}
        params = {k: v for k, v in f.items() if k not in known}
        if "y" not in f:
            params["_noy"] = True  # (a feature placed by `at` alone - kept so on the way back)
        if "rect" in f:
            r = f["rect"]
            cx, cz = (r[0] + r[2]) / 2, (r[1] + r[3]) / 2
            size = (abs(r[2] - r[0]) * PX, abs(r[3] - r[1]) * PX)
            params["_shape"] = "rect"
        else:
            cx, cz = f.get("at", [0, 0])
            size = (PX * 2, PX * 2)
        ents.append(einst(D, "Feature", P(cx, cz), size[0], size[1], {
            "kind": f["kind"], "dir": f.get("dir"), "look": f.get("look"), "y": over(f.get("y"), cx, cz) if "y" in f else None,
            "note": f.get("note"), "params": json.dumps(params) if params else None}, (wx, wy)))
    for h in plan.get("houses", []):
        r = h["rect"]
        door = h["door"]
        side = door[2]
        at = float(door[0]) if side in ("n", "s") else float(door[1])
        cx, cz = (r[0] + r[2]) / 2, (r[1] + r[3]) / 2
        ents.append(einst(D, "House", P(r[0], r[1]), (r[2] - r[0]) * PX, (r[3] - r[1]) * PX, {
            "look": h.get("look", "plaster"), "storeys": int(h["storeys"]), "roof": h["roof"], "door_side": side,
            "door_at": at, "base_y": over(h.get("base_y", 0.0), cx, cz)}, (wx, wy)))
    for wl in plan.get("walls", []):
        r = wl["rect"]
        cx, cz = (r[0] + r[2]) / 2, (r[1] + r[3]) / 2
        ents.append(einst(D, "Wall", P(r[0], r[1]), (r[2] - r[0]) * PX, (r[3] - r[1]) * PX, {
            "look": wl.get("look", "stone"), "h": float(wl["h"]), "y0": over(wl.get("y0"), cx, cz)}, (wx, wy)))
    for s in plan.get("steps", []):
        r = s["rect"]
        ents.append(einst(D, "Steps", P(r[0], r[1]), (r[2] - r[0]) * PX, (r[3] - r[1]) * PX, {
            "dir": s["dir"], "from_y": float(s["from_y"]), "to_y": float(s["to_y"])}, (wx, wy)))
    for e in plan.get("exits", []):
        ents.append(einst(D, "Exit", P(*e["at"]), PX, PX, {"to": e["to"]}, (wx, wy)))
    ents.append(einst(D, "Spawn", P(*plan["spawn"]), PX, PX, {}, (wx, wy)))
    fl = {f["identifier"]: f for f in D["levelFields"]}
    lv["fieldInstances"] = [finst(fl["name"], plan["name"]), finst(fl["title"], plan["title"]), finst(fl["set"], set_),
                            finst(fl["notes"], "\n".join(plan.get("notes", [])) or None)]
    lv["layerInstances"] = layer_instances(D, lv, {"Height": hg, "Ground": lg}, ents)
    return lv


def refresh_level(D, lv):
    """An existing level's layers re-pointed at the current definitions (uids are stable) and its
    auto tiles redrawn."""
    w = lv["pxWid"] // PX
    for li in lv["layerInstances"]:
        ld = next((l for l in D["layers"] if l["uid"] == li["layerDefUid"]), None)
        if ld and ld["__type"] == "IntGrid":
            li["autoLayerTiles"] = autotiles(ld, li["intGridCsv"], w)
            li["__tilesetDefUid"] = ld["tilesetDefUid"]


def main(argv):
    reexport = set(argv[argv.index("--reexport") + 1:]) if "--reexport" in argv else set()
    old = json.load(open(C.LDTK)) if os.path.exists(C.LDTK) else None
    uids = Uids(old)
    names = assets.build()
    D, E = defs(uids, names)
    proj = copy.deepcopy(TPL["project"])
    if old:
        proj.update({k: v for k, v in old.items() if k not in ("defs", "levels", "worlds", "toc")})
    else:
        proj["iid"] = iid()
    proj.update({"worldLayout": "Free", "worldGridWidth": PX * 8, "worldGridHeight": PX * 8, "defaultGridSize": PX,
                 "defaultEntityWidth": PX, "defaultEntityHeight": PX, "defaultLevelWidth": PX * 34, "defaultLevelHeight": PX * 32,
                 "bgColor": "#1A1E1A", "defaultLevelBgColor": "#2A2F2A", "externalLevels": False, "simplifiedExport": False,
                 "backupOnSave": True, "backupLimit": 10, "identifierStyle": "Free", "levelNamePattern": "map_%idx",
                 "tutorialDesc": "The game's maps (references/zones/world.ldtk). Paint Height and Ground, place Entities; "
                                 "saving re-imports (tools/ldtk/watch.py). See tools/ldtk/README.md.",
                 "imageExportMode": "None", "exportTiled": False, "customCommands": []})
    levels = []
    have = {lv["identifier"]: lv for lv in (old["levels"] if old else [])}
    for m, (set_, rel, centre) in C.MAPS.items():
        if m in have and m not in reexport:
            lv = have.pop(m)
            refresh_level(D, lv)
            levels.append(lv)
            continue
        have.pop(m, None)
        plan = json.load(open(C.plan_path(m)))
        levels.append(plan_to_level(D, uids, m, plan, set_, centre))
    for lv in have.values():  # (maps made in LDtk, not in the catalog yet)
        refresh_level(D, lv)
        levels.append(lv)
    proj["defs"] = D
    proj["levels"] = levels
    proj["worlds"] = []
    proj["toc"] = []
    proj["nextUid"] = uids.next
    json.dump(proj, open(C.LDTK, "w"), indent=1)
    print("world.ldtk: %d maps, %d definitions" % (len(levels), uids.next))


if __name__ == "__main__":
    main(sys.argv)
