"""MagicaVoxel .vox read / write: models, the scene graph (named transforms on layers) and the
palette - what the graybox needs, nothing more (no materials, no animation frames).

A Scene holds Objects: a name, a layer name, a translation and voxels {(x, y, z): index}
(index 1..255; MagicaVoxel's palette slot i is stored at RGBA entry i - 1). World position of a
voxel = translation + local - size // 2 (MagicaVoxel pivots a model on its middle).
"""
import struct


class Obj:
    def __init__(self, name="", layer="", voxels=None, t=(0, 0, 0)):
        self.name = name
        self.layer = layer
        self.voxels = voxels if voxels is not None else {}  # world (x, y, z) -> index
        self.t = t

    def world(self):
        return self.voxels


class Scene:
    def __init__(self):
        self.objects = []
        self.layers = []  # names, in order (id = position)
        self.palette = [(0, 0, 0, 255)] * 256  # slot 1..255 -> palette[i]; [0] unused

    def layer_id(self, name):
        if name not in self.layers:
            self.layers.append(name)
        return self.layers.index(name)


# --- writing ---------------------------------------------------------------------------------

def _str(s):
    b = s.encode("utf-8")
    return struct.pack("<i", len(b)) + b


def _dict(d):
    out = struct.pack("<i", len(d))
    for k, v in d.items():
        out += _str(k) + _str(str(v))
    return out


def _chunk(cid, content, children=b""):
    return cid.encode() + struct.pack("<ii", len(content), len(children)) + content + children


def write(scene, path):
    body = b""
    models = []  # (size, voxels local, translation)
    for o in scene.objects:
        if not o.voxels:
            continue
        xs = [p[0] for p in o.voxels]
        ys = [p[1] for p in o.voxels]
        zs = [p[2] for p in o.voxels]
        lo = (min(xs), min(ys), min(zs))
        size = (max(xs) - lo[0] + 1, max(ys) - lo[1] + 1, max(zs) - lo[2] + 1)
        if max(size) > 256:
            raise ValueError("object %r is %s voxels: MagicaVoxel models are at most 256 a side" % (o.name, size))
        # (the translation that puts local (0,0,0) at lo: t + 0 - size // 2 = lo)
        t = (lo[0] + size[0] // 2, lo[1] + size[1] // 2, lo[2] + size[2] // 2)
        local = {(p[0] - lo[0], p[1] - lo[1], p[2] - lo[2]): i for p, i in o.voxels.items()}
        models.append((o, size, local, t))
    for o, size, local, t in models:
        body += _chunk("SIZE", struct.pack("<iii", *size))
        xyzi = struct.pack("<i", len(local))
        for (x, y, z), i in sorted(local.items()):
            xyzi += struct.pack("<BBBB", x, y, z, i)
        body += _chunk("XYZI", xyzi)
    # scene graph: root transform 0 -> group 1 -> (transform, shape) per model
    n = len(models)
    body += _chunk("nTRN", struct.pack("<i", 0) + _dict({}) + struct.pack("<iiii", 1, -1, -1, 1) + _dict({}))
    kids = [2 + k * 2 for k in range(n)]
    body += _chunk("nGRP", struct.pack("<i", 1) + _dict({}) + struct.pack("<i", n) + b"".join(struct.pack("<i", c) for c in kids))
    for k, (o, size, local, t) in enumerate(models):
        tid = 2 + k * 2
        attrs = {"_name": o.name} if o.name else {}
        frame = {"_t": "%d %d %d" % t}
        body += _chunk("nTRN", struct.pack("<i", tid) + _dict(attrs) + struct.pack("<iiii", tid + 1, -1, scene.layer_id(o.layer), 1) + _dict(frame))
        body += _chunk("nSHP", struct.pack("<i", tid + 1) + _dict({}) + struct.pack("<ii", 1, k) + _dict({}))
    for lid, name in enumerate(scene.layers):
        body += _chunk("LAYR", struct.pack("<i", lid) + _dict({"_name": name}) + struct.pack("<i", -1))
    rgba = b""
    for i in range(1, 256):
        rgba += struct.pack("<BBBB", *scene.palette[i])
    rgba += struct.pack("<BBBB", 0, 0, 0, 255)
    body += _chunk("RGBA", rgba)
    with open(path, "wb") as f:
        f.write(b"VOX " + struct.pack("<i", 150) + _chunk("MAIN", b"", body))


# --- reading ---------------------------------------------------------------------------------

class _R:
    def __init__(self, b, at=0):
        self.b = b
        self.at = at

    def i32(self):
        v = struct.unpack_from("<i", self.b, self.at)[0]
        self.at += 4
        return v

    def s(self):
        n = self.i32()
        v = self.b[self.at:self.at + n].decode("utf-8", "replace")
        self.at += n
        return v

    def d(self):
        return {self.s(): self.s() for _ in range(self.i32())}


def read(path):
    b = open(path, "rb").read()
    if b[:4] != b"VOX ":
        raise ValueError("%s: not a .vox file" % path)
    at = 8
    assert b[at:at + 4] == b"MAIN"
    at += 12
    sizes, xyzis, nodes, layers = [], [], {}, {}
    palette = None
    while at < len(b):
        cid = b[at:at + 4].decode()
        n, m = struct.unpack_from("<ii", b, at + 4)
        c = b[at + 12:at + 12 + n]
        at += 12 + n + m
        r = _R(c)
        if cid == "SIZE":
            sizes.append(struct.unpack_from("<iii", c))
        elif cid == "XYZI":
            k = r.i32()
            xyzis.append([struct.unpack_from("<BBBB", c, 4 + j * 4) for j in range(k)])
        elif cid == "nTRN":
            nid = r.i32()
            attrs = r.d()
            child, _res, layer, frames = r.i32(), r.i32(), r.i32(), r.i32()
            fr = r.d() if frames > 0 else {}
            t = tuple(int(v) for v in fr.get("_t", "0 0 0").split())
            nodes[nid] = ("T", attrs, child, layer, t)
        elif cid == "nGRP":
            nid = r.i32()
            attrs = r.d()
            nodes[nid] = ("G", attrs, [r.i32() for _ in range(r.i32())])
        elif cid == "nSHP":
            nid = r.i32()
            attrs = r.d()
            k = r.i32()
            ms = []
            for _ in range(k):
                ms.append(r.i32())
                r.d()
            nodes[nid] = ("S", attrs, ms)
        elif cid == "LAYR":
            lid = r.i32()
            layers[lid] = r.d().get("_name", "layer%d" % lid)
        elif cid == "RGBA":
            palette = [(0, 0, 0, 0)] + [struct.unpack_from("<BBBB", c, j * 4) for j in range(255)]
    sc = Scene()
    sc.layers = [layers.get(i, "layer%d" % i) for i in range(max(layers) + 1)] if layers else []
    if palette:
        sc.palette = palette + [(0, 0, 0, 255)] * (256 - len(palette))

    def walk(nid, t_acc, layer, name):
        node = nodes.get(nid)
        if node is None:
            return
        if node[0] == "T":
            _, attrs, child, lay, t = node
            walk(child, (t_acc[0] + t[0], t_acc[1] + t[1], t_acc[2] + t[2]),
                 lay if lay >= 0 else layer, attrs.get("_name", "") or name)
        elif node[0] == "G":
            for c in node[2]:
                walk(c, t_acc, layer, name)
        elif node[0] == "S":
            for mi in node[2]:
                sx, sy, sz = sizes[mi]
                vox = {}
                for x, y, z, i in xyzis[mi]:
                    vox[(t_acc[0] + x - sx // 2, t_acc[1] + y - sy // 2, t_acc[2] + z - sz // 2)] = i
                lname = sc.layers[layer] if 0 <= layer < len(sc.layers) else ""
                sc.objects.append(Obj(name, lname, vox, t_acc))

    if nodes:
        walk(0, (0, 0, 0), -1, "")
    else:  # (an old file with no scene graph: each model at the origin)
        for mi, (sx, sy, sz) in enumerate(sizes):
            sc.objects.append(Obj("", "", {(x - sx // 2, y - sy // 2, z - sz // 2): i for x, y, z, i in xyzis[mi]}))
    return sc
