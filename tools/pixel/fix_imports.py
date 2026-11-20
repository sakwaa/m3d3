#!/usr/bin/env python3
"""Pixel images keep their exact texels: every .png.import under the given folders set to
lossless, no mipmaps, and 3D detection off (Godot's "detect 3D" otherwise turns a texture used
on a 3D surface into VRAM-compressed with mipmaps - shifting the palette's colours and smearing
the texels). Prints the files it changed.
  python3 tools/pixel/fix_imports.py game/pixel zones"""
import sys, os, re

WANT = {"compress/mode": "0", "mipmaps/generate": "false", "detect_3d/compress_to": "0"}

def fix(path):
    s = open(path).read()
    t = s
    for k, v in WANT.items():
        t = re.sub(r"^%s=.*$" % re.escape(k), "%s=%s" % (k, v), t, flags=re.M)
    # (the compressed output listed - Godot rewrites these on reimport; drop the stale ones)
    t = t.replace('"vram_texture": true', '"vram_texture": false')
    t = re.sub(r'^path\.s3tc=("res://[^"]*?)\.s3tc\.ctex"$', r'path=\1.ctex"', t, flags=re.M)
    t = re.sub(r'^"imported_formats": \[[^\]]*\],\n', '', t, flags=re.M)
    t = re.sub(r'(dest_files=\["res://[^"]*?)\.s3tc\.ctex"\]', r'\1.ctex"]', t)
    if t != s:
        open(path, "w").write(t)
        return True
    return False

n = 0
for root in sys.argv[1:] or ["game/pixel"]:
    for d, _, files in os.walk(root):
        for f in files:
            if f.endswith(".png.import") and (root != "zones" or "palette" in f):
                if fix(os.path.join(d, f)):
                    n += 1
                    print(os.path.join(d, f))
print("changed", n)
