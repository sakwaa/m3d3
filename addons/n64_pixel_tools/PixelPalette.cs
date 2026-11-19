using Godot;
using System;
using System.Collections.Generic;

// A pixel-art room's palette from renders of it (tools/pixel/make_palette.py, ported): every
// game pixel in OKLab; up to 3 colours for the backdrop (dark blue-grey), up to 4 for reds
// (brick / wood), up to 5 for water (teal / blue, lit to shaded), the rest for surfaces, k-means weighted so each of 8 material groups counts
// (sqrt-balanced: grass can't take most slots), the most vivid 0.5% left out (they map to
// their neighbours), saturation +8%, near-neutrals warmed. One image, `count` x 1.
[GlobalClass, Tool]
public partial class PixelPalette : RefCounted
{
	// renders: Images (RGB8); block: window pixels per game pixel; crop: x, y, w, h of the
	// picture inside each (0 w = all).
	public Image Build(Godot.Collections.Array<Image> renders, int block, Rect2I crop, int count = 32)
	{
		var pts = new List<Vector3>();
		foreach (var img in renders)
		{
			var im = (Image)img.Duplicate();
			if (im.IsCompressed()) im.Decompress();
			im.Convert(Image.Format.Rgb8);
			var r = crop.Size.X > 0 ? crop : new Rect2I(0, 0, im.GetWidth(), im.GetHeight());
			for (int y = r.Position.Y; y < r.End.Y; y += Math.Max(block, 1))
			for (int x = r.Position.X; x < r.End.X; x += Math.Max(block, 1))
				pts.Add(ToOk(im.GetPixel(x, y)));
		}
		var x0 = pts.ToArray();
		var back = new List<Vector3>(); var red = new List<Vector3>(); var water = new List<Vector3>(); var rest = new List<Vector3>();
		foreach (var p in x0)
		{
			float chroma = MathF.Sqrt(p.Y * p.Y + p.Z * p.Z), hue = MathF.Atan2(p.Z, p.Y);
			if (p.X < 0.32f && chroma < 0.05f && p.Z < 0f) back.Add(p);
			else if (chroma > 0.06f && hue > -0.6f && hue < 0.75f) red.Add(p);
			// water: teal / blue (a < 0, b at or under 0), lit or shaded
			else if (p.Y < -0.02f && p.Z < 0.015f && p.X > 0.25f) water.Add(p);
			else rest.Add(p);
		}
		int nb = back.Count >= 50 ? 3 : 0;
		int nr = red.Count >= 200 ? 4 : 0;
		int nw = water.Count >= 200 ? 5 : 0;
		var cb = nb > 0 ? KMeans(back.ToArray(), nb, null) : new Vector3[0];
		var cred = nr > 0 ? KMeans(red.ToArray(), nr, null) : new Vector3[0];
		var cwat = nw > 0 ? KMeans(water.ToArray(), nw, null) : new Vector3[0];
		// (water slots kept clearly teal - chroma at least 0.07: low-chroma cool greys, a stone
		// wall's shade, map to the greys and browns instead of picking up teal flecks)
		for (int i = 0; i < cwat.Length; i++)
		{
			float ch = MathF.Sqrt(cwat[i].Y * cwat[i].Y + cwat[i].Z * cwat[i].Z);
			if (ch < 0.07f && ch > 1e-4f) { cwat[i].Y *= 0.07f / ch; cwat[i].Z *= 0.07f / ch; }
		}
		// vivid outliers out
		var chr = new List<float>();
		foreach (var p in rest) chr.Add(MathF.Sqrt(p.Y * p.Y + p.Z * p.Z));
		var sorted = new List<float>(chr); sorted.Sort();
		// (only the most vivid 0.5%: dropping 3% took the light greens with it, and grass tips
		// fell onto tan stone highlights)
		float cut = sorted.Count > 0 ? sorted[Math.Min((int)(sorted.Count * 0.995f), sorted.Count - 1)] : 1f;
		var r2 = new List<Vector3>();
		for (int i = 0; i < rest.Count; i++) if (chr[i] < cut) r2.Add(rest[i]);
		var ra = r2.ToArray();
		var groups = KMeans(ra, 8, null, out int[] gi);
		var gcount = new int[8];
		foreach (int g in gi) gcount[g]++;
		var w = new float[ra.Length];
		for (int i = 0; i < ra.Length; i++) w[i] = 1f / MathF.Sqrt(Math.Max(gcount[gi[i]], 1));
		var cr = KMeans(ra, Math.Max(count - nb - nr - nw, 1), w);
		Spread(cr, ra, cred, cwat, cb);
		var all = new List<Vector3>();
		foreach (var c in cr) all.Add(c);
		foreach (var c in cred) all.Add(c);
		foreach (var c in cwat) all.Add(c);
		for (int i = 0; i < all.Count; i++)
		{
			var c = all[i]; c.Y *= 1.08f; c.Z *= 1.08f;
			if (MathF.Sqrt(c.Y * c.Y + c.Z * c.Z) < 0.04f) { c.Y += 0.006f; c.Z = Math.Max(c.Z, 0f) + 0.018f; }
			all[i] = c;
		}
		all.AddRange(cb);
		all.Sort((a, b) =>
		{
			int ha = (int)MathF.Round(MathF.Atan2(a.Z, a.Y) * 3f), hb = (int)MathF.Round(MathF.Atan2(b.Z, b.Y) * 3f);
			return ha != hb ? ha.CompareTo(hb) : a.X.CompareTo(b.X);
		});
		var outImg = Image.CreateEmpty(all.Count, 1, false, Image.Format.Rgb8);
		for (int i = 0; i < all.Count; i++) outImg.SetPixel(i, 0, FromOk(all[i]));
		return outImg;
	}

	// Near-duplicate slots (closer than MinGap in OKLab) given to the colours worst served: a
	// room where one colour covers most of the screen - a desert's straw - spent ten slots on
	// its pale yellows, and had none for the olive trees, khaki shade or plaster (they broke
	// into camouflage of the nearest greens and oranges). Each freed slot goes to the room's
	// colour farthest from every slot (the other groups' slots count too).
	const float MinGap = 0.04f;
	static void Spread(Vector3[] cr, Vector3[] pts, params Vector3[][] others)
	{
		if (pts.Length == 0) return;
		var fixedC = new List<Vector3>();
		foreach (var o in others) fixedC.AddRange(o);
		float Near(Vector3 p, int skip)
		{
			float d = float.MaxValue;
			for (int j = 0; j < cr.Length; j++) if (j != skip) d = Math.Min(d, (p - cr[j]).Length());
			foreach (var f in fixedC) d = Math.Min(d, (p - f).Length());
			return d;
		}
		int step = Math.Max(pts.Length / 20000, 1);
		for (int pass = 0; pass < cr.Length; pass++)
		{
			int dup = -1;
			for (int j = 0; j < cr.Length && dup < 0; j++) if (Near(cr[j], j) < MinGap) dup = j;
			if (dup < 0) return;
			cr[dup] = new Vector3(99f, 99f, 99f);  // (out of the running while the farthest is found)
			// the farthest colour that covers some of the room (0.2% of it: not a stray pixel - an
			// outline's black took a slot), as its neighbourhood's mean
			var cand = new List<(float d, int i)>();
			for (int i = 0; i < pts.Length; i += step) cand.Add((Near(pts[i], dup), i));
			cand.Sort((u, v) => v.d.CompareTo(u.d));
			int need = Math.Max(pts.Length / step / 500, 3);
			bool put = false;
			for (int c = 0; c < Math.Min(cand.Count, 400) && !put; c++)
			{
				if (cand[c].d < MinGap) break;
				var q = pts[cand[c].i];
				Vector3 acc = Vector3.Zero; int n = 0;
				for (int i = 0; i < pts.Length; i += step) if ((pts[i] - q).Length() < MinGap) { acc += pts[i]; n++; }
				if (n >= need) { cr[dup] = acc / n; put = true; }
			}
			if (!put) { cr[dup] = pts[cand[0].i]; return; }
		}
	}

	static Vector3[] KMeans(Vector3[] x, int k, float[] w) => KMeans(x, k, w, out _);

	static Vector3[] KMeans(Vector3[] x, int k, float[] w, out int[] idx)
	{
		idx = new int[x.Length];
		if (x.Length == 0) return new Vector3[0];
		k = Math.Min(k, x.Length);
		var rng = new Random(1);
		var c = new Vector3[k];
		// seeded by weighted picks
		double tw = 0; for (int i = 0; i < x.Length; i++) tw += w != null ? w[i] : 1.0;
		var used = new HashSet<int>();
		for (int j = 0; j < k; j++)
		{
			int pick;
			int guard = 0;
			do
			{
				double r = rng.NextDouble() * tw, acc = 0; pick = x.Length - 1;
				for (int i = 0; i < x.Length; i++) { acc += w != null ? w[i] : 1.0; if (acc >= r) { pick = i; break; } }
			} while (used.Contains(pick) && ++guard < 50);
			used.Add(pick);
			c[j] = x[pick];
		}
		var sum = new Vector3[k]; var ws = new double[k];
		for (int it = 0; it < 40; it++)
		{
			Array.Clear(sum); Array.Clear(ws);
			for (int i = 0; i < x.Length; i++)
			{
				int best = 0; float bd = float.MaxValue;
				for (int j = 0; j < k; j++) { float d = (x[i] - c[j]).LengthSquared(); if (d < bd) { bd = d; best = j; } }
				idx[i] = best;
				float wi = w != null ? w[i] : 1f;
				sum[best] += x[i] * wi; ws[best] += wi;
			}
			for (int j = 0; j < k; j++) if (ws[j] > 0) c[j] = sum[j] / (float)ws[j];
		}
		return c;
	}

	static float Lin(float c) => c <= 0.04045f ? c / 12.92f : MathF.Pow((c + 0.055f) / 1.055f, 2.4f);
	static float Srgb(float c) => c <= 0.0031308f ? c * 12.92f : 1.055f * MathF.Pow(Math.Max(c, 0f), 1f / 2.4f) - 0.055f;

	public static Vector3 ToOk(Color col)
	{
		float r = Lin(col.R), g = Lin(col.G), b = Lin(col.B);
		float l = MathF.Cbrt(0.4122214708f * r + 0.5363325363f * g + 0.0514459929f * b);
		float m = MathF.Cbrt(0.2119034982f * r + 0.6806995451f * g + 0.1073969566f * b);
		float s = MathF.Cbrt(0.0883024619f * r + 0.2817188376f * g + 0.6299787005f * b);
		return new Vector3(0.2104542553f * l + 0.7936177850f * m - 0.0040720468f * s,
			1.9779984951f * l - 2.4285922050f * m + 0.4505937099f * s,
			0.0259040371f * l + 0.7827717662f * m - 0.8086757660f * s);
	}

	public static Color FromOk(Vector3 c)
	{
		float l = c.X + 0.3963377774f * c.Y + 0.2158037573f * c.Z;
		float m = c.X - 0.1055613458f * c.Y - 0.0638541728f * c.Z;
		float s = c.X - 0.0894841775f * c.Y - 1.2914855480f * c.Z;
		l = l * l * l; m = m * m * m; s = s * s * s;
		float r = 4.0767416621f * l - 3.3077115913f * m + 0.2309699292f * s;
		float g = -1.2684380046f * l + 2.6097574011f * m - 0.3413193965f * s;
		float b = -0.0041960863f * l - 0.7034186147f * m + 1.7076147010f * s;
		return new Color(Math.Clamp(Srgb(r), 0f, 1f), Math.Clamp(Srgb(g), 0f, 1f), Math.Clamp(Srgb(b), 0f, 1f));
	}
}
