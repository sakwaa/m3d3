"""Top-down plan of a tactics-scale map (references/zones/market_tactics_*.json).
usage: plan_tactics.py layout.json out.png

Format: x east, z south, metres = tiles (1 m). 'size' [w, d] tiles, origin at the map's centre.
  ground: [{rect [x0,z0,x1,z1], y, look}]          drawn in order, later on top
  steps:  [{rect, from_y, to_y, dir n|s|e|w}]       stairs climbing towards dir, 0.5 m a step
  houses: [{rect, base_y, storeys, roof gable_ns|gable_ew|flat, door [x,z,dir], look}]
  walls:  [{rect, y0, h, look}]                     low walls, fences (look fence), town wall
  props:  [{kind, at [x,z] | rect, y}]              crate barrel stall well tree lamp cart bench sack bed
"""
import json, sys
from PIL import Image, ImageDraw, ImageFont

L = json.load(open(sys.argv[1]))
W_T, D_T = L["size"]
PPM = 34
M = 2  # margin tiles
X0, Z0 = -W_T / 2 - M, -D_T / 2 - M
W, H = int((W_T + 2 * M) * PPM), int((D_T + 2 * M) * PPM)
LEG = 330
img = Image.new("RGB", (W + LEG, H), (236, 233, 224))
d = ImageDraw.Draw(img)
try:
    F = ImageFont.truetype("/System/Library/Fonts/Supplemental/Arial.ttf", 14)
    FB = ImageFont.truetype("/System/Library/Fonts/Supplemental/Arial Bold.ttf", 18)
    FS = ImageFont.truetype("/System/Library/Fonts/Supplemental/Arial.ttf", 11)
except Exception:
    F = FB = FS = ImageFont.load_default()


def P(x, z):
    return ((x - X0) * PPM, (z - Z0) * PPM)


def R(r):
    return [P(r[0], r[1]), P(r[2], r[3])]


LOOK = {"cobble": (190, 182, 166), "flagstone": (204, 196, 176), "grass": (150, 182, 104), "dirt": (184, 156, 112),
        "stone": (150, 144, 134), "plank": (170, 132, 92), "sand": (222, 203, 150), "water": (92, 140, 196),
        # desert: deadsand = the deadly sand (touch = dust: a void-out), shiftsand = deadly and flowing,
        # hardpan / clay safe ground, rock sandstone tops
        "deadsand": (232, 196, 120), "shiftsand": (238, 178, 96), "hardpan": (196, 168, 128), "clay": (170, 120, 92),
        "rock": (176, 112, 92), "reeds": (120, 150, 90),
        # sunken bay: shallows = wadeable sea (plan y -0.5), channel = the deeper river run (y -1.0),
        # pavers = pale stone platforms, pool = fresh water under a fall
        "shallows": (96, 190, 200), "channel": (60, 140, 165), "pavers": (196, 194, 184), "pool": (110, 200, 215),
        # snow ruins: snow, bare grey rock, the meltwater channels (cold, bright), the frozen reservoir
        "snow": (210, 214, 222), "rockgrey": (128, 130, 138), "melt": (120, 210, 240), "ice": (170, 205, 225)}


BASE_Y = min(g["y"] for g in L["ground"])


def shade(c, y):
    k = 1.0 + 0.09 * y if BASE_Y > -1.5 and BASE_Y < 1.0 else 0.72 + 0.1 * (y - BASE_Y)
    return tuple(max(0, min(255, int(v * k))) for v in c)


d.rectangle([0, 0, W, H], fill=(120, 150, 90))
for g in L["ground"]:
    d.rectangle(R(g["rect"]), fill=shade(LOOK.get(g["look"], (200, 200, 200)), g["y"]))
    if g["y"] != 0 and g["rect"][3] - g["rect"][1] > 1:
        d.rectangle(R(g["rect"]), outline=(70, 60, 50), width=3)
d.rectangle([W, 0, W + LEG, H], fill=(236, 233, 224))  # (ground running on past the map stops at the legend)
# 1 m grid
for i in range(int(W_T + 2 * M) + 1):
    x = X0 + i
    d.line([P(x, Z0), P(x, Z0 + D_T + 2 * M)], fill=(0, 0, 0, 40), width=1)
for i in range(int(D_T + 2 * M) + 1):
    z = Z0 + i
    d.line([P(X0, z), P(X0 + W_T + 2 * M, z)], fill=(0, 0, 0, 40), width=1)
# map edge
d.rectangle(R([-W_T / 2, -D_T / 2, W_T / 2, D_T / 2]), outline=(40, 40, 40), width=2)
for s in L.get("steps", []):
    r = s["rect"]
    d.rectangle(R(r), fill=(176, 168, 150), outline=(80, 70, 60), width=2)
    n = max(int(round((s["to_y"] - s["from_y"]) / 0.5)), 1)
    for k in range(1, n):
        t = k / n
        if s["dir"] in "ns":
            z = r[3] - t * (r[3] - r[1]) if s["dir"] == "n" else r[1] + t * (r[3] - r[1])
            d.line([P(r[0], z), P(r[2], z)], fill=(80, 70, 60), width=1)
        else:
            x = r[2] - t * (r[2] - r[0]) if s["dir"] == "w" else r[0] + t * (r[2] - r[0])
            d.line([P(x, r[1]), P(x, r[3])], fill=(80, 70, 60), width=1)
    cx, cz = (r[0] + r[2]) / 2, (r[1] + r[3]) / 2
    d.text(P(cx - 0.35, cz - 0.3), {"n": "^", "s": "v", "e": ">", "w": "<"}[s["dir"]], fill=(40, 30, 20), font=FB)
for w in L.get("walls", []):
    col = {"fence": (120, 84, 50), "ruin": (150, 160, 150), "kerb": (170, 100, 80)}.get(w.get("look"), (110, 104, 96))
    d.rectangle(R(w["rect"]), fill=col)
ROOF = {"none": (120, 116, 110), "terrace": (226, 218, 194), "foundry": (100, 92, 88), "gable_ns": (178, 64, 44), "gable_ew": (178, 64, 44), "flat": (150, 120, 96), "adobe": (190, 150, 110), "dome": (205, 170, 120)}
for h in L.get("houses", []):
    r = h["rect"]
    d.rectangle(R(r), fill=ROOF.get(h.get("look") if h.get("look") in ROOF else h["roof"], (178, 64, 44)), outline=(60, 30, 24), width=3)
    if h["roof"] == "gable_ns":
        cx = (r[0] + r[2]) / 2
        d.line([P(cx, r[1]), P(cx, r[3])], fill=(110, 40, 30), width=3)
    elif h["roof"] == "gable_ew":
        cz = (r[1] + r[3]) / 2
        d.line([P(r[0], cz), P(r[2], cz)], fill=(110, 40, 30), width=3)
    lab = "%ds" % h["storeys"]
    d.text(P(r[0] + 0.15, r[1] + 0.1), lab, fill=(255, 240, 220), font=FS)
    if "door" in h:
        x, z, dr = h["door"]
        d.rectangle(R([x - 0.4, z - 0.4, x + 0.4, z + 0.4]), fill=(70, 40, 20))
import math
FEAT = {"amphitheatre": (170, 160, 150), "fountain": (120, 170, 220), "bridge": (190, 180, 160), "jetty": (170, 130, 90),
        "boat": (140, 100, 60), "belltower": (130, 125, 120), "waterwheel": (120, 90, 60), "kiln": (190, 90, 60),
        "gateway": (60, 130, 70), "hedge": (70, 110, 60),
        "tent": (214, 196, 160), "campfire": (230, 110, 40), "arch": (190, 165, 140), "column": (190, 165, 140),
        "spire": (160, 96, 80), "skiff": (150, 110, 70), "spring": (110, 170, 200), "sign": (120, 80, 50),
        "temple_gate": (200, 170, 120), "no_climb": (255, 140, 30), "ladder": (150, 110, 70), "rock_arch": (176, 112, 92),
        "pillar": (176, 186, 178), "lintel": (176, 186, 178), "pavilion": (220, 212, 188), "fall": (140, 210, 230),
        "shrine": (80, 110, 160), "statue_head": (110, 150, 120), "mist": None,
        "aqueduct": (180, 176, 168), "arches": (170, 166, 158), "sluice_ruin": (120, 116, 110), "channel_head": (150, 190, 210),
        "sluice": (90, 80, 76), "capstan": (130, 90, 60),
        "slipway": (150, 140, 125), "hull": (120, 70, 50), "wreck": (140, 80, 55), "gantry": (90, 90, 96),
        "chimney": (80, 70, 66), "crane": (200, 140, 40), "barge": (95, 95, 100)}
for f in L.get("features", []):
    k = f["kind"]
    col = FEAT.get(k, (200, 0, 200))
    if k in ("forest", "mist"):
        continue
    if k == "amphitheatre":
        cx, cz = f["at"]
        rs = f["radii"]
        for i in range(len(rs) - 1):
            r1 = rs[i + 1]
            shade_c = tuple(max(0, c - 18 * i) for c in col)
            d.pieslice([P(cx - r1, cz - r1), P(cx + r1, cz + r1)], -90, 90, fill=shade_c, outline=(70, 60, 50))
        r0 = rs[0]
        d.pieslice([P(cx - r0, cz - r0), P(cx + r0, cz + r0)], -90, 90, fill=(184, 156, 112))
        d.rectangle(R([cx - 2.2, cz - 1.9, cx + 1.0, cz + 1.9]), fill=(170, 130, 90), outline=(70, 50, 30), width=2)
        d.rectangle(R([cx - 2.6, cz - 2.4, cx - 2.2, cz + 2.4]), fill=(110, 104, 96))
        d.text(P(cx - 1.9, cz - 0.3), "stage", fill=(30, 20, 10), font=FS)
        continue
    if k == "no_climb":
        r = f["rect"]
        d.rectangle(R(r), outline=col, width=3)
        d.text(P(r[0] + 0.1, r[1] + 0.05), "no climb", fill=(200, 90, 0), font=FS)
        continue
    if "rect" in f:
        r = f["rect"]
        d.rectangle(R(r), fill=col, outline=(40, 30, 20), width=2)
        d.text(P(r[0] + 0.1, r[1] + 0.05), k, fill=(20, 20, 20), font=FS)
        continue
    cx, cz = f["at"]
    rr = {"pavilion": f.get("r", 3.0), "statue_head": f.get("r", 2.0), "shrine": 1.0, "pillar": 0.45, "fountain": 1.3, "belltower": 1.5, "kiln": f.get("r", 1.3), "waterwheel": f.get("r", 1.4), "boat": 0.6, "gateway": 0.4}.get(k, 0.6)
    if k == "belltower":
        d.rectangle(R([cx - 1.5, cz - 1.5, cx + 1.5, cz + 1.5]), fill=col, outline=(40, 30, 20), width=3)
    elif k == "waterwheel":
        d.rectangle(R([cx - rr, cz - 0.35, cx + rr, cz + 0.35]), fill=col, outline=(40, 30, 20), width=2)
    elif k in ("boat", "barge"):
        d.ellipse(R([cx - 0.5, cz - 1.5, cx + 0.5, cz + 1.5]) if f.get("dir", "ns") == "ns" else R([cx - 1.5, cz - 0.5, cx + 1.5, cz + 0.5]), fill=col, outline=(40, 30, 20), width=2)
    elif k == "gateway":
        ns = f["dir"] in "ns"
        for sd in (-1.9, 1.9):
            px, pz = (cx + sd, cz) if ns else (cx, cz + sd)
            d.rectangle(R([px - 0.25, pz - 0.25, px + 0.25, pz + 0.25]), fill=col, outline=(20, 40, 20))
        d.line([P(cx - 2.3, cz), P(cx + 2.3, cz)] if ns else [P(cx, cz - 2.3), P(cx, cz + 2.3)], fill=col, width=4)
    else:
        d.ellipse([P(cx - rr, cz - rr), P(cx + rr, cz + rr)], fill=col, outline=(40, 30, 20), width=2)
    d.text(P(cx + rr + 0.1, cz - 0.3), k, fill=(20, 20, 20), font=FS)
PROP = {"crate": ((160, 110, 60), "C"), "barrel": ((120, 80, 50), "B"), "stall": ((220, 200, 120), "S"), "well": ((90, 120, 170), "W"),
        "tree": ((70, 120, 60), "T"), "lamp": ((240, 210, 90), "L"), "cart": ((150, 100, 60), "K"), "bench": ((140, 100, 70), "b"),
        "sack": ((210, 190, 140), "s"), "bed": ((110, 150, 70), "o"), "pot": ((200, 120, 80), "p"),
        "postbox": ((200, 40, 30), "P"), "line": ((230, 230, 230), "~"), "rack": ((170, 130, 90), "R"),
        "palm": ((90, 130, 60), "Y"), "deadtree": ((100, 75, 60), "x"), "cactus": ((110, 140, 80), "c"), "agave": ((130, 150, 100), "a"),
        "boulder": ((150, 110, 95), "o"), "bones": ((235, 228, 210), "%"), "jar": ((190, 110, 80), "j"),
        "lantern": ((240, 200, 120), "l"), "willow": ((80, 125, 80), "w"), "stepstone": ((200, 198, 188), "="),
        "lily": ((150, 190, 90), "*"), "chest": ((170, 120, 50), "$"),
        "anchor": ((70, 70, 76), "A"), "chain": ((110, 100, 96), "8"), "plates": ((130, 120, 116), "#"), "anvil": ((50, 50, 56), "n"),
        "pine": ((60, 100, 80), "^"), "crystal": ((150, 200, 240), "<>"), "stone": ((140, 140, 146), "|")}
for p in L.get("props", []):
    col, ch = PROP.get(p["kind"], ((200, 0, 200), "?"))
    if p["kind"] == "line":
        r = p["rect"]
        d.line([P(r[0], r[1]), P(r[2], r[3])], fill=(90, 70, 60), width=3)
        continue
    if "rect" in p:
        d.rectangle(R(p["rect"]), fill=col, outline=(40, 30, 20), width=2)
        cx, cz = (p["rect"][0] + p["rect"][2]) / 2, (p["rect"][1] + p["rect"][3]) / 2
    else:
        cx, cz = p["at"]
        rr = 0.42 if p["kind"] in ("tree", "well", "bed", "boulder", "stepstone") else 0.32
        if p["kind"] in ("tree", "palm", "willow", "pine", "crystal"):
            rr = 0.9
        d.ellipse([P(cx - rr, cz - rr), P(cx + rr, cz + rr)], fill=col, outline=(40, 30, 20), width=2)
    d.text(P(cx - 0.18, cz - 0.3), ch, fill=(20, 20, 20), font=F)
for e in L.get("exits", []):
    x, z = e["at"]
    d.polygon([P(x - 0.6, z - 0.6), P(x + 0.6, z - 0.6), P(x + 0.6, z + 0.6), P(x - 0.6, z + 0.6)], fill=(230, 60, 60))
    d.text(P(x + 0.7, z - 0.35), e["to"], fill=(150, 20, 20), font=F)
sx, sz = L["spawn"]
d.ellipse([P(sx - 0.45, sz - 0.45), P(sx + 0.45, sz + 0.45)], fill=(255, 255, 255), outline=(0, 0, 0), width=2)
# legend
lx = W + 14
d.text((lx, 12), L["title"], fill=(20, 20, 20), font=FB)
y = 40
for line in L["notes"]:
    words, cur = line.split(), ""
    for wd in words:
        if d.textlength(cur + " " + wd, font=FS) > LEG - 24:
            d.text((lx, y), cur.strip(), fill=(40, 40, 40), font=FS)
            y += 15
            cur = ""
        cur += " " + wd
    d.text((lx, y), cur.strip(), fill=(40, 40, 40), font=FS)
    y += 21
y += 6
for k, (col, ch) in PROP.items():
    d.rectangle([lx, y, lx + 16, y + 16], fill=col, outline=(40, 30, 20))
    d.text((lx + 22, y), "%s  %s" % (ch, k), fill=(30, 30, 30), font=FS)
    y += 20
d.text((lx, y + 6), "1 square = 1 m tile; brighter ground = higher (0.5 m steps); ^>v< stairs climb that way; 1s/2s storeys; white dot spawn; red exits", fill=(30, 30, 30), font=FS)
img.save(sys.argv[2])
print("saved", sys.argv[2], img.size)
