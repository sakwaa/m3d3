# Copies converted images (convert_textures.py output, named <name>__<folder>.png) into the
# pixel library, game/pixel/textures/<folder>/<name>.png (PixelSurface.image ids).
# usage: install_library.py converted_dir
import sys, os, shutil
src = sys.argv[1]
dst = os.path.join(os.path.dirname(__file__), '..', '..', 'game', 'pixel', 'textures')
n = 0
for f in sorted(os.listdir(src)):
    if not f.endswith('.png') or '__' not in f:
        continue
    name, folder = f[:-4].rsplit('__', 1)
    os.makedirs(os.path.join(dst, folder), exist_ok=True)
    shutil.copyfile(os.path.join(src, f), os.path.join(dst, folder, name + '.png'))
    n += 1
print(n, 'images ->', os.path.normpath(dst))
