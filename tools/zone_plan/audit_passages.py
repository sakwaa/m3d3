#!/usr/bin/env python3
"""Checks every tactics zone scene's passages face out of their map, across the edge each sits on
(a passage turned along its edge never fires: the mill, 2026-12-04). Run after rebuilding zones:
    python3 tools/zone_plan/audit_passages.py
"""
# Every zone scene's passages: does each face out of its map, across the edge it sits on?
import re, json, glob
import os
R = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))) + "/"
plans = {}
for f in glob.glob(R+"references/zones/market_tactics_*.json")+glob.glob(R+"references/zones/*/*.json"):
    try: d = json.load(open(f))
    except Exception: continue
    if "size" in d and "exits" in d: plans[f] = d
bad = 0; total = 0
for scene in sorted(glob.glob(R+"zones/*_tactics/*.tscn")):
    t = open(scene).read()
    name = scene.split("/")[-1][:-5]
    plan = next((d for f,d in plans.items() if f.endswith("_"+name+".json")), None)
    if not plan: continue
    hx, hz = plan["size"][0]/2, plan["size"][1]/2
    for m in re.finditer(r'\[node name="(To\w+)" type="Node3D" parent="\."\]\ntransform = Transform3D\(([^)]*)\)', t):
        v = [float(x) for x in m.group(2).split(",")]
        bz = (v[2], v[5], v[8]); c = (v[9], v[11])
        out = (-bz[0], -bz[2])
        # (world = plan turned: x -> -x, z -> -z; edges the same size)
        onx = abs(abs(c[0]) - hx) < 0.7
        onz = abs(abs(c[1]) - hz) < 0.7
        want = (1 if c[0] > 0 else -1, 0) if onx and not onz else (0, 1 if c[1] > 0 else -1)
        ok = round(out[0]) == want[0] and round(out[1]) == want[1]
        total += 1
        if not ok:
            bad += 1
            print("BAD %s %s at %s out %s want %s" % (name, m.group(1), c, out, want))
print("passages %d, wrong %d" % (total, bad))
