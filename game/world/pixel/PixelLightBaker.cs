using Godot;
using System;
using System.Collections.Generic;

// Pixel-art room light (PixelRoom): a two-layer top-down height map of the room's triangles,
// and the floors' blurred sun shadow and ambient occlusion, baked once per room.
//
// Height map (RGBA32F, one texel per `cell` metres over `rect` = x, z, width, depth):
//   R = the highest surface; G = the floor under an overhang (else R); B = the overhang's
//   underside (else R). Solid at height y: y < G, or B <= y <= R - so a ray passing under an
//   arch or a roof is open, and a ray through it is blocked.
// Light map (RGBAF): R = the floor's sun (1 lit .. 0 shadowed: the hard shadow at the floor
//   height G, averaged over a disc of `blur` metres among cells of the same floor height,
//   then pushed darker by `expand`), G = the floor's ambient occlusion (1 open .. dark);
//   B, A = the same for the top (R) where there's an overhang (a roof's top over the dark
//   floor under it), else copies of R, G.
[GlobalClass, Tool]
public partial class PixelLightBaker : RefCounted
{
	const float None = -1e9f;
	// (the last Bake's two-layer height map, for BakeWallGrid)
	float[] _R, _G, _B;
	int _w, _h;
	Vector4 _rect;
	float _cell;

	public Godot.Collections.Dictionary Bake(Vector3[] tris, Vector4 rect, float cell, Vector3 sun, float blur,
		float expand, float aoRadius, float aoStrength)
	{
		int w = Math.Max((int)(rect.Z / cell), 1);
		int h = Math.Max((int)(rect.W / cell), 1);
		int n = w * h;
		// per cell: up to K floor heights (facing up), down heights (facing down), upright spans
		const int K = 6;
		var up = new float[n * K];
		var down = new float[n * K];
		var spanLo = new float[n * K];
		var spanHi = new float[n * K];
		var nUp = new byte[n];
		var nDown = new byte[n];
		var nSpan = new byte[n];
		var top = new float[n];
		Array.Fill(top, None);
		for (int t = 0; t + 2 < tris.Length; t += 3)
			Raster(tris[t], tris[t + 1], tris[t + 2]);

		void Add(float[] arr, byte[] count, int k, float v)
		{
			if (count[k] < K) { arr[k * K + count[k]] = v; count[k]++; }
			else
			{
				// full: replace the nearest (keeps the extremes)
				int best = 0; float bd = float.MaxValue;
				for (int i = 0; i < K; i++) { float d = Math.Abs(arr[k * K + i] - v); if (d < bd) { bd = d; best = i; } }
				arr[k * K + best] = v;
			}
		}

		void Raster(Vector3 a, Vector3 b, Vector3 c)
		{
			Vector3 nrm = (b - a).Cross(c - a);
			float len = nrm.Length();
			if (len < 1e-9f) return;
			nrm /= len;
			var a2 = new Vector2(a.X, a.Z); var b2 = new Vector2(b.X, b.Z); var c2 = new Vector2(c.X, c.Z);
			float area = (b2 - a2).Cross(c2 - a2);
			float longest = Math.Max((b2 - a2).LengthSquared(), Math.Max((c2 - b2).LengthSquared(), (a2 - c2).LengthSquared()));
			// (by the face's normal: a long thin flat strip - merged ground - has a small area for
			// its length, and the old area test took it for a wall: a phantom ridge across the map)
			bool upright = Math.Abs(nrm.Y) < 0.08f;
			int x0 = Math.Clamp((int)Math.Floor((Math.Min(a.X, Math.Min(b.X, c.X)) - rect.X) / cell), 0, w - 1);
			int x1 = Math.Clamp((int)Math.Ceiling((Math.Max(a.X, Math.Max(b.X, c.X)) - rect.X) / cell), 0, w - 1);
			int z0 = Math.Clamp((int)Math.Floor((Math.Min(a.Z, Math.Min(b.Z, c.Z)) - rect.Y) / cell), 0, h - 1);
			int z1 = Math.Clamp((int)Math.Ceiling((Math.Max(a.Z, Math.Max(b.Z, c.Z)) - rect.Y) / cell), 0, h - 1);
			float ylo = Math.Min(a.Y, Math.Min(b.Y, c.Y));
			float yhi = Math.Max(a.Y, Math.Max(b.Y, c.Y));
			// upright: its footprint is the longest edge seen from above
			Vector2 s0 = a2, s1 = b2;
			if (upright)
			{
				if ((c2 - b2).LengthSquared() > (s1 - s0).LengthSquared()) { s0 = b2; s1 = c2; }
				if ((a2 - c2).LengthSquared() > (s1 - s0).LengthSquared()) { s0 = c2; s1 = a2; }
			}
			for (int z = z0; z <= z1; z++)
			for (int x = x0; x <= x1; x++)
			{
				var p = new Vector2(rect.X + (x + 0.5f) * cell, rect.Y + (z + 0.5f) * cell);
				int k = z * w + x;
				if (upright)
				{
					Vector2 seg = s1 - s0;
					float tt = Math.Clamp((p - s0).Dot(seg) / Math.Max(seg.LengthSquared(), 1e-8f), 0f, 1f);
					if (p.DistanceTo(s0 + seg * tt) > cell * 0.75f) continue;
					top[k] = Math.Max(top[k], yhi);
					Add(spanLo, nSpan, k, ylo); spanHi[k * K + nSpan[k] - 1] = yhi;
					continue;
				}
				float u = (c2 - b2).Cross(p - b2) / area;
				float v = (a2 - c2).Cross(p - c2) / area;
				float ww = 1f - u - v;
				const float e = -0.03f;
				if (u < e || v < e || ww < e) continue;
				float y = a.Y * u + b.Y * v + c.Y * ww;
				top[k] = Math.Max(top[k], y);
				// (Godot's front faces wind clockwise: (b - a) x (c - a) points into the solid -
				// a face looking up has it pointing down. Read the other way round, the ground
				// was a ceiling over the earth slab's underside, every real overhang went
				// unseen, and the ground under a tree's canopy matched neither layer: dark)
				if (nrm.Y < -0.2f) Add(up, nUp, k, y);
				else if (nrm.Y > 0.2f) Add(down, nDown, k, y);
			}
		}

		// Two layers: the lowest underside with a floor at least 0.3 m below it is the gap.
		var R = new float[n]; var G = new float[n]; var B = new float[n];
		for (int k = 0; k < n; k++)
		{
			R[k] = top[k]; G[k] = top[k]; B[k] = top[k];
			if (top[k] <= None) continue;
			float bestD = float.MaxValue, bestU = None;
			for (int i = 0; i < nDown[k]; i++)
			{
				float d = down[k * K + i];
				float u = None;
				for (int j = 0; j < nUp[k]; j++) { float uy = up[k * K + j]; if (uy < d - 0.3f) u = Math.Max(u, uy); }
				if (u > None && d < bestD) { bestD = d; bestU = u; }
			}
			if (bestU <= None) continue;
			// upright walls crossing the gap fill it up to where they reach
			for (int i = 0; i < nSpan[k]; i++)
			{
				float lo = spanLo[k * K + i], hi = spanHi[k * K + i];
				if (lo < bestD - 0.05f && hi > bestU + 0.05f) bestU = Math.Max(bestU, Math.Min(hi, bestD));
			}
			if (bestU < bestD - 0.3f) { G[k] = bestU; B[k] = bestD; }
		}

		_R = R; _G = G; _B = B; _w = w; _h = h; _rect = rect; _cell = cell;
		bool Solid(int k, float y) => R[k] > None && (y < G[k] || (y >= B[k] && y <= R[k]));
		int CellAt(float x, float z)
		{
			int cx = (int)Math.Floor((x - rect.X) / cell), cz = (int)Math.Floor((z - rect.Y) / cell);
			if (cx < 0 || cz < 0 || cx >= w || cz >= h) return -1;
			return cz * w + cx;
		}
		float Height(int k, float y) => R[k] <= None ? -10f : (y >= G[k] && y < B[k] ? G[k] : R[k]);

		// sun and occlusion at a level of each cell: the floor (G) or the top (R)
		Vector3 sd = sun.Normalized();
		int rc = Math.Max((int)Math.Ceiling(blur / cell), 0);
		var offs = new List<(int dx, int dz)>();
		for (int dz = -rc; dz <= rc; dz++)
		for (int dx = -rc; dx <= rc; dx++)
			if (dx * dx + dz * dz <= rc * rc) offs.Add((dx, dz));
		var light = new float[n * 4];
		for (int level = 0; level < 2; level++)
		{
			float[] Y = level == 0 ? G : R;
			var hard = new float[n];
			for (int z = 0; z < h; z++)
			for (int x = 0; x < w; x++)
			{
				int k = z * w + x;
				if (R[k] <= None) { hard[k] = 1f; continue; }
				var p = new Vector3(rect.X + (x + 0.5f) * cell, Y[k] + 0.08f, rect.Y + (z + 0.5f) * cell);
				float lit = 1f, t = 0.05f;
				for (int i = 0; i < 160; i++)
				{
					Vector3 q = p + sd * t;
					if (q.Y > 12f) break;
					int c = CellAt(q.X, q.Z);
					if (c < 0) break;
					if (Solid(c, q.Y)) { lit = 0f; break; }
					t += Math.Max(cell * 0.6f, t * 0.03f);
				}
				hard[k] = lit;
			}
			for (int z = 0; z < h; z++)
			for (int x = 0; x < w; x++)
			{
				int k = z * w + x;
				// blurred: a disc of cells whose surface (either level) is at this height
				float sum = 0f, cnt = 0f;
				foreach (var (dx, dz) in offs)
				{
					int xx = x + dx, zz = z + dz;
					if (xx < 0 || zz < 0 || xx >= w || zz >= h) continue;
					int kk = zz * w + xx;
					if (R[kk] <= None) continue;
					if (Math.Abs(Y[kk] - Y[k]) > 0.25f) continue;
					sum += hard[kk]; cnt += 1f;
				}
				float avg = cnt > 0f ? sum / cnt : hard[k];
				light[k * 4 + level * 2] = Math.Clamp(1f - (1f - avg) * expand, 0f, 1f);
				// occlusion: horizon over 8 directions
				if (R[k] <= None) { light[k * 4 + level * 2 + 1] = 1f; continue; }
				float px = rect.X + (x + 0.5f) * cell, pz = rect.Y + (z + 0.5f) * cell, py = Y[k] + 0.08f;
				float occ = 0f;
				for (int i = 0; i < 8; i++)
				{
					float a = i * 0.785398f, dx2 = MathF.Cos(a), dz2 = MathF.Sin(a), hz = 0f;
					for (int s2 = 1; s2 <= 7; s2++)
					{
						float r = aoRadius * s2 * s2 / 49f + 0.06f;
						// (the lowest of three points across the direction, about 20 degrees
						// apart: a wall or a bank occludes along its width; a narrow thing - a
						// tree trunk, a post - doesn't close off the whole direction. It did:
						// a dark square round every trunk's foot)
						float side = Math.Max(r * 0.36f, cell);
						float hy = float.MaxValue;
						bool any = false;
						for (int j = -1; j <= 1; j++)
						{
							int c = CellAt(px + dx2 * r - dz2 * side * j, pz + dz2 * r + dx2 * side * j);
							if (c < 0) continue;
							hy = Math.Min(hy, Height(c, py));
							any = true;
						}
						if (!any) continue;
						hz = Math.Max(hz, (hy - py) / r);
					}
					occ += hz / MathF.Sqrt(1f + hz * hz);
				}
				light[k * 4 + level * 2 + 1] = 1f - aoStrength * occ / 8f;
			}
		}

		var hm = new float[n * 4];
		for (int k = 0; k < n; k++)
		{
			hm[k * 4] = R[k] <= None ? -10f : R[k];
			hm[k * 4 + 1] = R[k] <= None ? -10f : G[k];
			hm[k * 4 + 2] = R[k] <= None ? -10f : B[k];
			hm[k * 4 + 3] = 1f;
		}
		var hmImg = Image.CreateFromData(w, h, false, Image.Format.Rgbaf, ToBytes(hm));
		var lightImg = Image.CreateFromData(w, h, false, Image.Format.Rgbaf, ToBytes(light));
		return new Godot.Collections.Dictionary { { "height", hmImg }, { "light", lightImg } };
	}

	bool SolidAt(Vector3 q)
	{
		int cx = (int)Math.Floor((q.X - _rect.X) / _cell), cz = (int)Math.Floor((q.Z - _rect.Y) / _cell);
		if (cx < 0 || cz < 0 || cx >= _w || cz >= _h) return false;
		int k = cz * _w + cx;
		return _R[k] > None && (q.Y < _G[k] || (q.Y >= _B[k] && q.Y <= _R[k]));
	}

	// The sun on the room's upright faces (walls, sides, slopes): a 3D grid (cells of `cell`
	// metres from `min`, `dims` cells) holding the blurred, expanded sun shadow - 16 rays over
	// a disc across the sun's direction - in the cells round those faces; 1 elsewhere. Cells
	// inside solid take their open neighbours' best (a face's own cells read light, not its
	// inside). Call after Bake (it marches the same height map). One RF image per layer.
	public Godot.Collections.Array<Image> BakeWallGrid(Vector3[] tris, Vector3 min, float cell, Vector3I dims, Vector3 sun,
		float blur, float expand)
	{
		int nx = dims.X, ny = dims.Y, nz = dims.Z;
		var val = new float[nx * ny * nz];
		Array.Fill(val, 1f);
		var want = new bool[nx * ny * nz];
		int Idx(int x, int y, int z) => (y * nz + z) * nx + x;
		// cells touched by upright faces, grown by one
		for (int t = 0; t + 2 < tris.Length; t += 3)
		{
			Vector3 a = tris[t], b = tris[t + 1], c = tris[t + 2];
			var n = (b - a).Cross(c - a);
			if (n.LengthSquared() < 1e-12f || Math.Abs(n.Normalized().Y) > 0.7f) continue;
			float len = Math.Max((b - a).Length(), Math.Max((c - b).Length(), (a - c).Length()));
			int steps = Math.Max((int)Math.Ceiling(len / (cell * 0.5f)), 1);
			for (int i = 0; i <= steps; i++)
			for (int j = 0; j <= steps - i; j++)
			{
				var p = a + (b - a) * (i / (float)steps) + (c - a) * (j / (float)steps);
				int cx = (int)Math.Floor((p.X - min.X) / cell), cy = (int)Math.Floor((p.Y - min.Y) / cell), cz = (int)Math.Floor((p.Z - min.Z) / cell);
				for (int dy = -1; dy <= 1; dy++) for (int dz = -1; dz <= 1; dz++) for (int dx = -1; dx <= 1; dx++)
				{
					int x = cx + dx, y = cy + dy, z = cz + dz;
					if (x >= 0 && y >= 0 && z >= 0 && x < nx && y < ny && z < nz) want[Idx(x, y, z)] = true;
				}
			}
		}
		Vector3 sd = sun.Normalized();
		Vector3 ax = sd.Cross(Math.Abs(sd.Y) < 0.9f ? Vector3.Up : Vector3.Right).Normalized();
		Vector3 ay = sd.Cross(ax).Normalized();
		float top = min.Y + ny * cell + 0.5f;
		var inside = new bool[nx * ny * nz];
		for (int y = 0; y < ny; y++)
		for (int z = 0; z < nz; z++)
		for (int x = 0; x < nx; x++)
		{
			int k = Idx(x, y, z);
			if (!want[k]) continue;
			var p = min + new Vector3(x + 0.5f, y + 0.5f, z + 0.5f) * cell;
			if (SolidAt(p)) { inside[k] = true; continue; }
			float lit = 0f;
			for (int i = 0; i < 16; i++)
			{
				float r = blur * MathF.Sqrt((i + 0.5f) / 16f), ang = i * 2.3999632f;
				var o = p + ax * (MathF.Cos(ang) * r) + ay * (MathF.Sin(ang) * r);
				float l = 1f, tt = 0.05f;
				for (int st = 0; st < 120; st++)
				{
					var q = o + sd * tt;
					if (q.Y > top) break;
					if (SolidAt(q)) { l = 0f; break; }
					tt += Math.Max(0.06f, tt * 0.05f);
				}
				lit += l;
			}
			val[k] = Math.Clamp(1f - (1f - lit / 16f) * expand, 0f, 1f);
		}
		// inside cells: the best open neighbour (trilinear reads at a face mix them in)
		for (int y = 0; y < ny; y++)
		for (int z = 0; z < nz; z++)
		for (int x = 0; x < nx; x++)
		{
			int k = Idx(x, y, z);
			if (!inside[k]) continue;
			float best = -1f;
			for (int dy = -1; dy <= 1; dy++) for (int dz = -1; dz <= 1; dz++) for (int dx = -1; dx <= 1; dx++)
			{
				int xx = x + dx, yy = y + dy, zz = z + dz;
				if (xx < 0 || yy < 0 || zz < 0 || xx >= nx || yy >= ny || zz >= nz) continue;
				int kk = Idx(xx, yy, zz);
				if (want[kk] && !inside[kk]) best = Math.Max(best, val[kk]);
			}
			val[k] = best >= 0f ? best : 1f;
		}
		var layers = new Godot.Collections.Array<Image>();
		for (int y = 0; y < ny; y++)
		{
			var f = new float[nx * nz];
			Array.Copy(val, y * nz * nx, f, 0, nx * nz);
			layers.Add(Image.CreateFromData(nx, nz, false, Image.Format.Rf, ToBytes(f)));
		}
		return layers;
	}

	// Ambient occlusion on the room's upright faces (walls, sides, steep roofs), baked on the
	// same 3D grid as BakeWallGrid: per cell four values, the occlusion a face turned +X, -X,
	// +Z, -Z sees - the shader blends them by its normal. Worked out as pixel_surface did live
	// (per pixel, every frame: 56 height-map reads - ~0.5 ms): from 0.2 m off the face, the
	// horizon over 8 directions (none more than ~100 degrees behind the face), 7 steps out to
	// aoRadius. One RGBAF image per layer. Call after Bake.
	public Godot.Collections.Array<Image> BakeWallAo(Vector3[] tris, Vector3 min, float cell, Vector3I dims,
		float aoRadius, float aoStrength)
	{
		int nx = dims.X, ny = dims.Y, nz = dims.Z;
		var want = WallCells(tris, min, cell, dims);
		int Idx(int x, int y, int z) => (y * nz + z) * nx + x;
		var val = new float[nx * ny * nz * 4];
		Array.Fill(val, 1f);
		var inside = new bool[nx * ny * nz];
		var normals = new Vector2[] { new(1, 0), new(-1, 0), new(0, 1), new(0, -1) };
		for (int y = 0; y < ny; y++)
		for (int z = 0; z < nz; z++)
		for (int x = 0; x < nx; x++)
		{
			int k = Idx(x, y, z);
			if (!want[k]) continue;
			var c = min + new Vector3(x + 0.5f, y + 0.5f, z + 0.5f) * cell;
			if (SolidAt(c)) { inside[k] = true; continue; }
			for (int f = 0; f < 4; f++)
			{
				var nn = normals[f];
				var p = c + new Vector3(nn.X, 0f, nn.Y) * 0.2f;
				float occ = 0f, cnt = 0f;
				for (int i = 0; i < 8; i++)
				{
					float a = i * 0.785398f, dx = MathF.Cos(a), dz = MathF.Sin(a);
					if (dx * nn.X + dz * nn.Y < -0.2f) continue;  // (behind the face: its own body)
					float hz = 0f;
					for (int s2 = 1; s2 <= 7; s2++)
					{
						float r = aoRadius * s2 * s2 / 49f + 0.06f;
						float hy = HeightAt(p.X + dx * r, p.Z + dz * r, p.Y);
						if (hy <= -9f) continue;
						hz = Math.Max(hz, (hy - p.Y) / r);
					}
					occ += hz / MathF.Sqrt(1f + hz * hz);
					cnt += 1f;
				}
				val[k * 4 + f] = 1f - aoStrength * occ / Math.Max(cnt, 1f);
			}
		}
		// inside cells: the best open neighbour per facing (trilinear reads at a face mix them in)
		for (int y = 0; y < ny; y++)
		for (int z = 0; z < nz; z++)
		for (int x = 0; x < nx; x++)
		{
			int k = Idx(x, y, z);
			if (!inside[k]) continue;
			for (int f = 0; f < 4; f++)
			{
				float best = -1f;
				for (int dy = -1; dy <= 1; dy++) for (int dz = -1; dz <= 1; dz++) for (int dx = -1; dx <= 1; dx++)
				{
					int xx = x + dx, yy = y + dy, zz = z + dz;
					if (xx < 0 || yy < 0 || zz < 0 || xx >= nx || yy >= ny || zz >= nz) continue;
					int kk = Idx(xx, yy, zz);
					if (want[kk] && !inside[kk]) best = Math.Max(best, val[kk * 4 + f]);
				}
				val[k * 4 + f] = best >= 0f ? best : 1f;
			}
		}
		var layers = new Godot.Collections.Array<Image>();
		for (int y = 0; y < ny; y++)
		{
			var f = new float[nx * nz * 4];
			Array.Copy(val, y * nz * nx * 4, f, 0, nx * nz * 4);
			layers.Add(Image.CreateFromData(nx, nz, false, Image.Format.Rgbaf, ToBytes(f)));
		}
		return layers;
	}

	// The height map's surface at (x, z) as seen from height y: the floor under an overhang
	// when y is between them, else the top (pixel_surface's room_height read). -10 off the map.
	float HeightAt(float x, float z, float y)
	{
		int cx = (int)Math.Floor((x - _rect.X) / _cell), cz = (int)Math.Floor((z - _rect.Y) / _cell);
		if (cx < 0 || cz < 0 || cx >= _w || cz >= _h) return -10f;
		int k = cz * _w + cx;
		if (_R[k] <= None) return -10f;
		return (y >= _G[k] && y < _B[k]) ? _G[k] : _R[k];
	}

	// Grid cells touched by upright faces, grown by one (BakeWallGrid, BakeWallAo).
	static bool[] WallCells(Vector3[] tris, Vector3 min, float cell, Vector3I dims)
	{
		int nx = dims.X, ny = dims.Y, nz = dims.Z;
		var want = new bool[nx * ny * nz];
		int Idx(int x, int y, int z) => (y * nz + z) * nx + x;
		for (int t = 0; t + 2 < tris.Length; t += 3)
		{
			Vector3 a = tris[t], b = tris[t + 1], c = tris[t + 2];
			var n = (b - a).Cross(c - a);
			if (n.LengthSquared() < 1e-12f || Math.Abs(n.Normalized().Y) > 0.7f) continue;
			float len = Math.Max((b - a).Length(), Math.Max((c - b).Length(), (a - c).Length()));
			int steps = Math.Max((int)Math.Ceiling(len / (cell * 0.5f)), 1);
			for (int i = 0; i <= steps; i++)
			for (int j = 0; j <= steps - i; j++)
			{
				var p = a + (b - a) * (i / (float)steps) + (c - a) * (j / (float)steps);
				int cx = (int)Math.Floor((p.X - min.X) / cell), cy = (int)Math.Floor((p.Y - min.Y) / cell), cz = (int)Math.Floor((p.Z - min.Z) / cell);
				for (int dy = -1; dy <= 1; dy++) for (int dz = -1; dz <= 1; dz++) for (int dx = -1; dx <= 1; dx++)
				{
					int x = cx + dx, y = cy + dy, z = cz + dz;
					if (x >= 0 && y >= 0 && z >= 0 && x < nx && y < ny && z < nz) want[Idx(x, y, z)] = true;
				}
			}
		}
		return want;
	}

	static byte[] ToBytes(float[] f)
	{
		var b = new byte[f.Length * 4];
		Buffer.BlockCopy(f, 0, b, 0, b.Length);
		return b;
	}
}
