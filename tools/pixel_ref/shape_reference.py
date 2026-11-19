"""Pixel-art reference for tests/pixel/shapes_bench: the bench's shapes ray-marched from the
bench's exact orthographic camera at the pixel-art resolution, shaded by the pixel-art rules
gathered from tutorials (light from the top left of the screen; flat faces one tone per
plane; curved forms with a sharp terminator, core shadow, reflected light, highlight spot;
light edge on lit convex corners; selective outline round every object), then compared
pixel by pixel with a bench render.

Classes (darkest to lightest): 0 OUTLINE, 1 SHADOW (shadow side, core, reflected), 2 MID,
3 LIGHT, 4 HIGHLIGHT (highlight spot, lit edge). The render is compared per object: each of
its pixels is put in the class whose mean (in that object, in the render) is nearest; the
agreement is the share of pixels in the reference's class, and the class means must keep the
reference's order (a lit underside shows as SHADOW brighter than MID).

Run: tools/anim_ref/.venv-pose/bin/python -I tools/pixel_ref/shape_reference.py BENCH.png OUT_DIR
"""
import math
import os
import sys

import numpy as np
from PIL import Image, ImageDraw

W_WIN, H_WIN = 1280, 960
ORTHO = 12.0  # (Camera3D.size: vertical extent, metres)
LIGHT_VIEW = np.array([-0.55, 0.65, 0.5])  # (to the light, view space: top left, towards us)
LIGHT_VIEW = LIGHT_VIEW / np.linalg.norm(LIGHT_VIEW)


def rot_y(a):
	c, s = math.cos(a), math.sin(a)
	return np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]])


def rot_x(a):
	c, s = math.cos(a), math.sin(a)
	return np.array([[1, 0, 0], [0, c, -s], [0, s, c]])


# The bench camera: Basis.from_euler(-35 deg, PI, 0) (YXZ), at (0.5, 1, 1) + z * 40.
CAM_YAW = math.radians(float(os.environ.get("YAW", "180")))
CAM_B = rot_y(CAM_YAW) @ rot_x(math.radians(-35.0))
CAM_POS = np.array([0.5, 1.0, 1.0]) + CAM_B[:, 2] * 40.0

# Shapes: (name, sdf(local p) -> d, centre, yaw, curved?)


def sd_box(p, b):
	q = np.abs(p) - b
	return np.linalg.norm(np.maximum(q, 0.0), axis=-1) + np.minimum(np.max(q, axis=-1), 0.0)


def sd_sphere(p, r):
	return np.linalg.norm(p, axis=-1) - r


def sd_cyl(p, r, h):
	d = np.stack([np.linalg.norm(p[..., [0, 2]], axis=-1) - r, np.abs(p[..., 1]) - h], -1)
	return np.minimum(np.max(d, -1), 0.0) + np.linalg.norm(np.maximum(d, 0.0), axis=-1)


def sd_cone(p, r, h):
	# (a cone tip up, base radius r at y = -h, tip at y = +h: planes approximation, conservative)
	q = np.linalg.norm(p[..., [0, 2]], axis=-1)
	k = 2.0 * h / r
	side = (q * k + (p[..., 1] - h)) / math.sqrt(1.0 + k * k)
	base = -h - p[..., 1]
	return np.maximum(side, base)


def sd_pyramid(p, r, h):
	# Godot CylinderMesh with 4 radial segments: corners at angles i * 90 deg -> (0, r), (r, 0)...
	# in x, z; tip at +h, base at -h. Side planes through the tip and each base edge.
	corners = [np.array([math.sin(a) * r, -h, math.cos(a) * r]) for a in [i * math.pi / 2 for i in range(4)]]
	tip = np.array([0.0, h, 0.0])
	ds = [-h - p[..., 1]]
	for i in range(4):
		a, b = corners[i], corners[(i + 1) % 4]
		n = np.cross(b - a, tip - a)
		if np.dot(n, -(a + b + tip) / 3.0) > 0:
			n = -n
		n = n / np.linalg.norm(n)
		ds.append((p - a) @ n)
	return np.max(np.stack(ds, -1), -1)


def sd_torus(p, R, r):
	q = np.stack([np.linalg.norm(p[..., [0, 2]], axis=-1) - R, p[..., 1]], -1)
	return np.linalg.norm(q, axis=-1) - r


SHAPES = [
	("box", lambda p: sd_box(p, np.array([1.0, 1.0, 1.0])), np.array([-5.0, 1.0, -1.0]), 0.6, False, (0.72, 0.42, 0.3)),
	("sphere", lambda p: sd_sphere(p, 1.2), np.array([-1.5, 1.2, -1.0]), 0.0, True, (0.35, 0.5, 0.8)),
	("cylinder", lambda p: sd_cyl(p, 0.9, 1.2), np.array([2.0, 1.2, -1.0]), 0.0, True, (0.85, 0.72, 0.3)),
	("pyramid", lambda p: sd_pyramid(p, 1.5, 1.1), np.array([5.5, 1.1, -1.0]), math.pi * 0.25 + 0.3, False, (0.8, 0.75, 0.62)),
	("cone", lambda p: sd_cone(p, 1.0, 1.1), np.array([-4.0, 1.1, 3.0]), 0.0, True, (0.55, 0.4, 0.65)),
	("torus", lambda p: sd_torus(p, 0.85, 0.35), np.array([0.0, 0.36, 3.0]), 0.0, True, (0.75, 0.3, 0.35)),
] + [
	("step%d" % k, (lambda kk: lambda p: sd_box(p, np.array([(3.0 - kk * 0.8) / 2, 0.3, (2.0 - kk * 0.5) / 2])))(k),
		np.array([4.0, 0.3 + k * 0.6, 3.0]), 0.0, False, (0.6, 0.6, 0.6))
	for k in range(3)
]
GROUND = len(SHAPES)  # (id of the ground; -1 = sky)


def scene(p):
	"""Distances (N, shapes + ground) at world points p (N, 3)."""
	ds = []
	for _, f, c, yaw, _, _ in SHAPES:
		local = (p - c) @ rot_y(yaw)  # (world -> local: R^T (p - c), row vectors)
		ds.append(f(local))
	ds.append(p[:, 1])  # ground plane y = 0
	return np.stack(ds, -1)


def render(block, w_win, h_win):
	wa, ha = w_win // block, h_win // block
	half_h = ORTHO * 0.5
	half_w = half_h * w_win / h_win
	ii, jj = np.meshgrid(np.arange(wa), np.arange(ha))
	xn = (ii + 0.5) / wa * 2.0 - 1.0
	yn = 1.0 - (jj + 0.5) / ha * 2.0
	origin = CAM_POS + np.stack([xn * half_w, yn * half_h], -1) @ CAM_B[:, :2].T
	d = -CAM_B[:, 2]
	o = origin.reshape(-1, 3)
	t = np.zeros(len(o))
	ids = np.full(len(o), -1)
	alive = np.ones(len(o), bool)
	for _ in range(160):
		p = o[alive] + t[alive, None] * d
		s = scene(p)
		m = s.min(-1)
		hit = m < 1e-3
		idx = np.nonzero(alive)[0]
		ids[idx[hit]] = s[hit].argmin(-1)
		t[idx] += np.where(hit, 0.0, np.maximum(m, 1e-3))
		alive[idx[hit]] = False
		alive &= t < 120.0
		if not alive.any():
			break
	pos = o + t[:, None] * d
	# normals: central differences of the hit object's own distance
	n = np.zeros_like(pos)
	e = 1e-3
	for k in range(3):
		dp = np.zeros(3)
		dp[k] = e
		a = scene(pos + dp)
		b = scene(pos - dp)
		sel = np.clip(ids, 0, None)
		n[:, k] = a[np.arange(len(pos)), sel] - b[np.arange(len(pos)), sel]
	n /= np.maximum(np.linalg.norm(n, axis=-1, keepdims=True), 1e-9)
	nv = n @ CAM_B  # (world -> view)
	return ids.reshape(ha, wa), t.reshape(ha, wa), nv.reshape(ha, wa, 3), pos.reshape(ha, wa, 3)


def classify(ids, depth, nv):
	"""The reference classes per pixel (-1 = not an object)."""
	ha, wa = ids.shape
	cls = np.full(ids.shape, -1)
	L = LIGHT_VIEW
	H = (L + np.array([0, 0, 1.0]))
	H /= np.linalg.norm(H)
	for y in range(ha):
		for x in range(wa):
			o = ids[y, x]
			if o < 0 or o == GROUND:
				continue
			curved = SHAPES[o][4]
			N = nv[y, x]
			lit = float(N @ L)
			# Caps of cylinders / cones and faces of boxes: flat.
			flat = (not curved) or abs(N[1] * 0) > 2 or (SHAPES[o][0] in ("cylinder", "cone") and False)
			if curved and SHAPES[o][0] in ("cylinder",):
				# (the cap: its normal is the shape's up axis)
				up = (np.array([0, 1.0, 0]) @ CAM_B)
				flat = float(N @ up) > 0.98
			if flat or not curved:
				c = 3 if lit > 0.6 else (2 if lit > 0.2 else 1)
			else:
				if float(N @ H) > 0.97:
					c = 4
				elif lit > 0.5:
					c = 3
				elif lit > 0.05:
					c = 2
				else:
					c = 1  # (terminator, core shadow, reflected light: the shadow family)
			# Outline: a neighbour that's the ground / sky / an object further away.
			edge = False
			lit_edge = False
			for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
				qx, qy = x + dx, y + dy
				if not (0 <= qx < wa and 0 <= qy < ha):
					continue
				q = ids[qy, qx]
				if q != o and (q < 0 or q == GROUND or depth[qy, qx] > depth[y, x] + 0.3):
					edge = True
				elif q == o and not curved:
					Nq = nv[qy, qx]
					if float(N @ Nq) < 0.87 and lit > float(Nq @ L) + 0.05 and lit > 0.2:
						lit_edge = True  # (the lit face's pixel at a corner)
			if edge:
				c = 0
			elif lit_edge:
				c = 4
			cls[y, x] = c
	return cls


def oklab_l(rgb):
	c = rgb / 255.0
	c = np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)
	l = 0.4122214708 * c[..., 0] + 0.5363325363 * c[..., 1] + 0.0514459929 * c[..., 2]
	m = 0.2119034982 * c[..., 0] + 0.6806995451 * c[..., 1] + 0.1073969566 * c[..., 2]
	s = 0.0883024619 * c[..., 0] + 0.2817188376 * c[..., 1] + 0.6299787005 * c[..., 2]
	return 0.2104542553 * np.cbrt(l) + 0.7936177850 * np.cbrt(m) - 0.0040720468 * np.cbrt(s)


NAMES = ["OUTLINE", "SHADOW", "MID", "LIGHT", "HIGHLIGHT"]
COL = np.array([[20, 20, 30], [70, 70, 110], [140, 140, 150], [215, 215, 200], [255, 250, 150]], np.uint8)


def detect_block(img):
	g = img.mean(-1)
	best = 1
	for b in range(2, 13):
		h, w = (g.shape[0] // b) * b, (g.shape[1] // b) * b
		v = g[:h, :w].reshape(h // b, b, w // b, b).std(axis=(1, 3)).mean()
		if v < 0.35:
			best = b  # (the largest uniform block: smaller divisors are uniform too)
	return best


def main():
	bench, out = sys.argv[1], sys.argv[2]
	edges_png = sys.argv[3] if len(sys.argv) > 3 else None  # (the bench with EDGES=1: our exact edge map)
	os.makedirs(out, exist_ok=True)
	img = np.asarray(Image.open(bench).convert("RGB")).astype(np.float32)
	b = detect_block(img)
	ids, depth, nv, _ = render(b, img.shape[1], img.shape[0])
	ref = classify(ids, depth, nv)
	ha, wa = ids.shape
	ours = img[b // 2::b, b // 2::b][:ha, :wa]  # (each block's centre)
	L = oklab_l(ours)
	ours_cls = np.full(ref.shape, -1)
	report = []
	ed = None
	if edges_png:
		e = np.asarray(Image.open(edges_png).convert("RGB")).astype(np.int16)[b // 2::b, b // 2::b][:ha, :wa]
		ed = np.zeros(ref.shape, int)
		# (the debug colours, sRGB-encoded: red (1, .1, .1), yellow (1, .9, .1), blue (.1, .4, 1))
		ed[(e[..., 0] > 220) & (e[..., 1] < 120) & (e[..., 2] < 120)] = 1  # outline
		ed[(e[..., 0] > 220) & (e[..., 1] > 220) & (e[..., 2] < 120)] = 2  # lit corner
		ed[(e[..., 0] < 120) & (e[..., 1] > 140) & (e[..., 1] < 200) & (e[..., 2] > 220)] = 3  # dark corner
	ref_edge = (ref == 0) | ((ref == 4) & np.isin(np.arange(len(SHAPES))[np.clip(ids, 0, len(SHAPES) - 1)], [i for i, sh in enumerate(SHAPES) if not sh[4]]))
	for o, sh in enumerate(SHAPES):
		m = (ids == o) & (ref >= 0)
		if ed is not None:
			m &= ~ref_edge & (ed == 0)  # (tones on faces only: the edges are measured as lines)
		if not m.any():
			continue
		means = {}
		for c in range(5):
			mc = m & (ref == c)
			if mc.sum() >= 3:
				means[c] = float(L[mc].mean())
		cs = sorted(means)
		if not cs:
			continue
		vals = np.array([means[c] for c in cs])
		near = np.abs(L[m][:, None] - vals[None, :]).argmin(-1)
		ours_cls[m] = np.array(cs)[near]
		agree = float((ours_cls[m] == ref[m]).mean())
		order_bad = [f"{NAMES[cs[i]]}>{NAMES[cs[i + 1]]}" for i in range(len(cs) - 1) if means[cs[i]] >= means[cs[i + 1]]]
		report.append((sh[0], agree, means, order_bad, int(m.sum())))
	print(f"block {b} px, pixel-art grid {wa}x{ha}")
	tot_n = sum(r[4] for r in report)
	tot_a = sum(r[1] * r[4] for r in report) / max(tot_n, 1)
	for name, agree, means, bad, n in report:
		print(f"{name:9s} {n:5d} px  agree {agree * 100:5.1f}%  " + "  ".join(f"{NAMES[c][:4]} {means[c]:.3f}" for c in sorted(means))
			+ (f"   ORDER WRONG: {', '.join(bad)}" if bad else ""))
	print(f"ALL agree {tot_a * 100:.1f}%")
	# Lines: the reference's edge pixels (outlines, lit corners) against ours - missed ones
	# (gaps), extra ones, and how many pieces each object's outline breaks into.
	import cv2
	k3 = np.ones((3, 3), np.uint8)
	dil = lambda a: cv2.dilate(a.astype(np.uint8), k3).astype(bool)
	pieces = lambda a: cv2.connectedComponents(a.astype(np.uint8), connectivity=8)[0] - 1
	gaps = extra = 0
	pieces_ref = pieces_ours = 0
	for o, sh in enumerate(SHAPES):
		m = ids == o
		if not m.any():
			continue
		r_ol = m & (ref == 0)
		o_ol = m & ((ed == 1) if ed is not None else (ours_cls == 0))
		# (a reference line pixel counts as found when ours has one within a pixel: the step
		# pattern may sit a pixel over)
		near = dil(o_ol)
		gaps += int((r_ol & ~near).sum())
		extra += int((o_ol & ~dil(r_ol)).sum())
		pieces_ref += pieces(r_ol)
		pieces_ours += pieces(o_ol)
	print(f"LINES outline: missed {gaps} px, extra {extra} px, pieces ref {pieces_ref} / ours {pieces_ours}")
	if ed is not None:
		# Lit corners on flat shapes: the reference's against ours (within a pixel).
		mis_c = ext_c = 0
		dbl = 0
		for o, sh in enumerate(SHAPES):
			if sh[4]:
				continue
			m = ids == o
			rc = m & (ref == 4)
			oc = m & (ed == 2)
			mis_c += int((rc & ~dil(oc)).sum())
			ext_c += int((oc & ~dil(rc)).sum())
		# Doubled lines: an L-corner (edge pixel with an edge right/left AND below/above, the
		# diagonal between them empty) - a 2-pixel-thick step.
		e1 = ed > 0
		L = 0
		for dx in (-1, 1):
			h = np.roll(e1, -dx, 1)
			for dy in (-1, 1):
				v = np.roll(e1, -dy, 0)
				dg = np.roll(np.roll(e1, -dx, 1), -dy, 0)
				# (inside a diagonal run only: neither arm goes on - a real right-angle corner
				# has arms that continue)
				h2 = np.roll(e1, -2 * dx, 1)
				v2 = np.roll(e1, -2 * dy, 0)
				L += int((e1 & h & v & ~dg & ~h2 & ~v2).sum())
		print(f"LINES lit corners: missed {mis_c} px, extra {ext_c} px;  L-corners (doubled steps) {L}")
	# Pictures: reference classes | ours as classes | mismatches over ours
	def pic(c):
		p = np.zeros((ha, wa, 3), np.uint8) + np.array([60, 90, 50], np.uint8)
		p[c >= 0] = COL[np.clip(c[c >= 0], 0, 4)]
		return p
	mis = ours.astype(np.uint8).copy()
	mm = (ref >= 0) & (ours_cls != ref)
	mis[mm] = [255, 0, 255]
	sheet = np.concatenate([pic(ref), pic(ours_cls), ours.astype(np.uint8), mis], 1)
	Image.fromarray(sheet).resize((sheet.shape[1] * 3, sheet.shape[0] * 3), Image.NEAREST).save(os.path.join(out, "compare.png"))


if __name__ == "__main__":
	main()
