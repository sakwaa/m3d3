using Godot;
using System;

// An N64 texture converted for pixel-art rooms (tools/pixel/convert_textures.py, ported):
//   organic (grass, moss, sand, gravel...): specks out (3x3 median), large soft patches
//     (blur), greens a little richer;
//   wood: smoothed along the grain (x), kept across it;
//   everything else: dark joint lines (mortar, gaps) found and kept crisp, everything between
//     them smoothed (normalised blur that skips the joints), each block bevelled (lit just
//     under a joint above / right of one to the left, shaded over a joint below / left of
//     one to the right).
// Wrapping throughout, so tiles stay seamless. The image keeps its size.
[GlobalClass, Tool]
public partial class PixelTextureConvert : RefCounted
{
	public static readonly string[] OrganicWords = { "grass", "moss", "sand_", "gravel", "ground_cover", "mud", "earth" };

	public int KindOf(string name)
	{
		foreach (var w in OrganicWords) if (name.Contains(w)) return 1;
		return name.Contains("wood") ? 2 : 0;
	}

	public Image Convert(Image src, int kind)
	{
		var im = (Image)src.Duplicate();
		if (im.IsCompressed()) im.Decompress();
		im.Convert(Image.Format.Rgb8);
		int w = im.GetWidth(), h = im.GetHeight();
		var a = new Vector3[w * h];
		for (int y = 0; y < h; y++) for (int x = 0; x < w; x++) { var c = im.GetPixel(x, y); a[y * w + x] = new Vector3(c.R, c.G, c.B); }
		Vector3[] res;
		if (kind == 2)
		{
			res = a;
			for (int i = 0; i < 3; i++)
			{
				var n = new Vector3[w * h];
				for (int y = 0; y < h; y++) for (int x = 0; x < w; x++)
					n[y * w + x] = (res[y * w + Wrap(x - 1, w)] + 2f * res[y * w + x] + res[y * w + Wrap(x + 1, w)]) / 4f;
				res = n;
			}
			var b = Blur(a, null, w, h, 0.7f);
			for (int i = 0; i < res.Length; i++) res[i] = res[i] * 0.85f + b[i] * 0.15f;
		}
		else if (kind == 1)
		{
			var med = new Vector3[w * h];
			for (int y = 0; y < h; y++) for (int x = 0; x < w; x++)
			{
				var rs = new float[9]; var gs = new float[9]; var bs = new float[9]; int k = 0;
				for (int dy = -1; dy <= 1; dy++) for (int dx = -1; dx <= 1; dx++)
				{ var p = a[Wrap(y + dy, h) * w + Wrap(x + dx, w)]; rs[k] = p.X; gs[k] = p.Y; bs[k] = p.Z; k++; }
				Array.Sort(rs); Array.Sort(gs); Array.Sort(bs);
				med[y * w + x] = new Vector3(rs[4], gs[4], bs[4]);
			}
			res = Blur(med, null, w, h, 2.2f);
			var mean = Vector3.Zero; foreach (var p in res) mean += p; mean /= res.Length;
			for (int i = 0; i < res.Length; i++)
			{
				var p = mean + (res[i] - mean) * 1.1f;
				float g = p.Dot(new Vector3(0.299f, 0.587f, 0.114f));
				res[i] = new Vector3(g, g, g) + (p - new Vector3(g, g, g)) * 1.25f;
			}
		}
		else
		{
			var l = new float[w * h];
			float lo = float.MaxValue, hi = float.MinValue;
			for (int i = 0; i < l.Length; i++) { l[i] = a[i].Dot(new Vector3(0.299f, 0.587f, 0.114f)); lo = Math.Min(lo, l[i]); hi = Math.Max(hi, l[i]); }
			float rng = hi - lo + 1e-3f;
			var lines = new bool[w * h];
			for (int y = 0; y < h; y++) for (int x = 0; x < w; x++)
			{
				var nb = new float[25]; int k = 0;
				for (int dy = -2; dy <= 2; dy++) for (int dx = -2; dx <= 2; dx++) nb[k++] = l[Wrap(y + dy, h) * w + Wrap(x + dx, w)];
				Array.Sort(nb);
				float v = l[y * w + x];
				lines[y * w + x] = v < nb[12] - 0.144f * rng || v < lo + 0.22f * rng;
			}
			var keepL = new bool[w * h];
			for (int y = 0; y < h; y++) for (int x = 0; x < w; x++)
			{
				if (!lines[y * w + x]) continue;
				int n = 0;
				for (int dy = -1; dy <= 1; dy++) for (int dx = -1; dx <= 1; dx++)
					if ((dx != 0 || dy != 0) && lines[Wrap(y + dy, h) * w + Wrap(x + dx, w)]) n++;
				keepL[y * w + x] = n >= 2;  // (lone specks are not joints)
			}
			lines = keepL;
			var keepW = new float[w * h]; var lineW = new float[w * h];
			for (int i = 0; i < l.Length; i++) { keepW[i] = lines[i] ? 0f : 1f; lineW[i] = lines[i] ? 1f : 0f; }
			var sm = Blur(a, keepW, w, h, 1.6f);
			var ln = Blur(a, lineW, w, h, 1.0f);
			res = new Vector3[w * h];
			for (int y = 0; y < h; y++) for (int x = 0; x < w; x++)
			{
				int i = y * w + x;
				if (lines[i]) { res[i] = ln[i] * 0.92f; continue; }
				float k = 1f;
				if (lines[Wrap(y - 1, h) * w + x]) k *= 1.2f;
				if (lines[y * w + Wrap(x - 1, w)]) k *= 1.08f;
				if (lines[Wrap(y + 1, h) * w + x]) k *= 0.8f;
				if (lines[y * w + Wrap(x + 1, w)]) k *= 0.9f;
				res[i] = sm[i] * k;
			}
		}
		var outImg = Image.CreateEmpty(w, h, false, Image.Format.Rgb8);
		for (int y = 0; y < h; y++) for (int x = 0; x < w; x++)
		{
			var p = res[y * w + x];
			outImg.SetPixel(x, y, new Color(Math.Clamp(p.X, 0f, 1f), Math.Clamp(p.Y, 0f, 1f), Math.Clamp(p.Z, 0f, 1f)));
		}
		return outImg;
	}

	static int Wrap(int v, int n) => ((v % n) + n) % n;

	// Normalised Gaussian blur (weights: null = all 1), wrapping.
	static Vector3[] Blur(Vector3[] a, float[] wt, int w, int h, float sigma)
	{
		int r = (int)Math.Ceiling(sigma * 3);
		var k = new float[2 * r + 1]; float ks = 0;
		for (int i = -r; i <= r; i++) { k[i + r] = MathF.Exp(-0.5f * (i / sigma) * (i / sigma)); ks += k[i + r]; }
		for (int i = 0; i < k.Length; i++) k[i] /= ks;
		var num = new Vector3[w * h]; var den = new float[w * h];
		for (int i = 0; i < a.Length; i++) { float ww = wt != null ? wt[i] : 1f; num[i] = a[i] * ww; den[i] = ww; }
		for (int pass = 0; pass < 2; pass++)
		{
			var n2 = new Vector3[w * h]; var d2 = new float[w * h];
			for (int y = 0; y < h; y++) for (int x = 0; x < w; x++)
			{
				Vector3 sv = Vector3.Zero; float sd = 0;
				for (int i = -r; i <= r; i++)
				{
					int j = pass == 0 ? y * w + Wrap(x + i, w) : Wrap(y + i, h) * w + x;
					sv += num[j] * k[i + r]; sd += den[j] * k[i + r];
				}
				n2[y * w + x] = sv; d2[y * w + x] = sd;
			}
			num = n2; den = d2;
		}
		var o = new Vector3[w * h];
		for (int i = 0; i < o.Length; i++) o[i] = den[i] > 1e-3f ? num[i] / den[i] : a[i];
		return o;
	}
}
