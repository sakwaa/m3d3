"""Top-down plan of a tiered zone layout JSON (references/zones/*.json, 'tiers' format).
usage: plan_tiers.py layout.json out.png"""
import json, sys, math
from PIL import Image, ImageDraw, ImageFont

L = json.load(open(sys.argv[1]))
PPM = 26  # pixels per metre
X0, X1, Z0, Z1 = -21, 21, -17, 19
W, H = int((X1 - X0) * PPM), int((Z1 - Z0) * PPM)
LEG = 360
img = Image.new("RGB", (W + LEG, H), (236, 233, 224))
d = ImageDraw.Draw(img)
try:
    F = ImageFont.truetype("/System/Library/Fonts/Supplemental/Arial.ttf", 15)
    FB = ImageFont.truetype("/System/Library/Fonts/Supplemental/Arial Bold.ttf", 17)
    FS = ImageFont.truetype("/System/Library/Fonts/Supplemental/Arial.ttf", 12)
except Exception:
    F = FB = FS = ImageFont.load_default()


def P(x, z):
    return ((x - X0) * PPM, (z - Z0) * PPM)


def poly(pts, **k):
    d.polygon([P(*p) for p in pts], **k)


def rect(r, **k):
    d.rectangle([P(r[0], r[1]), P(r[2], r[3])], **k)


TIER = {0: (222, 203, 150), 1: (176, 196, 120), 2: (150, 182, 104), 4: (172, 166, 150), 6: (138, 132, 122)}
# sea + grid
d.rectangle([0, 0, W, H], fill=(92, 140, 196))
for x in range(X0, X1 + 1):
    d.line([P(x, Z0), P(x, Z1)], fill=(104, 152, 206), width=1)
for z in range(Z0, Z1 + 1):
    d.line([P(X0, z), P(X1, z)], fill=(104, 152, 206), width=1)
cliff = (60, 48, 40)
for t in L["tiers"]:
    poly(t["poly"], fill=TIER.get(t["y"], (200, 200, 200)), outline=cliff, width=4 if t["y"] > 0 else 2)
    xs = [p[0] for p in t["poly"]]
    zs = [p[1] for p in t["poly"]]
# 1 m grid over land
for t in L["tiers"]:
    pass
for h in L.get("hidden", []):
    pts = h["poly"] if "poly" in h else [[h["rect"][0], h["rect"][1]], [h["rect"][2], h["rect"][1]], [h["rect"][2], h["rect"][3]], [h["rect"][0], h["rect"][3]]]
    poly(pts, fill=(200, 186, 140))
    for i in range(len(pts)):
        a, b = P(*pts[i]), P(*pts[(i + 1) % len(pts)])
        n = int(math.dist(a, b) / 10)
        for k in range(0, n, 2):
            d.line([(a[0] + (b[0] - a[0]) * k / n, a[1] + (b[1] - a[1]) * k / n), (a[0] + (b[0] - a[0]) * (k + 1) / n, a[1] + (b[1] - a[1]) * (k + 1) / n)], fill=(200, 40, 40), width=3)
for w in L.get("water", []):
    rect(w["rect"], fill=(92, 140, 196), outline=(50, 90, 150), width=2)
# cellar + tunnel (under the terrace: dashed)
c = L["cellar"]
r = c["room"]
for (a, b) in [((r[0], r[1]), (r[2], r[1])), ((r[2], r[1]), (r[2], r[3])), ((r[2], r[3]), (r[0], r[3])), ((r[0], r[3]), (r[0], r[1]))]:
    pa, pb = P(*a), P(*b)
    n = int(math.dist(pa, pb) / 8)
    for k in range(0, n, 2):
        d.line([(pa[0] + (pb[0] - pa[0]) * k / n, pa[1] + (pb[1] - pa[1]) * k / n), (pa[0] + (pb[0] - pa[0]) * (k + 1) / n, pa[1] + (pb[1] - pa[1]) * (k + 1) / n)], fill=(80, 60, 120), width=3)
t0, t1 = c["tunnel"]
tw = c["tunnel_width"] / 2
pa, pb = P(t0[0], t0[1] - tw), P(t1[0], t1[1] - tw)
pc, pd = P(t0[0], t0[1] + tw), P(t1[0], t1[1] + tw)
for (u, v) in [(pa, pb), (pc, pd)]:
    n = int(math.dist(u, v) / 8)
    for k in range(0, n, 2):
        d.line([(u[0] + (v[0] - u[0]) * k / n, u[1] + (v[1] - u[1]) * k / n), (u[0] + (v[0] - u[0]) * (k + 1) / n, u[1] + (v[1] - u[1]) * (k + 1) / n)], fill=(80, 60, 120), width=3)
# walls
for k, v in L["walls"].items():
    if isinstance(v, list):
        d.line([P(*p) for p in v], fill=(70, 66, 62), width=int(L["walls"]["thickness"] * PPM))
a = L["walls"]["arch_east"]
rect([a["at"][0] - 0.3, a["at"][1] - a["width"] / 2, a["at"][0] + 0.3, a["at"][1] + a["width"] / 2], fill=(172, 166, 150))
# connectors
for cn in L["connectors"]:
    k = cn["kind"]
    if k in ("stairs", "ramp_channel"):
        rr = cn["rect"]
        rect(rr, fill=(196, 184, 160) if k == "stairs" else (186, 176, 150), outline=cliff, width=2)
        dx, dz = cn["rise_dir"]
        if k == "stairs":
            n = 8
            for i in range(1, n):
                if dz:
                    z = rr[1] + (rr[3] - rr[1]) * i / n
                    d.line([P(rr[0], z), P(rr[2], z)], fill=cliff, width=1)
                else:
                    x = rr[0] + (rr[2] - rr[0]) * i / n
                    d.line([P(x, rr[1]), P(x, rr[3])], fill=cliff, width=1)
        cx, cz = (rr[0] + rr[2]) / 2, (rr[1] + rr[3]) / 2
        L2 = (abs(rr[2] - rr[0]) if dx else abs(rr[3] - rr[1])) * 0.35
        s, e = P(cx - dx * L2, cz - dz * L2), P(cx + dx * L2, cz + dz * L2)
        d.line([s, e], fill=(30, 30, 30), width=3)
        ang = math.atan2(e[1] - s[1], e[0] - s[0])
        d.polygon([e, (e[0] - 12 * math.cos(ang - 0.45), e[1] - 12 * math.sin(ang - 0.45)), (e[0] - 12 * math.cos(ang + 0.45), e[1] - 12 * math.sin(ang + 0.45))], fill=(30, 30, 30))
    elif k == "ladder":
        x, z = cn["at"]
        rect([x - 0.4, z - 0.15, x + 0.4, z + 0.25], fill=(150, 100, 50), outline=(80, 50, 20))
        for i in range(3):
            xx = x - 0.4 + 0.8 * (i + 0.5) / 3
            d.line([P(xx, z - 0.15), P(xx, z + 0.25)], fill=(80, 50, 20), width=2)
    elif k == "ladder_shaft":
        rr = cn["rect"]
        rect(rr, fill=(25, 22, 20), outline=(10, 10, 10), width=2)
        rect([rr[0] + 0.6, rr[1] + 0.05, rr[2] - 0.6, rr[1] + 0.5], fill=(150, 100, 50))
    elif k == "drop":
        x, z = cn["at"]
        s, e = P(x, z + 2), P(x, z - 1)
        for i in range(0, 6, 2):
            d.line([(s[0], s[1] + (e[1] - s[1]) * i / 6), (s[0], s[1] + (e[1] - s[1]) * (i + 1) / 6)], fill=(200, 40, 40), width=3)
        d.polygon([e, (e[0] - 7, e[1] + 12), (e[0] + 7, e[1] + 12)], fill=(200, 40, 40))
    elif k == "step":
        rect(cn["rect"], fill=(200, 186, 140), outline=cliff, width=2)
    lab = cn["id"]
    if "rect" in cn:
        lx, lz = cn["rect"][2] + 0.2, cn["rect"][1]
    else:
        lx, lz = cn["at"][0] + 0.5, cn["at"][1]
    d.text(P(lx, lz), lab, fill=(20, 20, 20), font=FB)
# route
rt = L.get("route", [])
for i in range(len(rt) - 1):
    a, b = P(*rt[i]), P(*rt[i + 1])
    n = max(int(math.dist(a, b) / 6), 1)
    for k in range(0, n, 3):
        d.ellipse([a[0] + (b[0] - a[0]) * k / n - 2, a[1] + (b[1] - a[1]) * k / n - 2, a[0] + (b[0] - a[0]) * k / n + 2, a[1] + (b[1] - a[1]) * k / n + 2], fill=(255, 255, 255))
# props
for p in L["props"]:
    x, z = p["at"]
    cx, cy = P(x, z)
    k = p["kind"]
    if k == "spawn":
        d.ellipse([cx - 9, cy - 9, cx + 9, cy + 9], fill=(255, 255, 255), outline=(0, 0, 0), width=3)
        d.text((cx + 11, cy - 8), "start", fill=(0, 0, 0), font=F)
    elif k == "spires":
        for (ox, oy) in [(-14, 8), (0, -6), (14, 8), (-6, 18), (8, 20)]:
            d.polygon([(cx + ox, cy + oy - 18), (cx + ox - 8, cy + oy + 6), (cx + ox + 8, cy + oy + 6)], fill=(70, 96, 70), outline=(30, 50, 30))
    elif k == "boulder":
        d.ellipse([cx - 16, cy - 12, cx + 16, cy + 12], fill=(128, 124, 134), outline=(60, 58, 64), width=2)
    elif k == "chest":
        d.rectangle([cx - 10, cy - 7, cx + 10, cy + 7], fill=(214, 168, 60), outline=(90, 60, 10), width=2)
    elif k == "push_block":
        d.rectangle([cx - 13, cy - 13, cx + 13, cy + 13], fill=(150, 140, 128), outline=(40, 40, 40), width=3)
        d.text((cx - 5, cy - 9), "P", fill=(0, 0, 0), font=FB)
    elif k == "stepping_block":
        d.rectangle([cx - 10, cy - 10, cx + 10, cy + 10], fill=(160, 152, 140), outline=(60, 60, 60), width=2)
    elif k == "barrels":
        for ox in (-9, 9):
            d.ellipse([cx + ox - 8, cy - 8, cx + ox + 8, cy + 8], fill=(160, 96, 54), outline=(80, 44, 20), width=2)
# tier labels
for t in L["tiers"]:
    xs = [p[0] for p in t["poly"]]
    zs = [p[1] for p in t["poly"]]
    tx = {"T0": (-3, 15), "T1": (-6, 7.5), "T2": (6, -11), "T3": (-11.5, -11.5)}.get(t["id"], (sum(xs) / len(xs), sum(zs) / len(zs)))
    d.text(P(*tx), "%s %s  y=%g" % (t["id"], t["name"], t["y"]), fill=(20, 20, 20), font=FB)
d.text(P(-5.5, -7.8), "C1 cellar y=0 (below)", fill=(80, 60, 120), font=F)
d.text(P(-12.8, -4.9), "tunnel", fill=(80, 60, 120), font=FS)
d.text(P(-17.6, 1.5), "H1 hidden\nledge y=1", fill=(200, 40, 40), font=F)
d.text(P(5.2, -0.8), "W1 pond", fill=(255, 255, 255), font=F)
d.text(P(-10, -2.9), "courtyard (walled N + W)", fill=(40, 40, 40), font=F)
# camera views
for yaw in L["camera"]["yaws"]:
    a = math.radians(yaw)
    cx, cy = W - 70, H - 70
    # (yaw: direction the camera looks from; drawn as an arrow toward the centre)
    vx, vy = -math.sin(a), math.cos(a)
    s = (cx - vx * 50, cy - vy * 50)
    e = (cx - vx * 18, cy - vy * 18)
    col = (0, 0, 0) if yaw == L["camera"]["default"] else (110, 110, 110)
    d.line([s, e], fill=col, width=4 if yaw == L["camera"]["default"] else 2)
    ang = math.atan2(e[1] - s[1], e[0] - s[0])
    d.polygon([e, (e[0] - 10 * math.cos(ang - 0.5), e[1] - 10 * math.sin(ang - 0.5)), (e[0] - 10 * math.cos(ang + 0.5), e[1] - 10 * math.sin(ang + 0.5))], fill=col)
d.text((W - 125, H - 140), "camera views\n(bold = default)", fill=(255, 255, 255), font=FS)
# north arrow + scale
d.text((W - 40, 12), "N", fill=(255, 255, 255), font=FB)
d.line([(W - 34, 34), (W - 34, 70)], fill=(255, 255, 255), width=3)
d.line([P(-20, 18), P(-15, 18)], fill=(255, 255, 255), width=4)
d.text(P(-20, 17), "5 m", fill=(255, 255, 255), font=F)
# legend
lx = W + 16
y = 16
d.text((lx, y), L["name"], fill=(0, 0, 0), font=FB)
y += 30
for yv, nm in [(0, "T0 shore y 0"), (2, "T1 meadow y 2"), (4, "T2 ruin terrace y 4"), (6, "T3 lookout y 6")]:
    d.rectangle([lx, y, lx + 26, y + 18], fill=TIER[yv], outline=cliff, width=2)
    d.text((lx + 34, y), nm, fill=(0, 0, 0), font=F)
    y += 26
y += 8
items = [("S1", "stairs cut into the cliff (arrow = up)"), ("R1", "sunken ramp channel (arrow = up)"), ("L1", "ladder up the lookout face"),
         ("L2", "ladder shaft: hole in the floor,\n      4 m down to the cellar"), ("D1", "one-way drop home (red)"),
         ("S2", "1 m step onto the hidden ledge"), ("P", "push block: shuts the cellar tunnel;\n      pushed out from inside = shortcut"),
         ("- -", "red dashes: hidden ledge + alcove"), ("- -", "purple dashes: cellar + tunnel under\n      the terrace"),
         ("...", "white dots: main route")]
for a, b in items:
    d.text((lx, y), a, fill=(0, 0, 0), font=FB)
    d.text((lx + 40, y), b, fill=(0, 0, 0), font=F)
    y += 22 + 18 * b.count("\n")
y += 10
d.text((lx, y), "Loop: start -> S1 -> meadow -> R1 ->\nterrace -> L2 shaft or L1 lookout ->\nD1 drop / cellar push block -> west\nshore -> S2 -> hidden ledge.", fill=(40, 40, 40), font=F)
img.save(sys.argv[2])
print(img.size)
