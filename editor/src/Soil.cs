// Domesday - fertility grid (1024 x 1024 cells of 2.5 m, bytes B,G,R,A = three crop layers + rich-region mask), soil operations,
// soil analysis, and an approximate terrain model rebuilt from every position stored in the save.
using System;
using System.Collections.Generic;
using System.Globalization;

namespace Domesday
{
    public partial class Session
    {
        public const int GN = 1024; public const double Cell = 250.0, Half = 128000.0;
        public RawArray Grid { get { RawArray a = Gvas.Val(Doc.Root, "fertilityGridQuantized") as RawArray; return a != null && a.Count == GN * GN && a.ElemSize == 4 ? a : null; } }
        public RawArray Limits { get { RawArray a = Gvas.Val(Doc.Root, "fertilityGridLimitsQuantized") as RawArray; return a != null && a.Count == GN * GN && a.ElemSize == 4 ? a : null; } }
        public static int Col(double w) { int c = (int)Math.Floor((w + Half) / Cell); return c < 0 ? 0 : (c >= GN ? GN - 1 : c); }
        public static double WX(int i) { return i * Cell - Half + Cell / 2; }
        static double SS(double t) { t = t < 0 ? 0 : (t > 1 ? 1 : t); return t * t * (3 - 2 * t); }
        static byte Cl(double v) { return (byte)(v < 0 ? 0 : (v > 255 ? 255 : Math.Round(v))); }

        // undoable rectangular write
        void SetRect(byte[] target, int x, int y, int w, int h, byte[] nv)
        {
            byte[] ov = new byte[w * h * 4]; bool same = true;
            for (int r = 0; r < h; r++) Buffer.BlockCopy(target, ((y + r) * GN + x) * 4, ov, r * w * 4, w * 4);
            for (int i = 0; i < ov.Length; i++) if (ov[i] != nv[i]) { same = false; break; }
            if (same) return;
            Action apply = delegate { for (int r = 0; r < h; r++) Buffer.BlockCopy(nv, r * w * 4, target, ((y + r) * GN + x) * 4, w * 4); };
            Action revert = delegate { for (int r = 0; r < h; r++) Buffer.BlockCopy(ov, r * w * 4, target, ((y + r) * GN + x) * 4, w * 4); };
            apply(); Rec(revert, apply);
        }
        public void PaintRect(int x, int y, int w, int h, byte[] data, bool limitsToo)
        {
            RawArray g = Grid; if (g == null) throw new UserError("this save has no fertility grid");
            if (x < 0 || y < 0 || w <= 0 || h <= 0 || x + w > GN || y + h > GN || data.Length != w * h * 4) throw new UserError("bad paint rectangle");
            SetRect(g.Data, x, y, w, h, data); RawArray l = Limits; if (limitsToo && l != null) SetRect(l.Data, x, y, w, h, data);
        }

        // soft membership of a cell in a region (Voronoi on region centres with a feathered edge; rich-mask must agree)
        double RegionWeight(double[][] centers, int region, bool regionRich, byte[] src, int col, int row, double feather)
        {
            if (region < 0) return 1;
            bool cellRich = src[(row * GN + col) * 4 + 3] > 0; if (cellRich != regionRich) return 0;
            double x = WX(col), y = WX(row); double dm = Dist(x, y, centers[region][0], centers[region][1]), dO = double.MaxValue;
            for (int i = 0; i < centers.Length; i++) { if (i == region) continue; double d = Dist(x, y, centers[i][0], centers[i][1]); if (d < dO) dO = d; }
            return SS((dO - dm) / feather);
        }
        static double LineF(byte[] s, int c, int col, int row)
        {
            int v = s[(row * GN + col) * 4 + c]; int mx = 1;
            for (int y = row - 2; y <= row + 2; y++) for (int x = col - 2; x <= col + 2; x++) { if (x < 0 || y < 0 || x >= GN || y >= GN) continue; int q = s[(y * GN + x) * 4 + c]; if (q > mx) mx = q; }
            return (double)v / mx;
        }
        double[][] Centers() { List<List<Prop>> rs = Regions; double[][] c = new double[rs.Count][]; for (int i = 0; i < rs.Count; i++) c[i] = V(rs[i], "Center"); return c; }
        bool RegionIsRich(int r) { if (r < 0) return false; foreach (string t in Names(Regions[r], "regionTags")) if (Gvas.Clean(t) == "strength_Fertility") return true; return false; }

        // mode: rich | poor | amplify | scale | blob | level
        public string SoilOp(Req q)
        {
            RawArray g = Grid; if (g == null) throw new UserError("this save has no fertility grid");
            string mode = q.Str("mode", ""); int region = q.Int("region", -1); double cx = q.Num("x", 0), cy = q.Num("y", 0), radius = q.Num("radius", 0);
            byte[] src = (byte[])g.Data.Clone(); byte[] dst = (byte[])g.Data.Clone(); double[][] centers = Centers(); bool rich = RegionIsRich(region); int changed = 0;
            int c0 = 0, c1 = GN - 1, r0 = 0, r1 = GN - 1;
            if (radius > 0) { c0 = Col(cx - radius * 1.6); c1 = Col(cx + radius * 1.6); r0 = Col(cy - radius * 1.6); r1 = Col(cy + radius * 1.6); }
            double[] mul = { q.Num("m0", 1), q.Num("m1", 1), q.Num("m2", 1) }; int mask = q.Int("mask", 7); double peak = q.Num("peak", 235), gamma = q.Num("gamma", 1.6);
            double[] peaks = { 1, 1, 1 };
            if (mode == "amplify")
            {
                // natural high-water mark per crop inside the area (99th percentile)
                for (int c = 0; c < 3; c++)
                {
                    int[] hist = new int[256]; int n = 0;
                    for (int row = r0; row <= r1; row++) for (int col = c0; col <= c1; col++) { if (radius > 0 && Dist(WX(col), WX(row), cx, cy) > radius) continue; if (RegionWeight(centers, region, rich, src, col, row, 8000) <= 0) continue; hist[src[(row * GN + col) * 4 + c]]++; n++; }
                    int acc = 0, p = 255; for (int v = 255; v >= 0; v--) { acc += hist[v]; if (acc >= n * 0.01) { p = v; break; } }
                    peaks[c] = Math.Max(40, p);
                }
            }
            for (int row = r0; row <= r1; row++) for (int col = c0; col <= c1; col++)
            {
                double w = RegionWeight(centers, region, rich, src, col, row, 8000); if (w <= 0) continue;
                if (radius > 0) { double d = Dist(WX(col), WX(row), cx, cy); if (mode == "blob") w *= Math.Exp(-d * d / (2 * radius * radius / 4)); else w *= 1 - SS((d - radius * 0.75) / (radius * 0.25)); if (w <= 0.002) continue; }
                int o = (row * GN + col) * 4; bool any = false;
                for (int c = 0; c < 3; c++)
                {
                    double v = src[o + c], nv = v;
                    switch (mode)
                    {
                        case "rich": nv = v + 89 * w * LineF(src, c, col, row); break;
                        case "poor": nv = v - 89 * w; break;
                        case "amplify": { double t = peak * Math.Pow(Math.Min(1.1, v / peaks[c]), gamma); if (t > v) nv = v + w * (t - v); break; }
                        case "scale": nv = v + w * (v * mul[c] - v); break;
                        case "blob": if ((mask & (1 << c)) != 0 && peak > v) nv = v + (peak - v) * w * LineF(src, c, col, row); break;
                        case "level": if ((mask & (1 << c)) != 0) nv = v + (peak - v) * w * LineF(src, c, col, row); break;
                        default: throw new UserError("unknown soil mode");
                    }
                    byte b = Cl(nv); if (b != src[o + c]) { dst[o + c] = b; any = true; }
                }
                if (mode == "rich" && w > 0.5 && dst[o + 3] != 89) { dst[o + 3] = 89; any = true; }
                if (mode == "poor" && w > 0.5 && dst[o + 3] != 0) { dst[o + 3] = 0; any = true; }
                if (any) changed++;
            }
            int bw = c1 - c0 + 1, bh = r1 - r0 + 1; byte[] rect = new byte[bw * bh * 4];
            for (int r = 0; r < bh; r++) Buffer.BlockCopy(dst, ((r0 + r) * GN + c0) * 4, rect, r * bw * 4, bw * 4);
            PaintRect(c0, r0, bw, bh, rect, true);
            if (mode == "rich" && region >= 0) SetRegionTag(region, "strength_Fertility", true);
            if (mode == "poor" && region >= 0) SetRegionTag(region, "strength_Fertility", false);
            return changed + " cells (" + (changed * 6.25 / 10000).ToString("0.#", CI) + " ha)";
        }

        // ---------------- analysis ----------------
        public string AnalysisJson()
        {
            RawArray g = Grid; JW w = new JW(); w.Obj(); List<List<Prop>> rs = Regions; double[][] centers = Centers();
            if (g != null)
            {
                int R = rs.Count; int[][][] hist = new int[R][][]; long[] cells = new long[R]; for (int i = 0; i < R; i++) { hist[i] = new int[3][]; for (int c = 0; c < 3; c++) hist[i][c] = new int[16]; }
                byte[] d = g.Data; int[] owner = new int[(GN / 2) * (GN / 2)];
                for (int row = 0; row < GN; row += 2) for (int col = 0; col < GN; col += 2) { int r = RegionAt(WX(col), WX(row)); owner[(row / 2) * (GN / 2) + col / 2] = r; if (r < 0) continue; cells[r] += 4; int o = (row * GN + col) * 4; for (int c = 0; c < 3; c++) hist[r][c][d[o + c] >> 4] += 4; }
                // best 80 m window per crop per region (integral images)
                int W = GN + 1; long[][] integ = new long[3][]; for (int c = 0; c < 3; c++) { long[] t = new long[W * W]; for (int y = 1; y <= GN; y++) { long rowSum = 0; for (int x = 1; x <= GN; x++) { rowSum += d[((y - 1) * GN + (x - 1)) * 4 + c]; t[y * W + x] = t[(y - 1) * W + x] + rowSum; } } integ[c] = t; }
                int win = 32; double[][] best = new double[R][]; for (int i = 0; i < R; i++) best[i] = new double[9];
                for (int row = win / 2; row < GN - win / 2; row += 4) for (int col = win / 2; col < GN - win / 2; col += 4)
                {
                    int r = owner[(row / 2) * (GN / 2) + col / 2]; if (r < 0) continue; int x0 = col - win / 2, y0 = row - win / 2, x1 = x0 + win, y1 = y0 + win;
                    for (int c = 0; c < 3; c++) { long s = integ[c][y1 * W + x1] - integ[c][y0 * W + x1] - integ[c][y1 * W + x0] + integ[c][y0 * W + x0]; double m = (double)s / (win * win); if (m > best[r][c * 3]) { best[r][c * 3] = m; best[r][c * 3 + 1] = WX(col); best[r][c * 3 + 2] = WX(row); } }
                }
                w.Key("regions").Arr();
                for (int i = 0; i < R; i++)
                {
                    w.Obj().P("i", i).PN("ha", cells[i] * 6.25 / 10000.0, 1).Key("hist").Arr(); for (int c = 0; c < 3; c++) { w.Arr(); for (int k = 0; k < 16; k++) w.Val((long)hist[i][c][k]); w.EndArr(); }
                    w.EndArr().Key("best").Arr(); for (int c = 0; c < 3; c++) w.Arr().Num(best[i][c * 3], 0).Num(best[i][c * 3 + 1], 0).Num(best[i][c * 3 + 2], 0).EndArr(); w.EndArr().End();
                }
                w.EndArr();
            }
            w.End(); return w.ToString();
        }

        // ---------------- terrain (approximate, from saved positions) ----------------
        public const int TN = 256; const double TCell = 1000.0;
        class TerrainModel { public float[] H = new float[TN * TN]; public byte[] Conf = new byte[TN * TN]; public int Samples; }
        TerrainModel terrain;
        static int TIx(double w) { int c = (int)Math.Floor((w + Half) / TCell); return c < 0 ? 0 : (c >= TN ? TN - 1 : c); }
        void AddSample(double[] sum, int[] cnt, double[] v) { if (!Sane(v) || v[2] == 0 || Math.Abs(v[0]) > Half || Math.Abs(v[1]) > Half || Math.Abs(v[2]) > 60000 || double.IsNaN(v[2])) return; int i = TIx(v[1]) * TN + TIx(v[0]); sum[i] += v[2]; cnt[i]++; }
        void AddSamples(double[] sum, int[] cnt, object rawArr) { RawArray a = rawArr as RawArray; if (a == null || a.ElemSize != 24) return; for (int k = 0; k < a.Count; k++) AddSample(sum, cnt, new double[] { BitConverter.ToDouble(a.Data, k * 24), BitConverter.ToDouble(a.Data, k * 24 + 8), BitConverter.ToDouble(a.Data, k * 24 + 16) }); }
        TerrainModel Terrain()
        {
            if (terrain != null) return terrain;
            TerrainModel t = new TerrainModel(); double[] sum = new double[TN * TN]; int[] cnt = new int[TN * TN];
            foreach (List<Prop> u in Units) { AddSample(sum, cnt, V(Sub(u, "transf"), "Translation")); foreach (List<Prop> pp in SubArr(u, "Path")) AddSample(sum, cnt, V(pp, "Pos")); }
            foreach (List<Prop> b in Buildings) { AddSample(sum, cnt, V(Sub(b, "transf"), "Translation")); AddSamples(sum, cnt, Gvas.Val(b, "FieldPoints")); }
            foreach (List<Prop> n in Nodes) { string ty = EnumShort(S(n, "nodeType")); if (ty == "Fish" || ty == "Eel") continue; foreach (List<Prop> c in SubArr(n, "savedResources")) AddSample(sum, cnt, V(Sub(c, "transf"), "Translation")); }
            foreach (List<Prop> r in Items("savedRoads")) { List<Prop> pos = Sub(Sub(r, "Curves"), "position"); if (pos != null) foreach (List<Prop> pt in SubArr(pos, "Points")) AddSample(sum, cnt, V(pt, "OutVal")); }
            foreach (List<Prop> q in Squads) AddSample(sum, cnt, V(q, "Center"));
            bool[] known = new bool[TN * TN]; int[] dist = new int[TN * TN];
            for (int i = 0; i < TN * TN; i++) { if (cnt[i] > 0) { t.H[i] = (float)(sum[i] / cnt[i]); known[i] = true; t.Samples += cnt[i]; } else dist[i] = 9999; }
            for (int pass = 1; pass <= 60; pass++)
            {
                List<int> fill = new List<int>(); List<float> vals = new List<float>();
                for (int y = 0; y < TN; y++) for (int x = 0; x < TN; x++)
                {
                    int i = y * TN + x; if (known[i]) continue; double s = 0; int n = 0;
                    for (int dy = -1; dy <= 1; dy++) for (int dx = -1; dx <= 1; dx++) { int xx = x + dx, yy = y + dy; if (xx < 0 || yy < 0 || xx >= TN || yy >= TN) continue; int j = yy * TN + xx; if (known[j]) { s += t.H[j]; n++; } }
                    if (n > 0) { fill.Add(i); vals.Add((float)(s / n)); }
                }
                if (fill.Count == 0) break;
                for (int k = 0; k < fill.Count; k++) { t.H[fill[k]] = vals[k]; known[fill[k]] = true; dist[fill[k]] = pass; }
            }
            // smooth filled cells a little so hillshade is not blocky
            for (int it = 0; it < 2; it++) { float[] h2 = (float[])t.H.Clone(); for (int y = 1; y < TN - 1; y++) for (int x = 1; x < TN - 1; x++) { int i = y * TN + x; if (!known[i] || dist[i] == 0) continue; h2[i] = (t.H[i] * 4 + t.H[i - 1] + t.H[i + 1] + t.H[i - TN] + t.H[i + TN]) / 8; } t.H = h2; }
            for (int i = 0; i < TN * TN; i++) t.Conf[i] = known[i] ? (byte)Math.Max(1, 255 - dist[i] * 8) : (byte)0;
            terrain = t; return t;
        }
        public double EstZ(double x, double y, out int conf)
        {
            TerrainModel t = Terrain(); double fx = (x + Half) / TCell - 0.5, fy = (y + Half) / TCell - 0.5; int x0 = (int)Math.Floor(fx), y0 = (int)Math.Floor(fy); double ax = fx - x0, ay = fy - y0;
            double s = 0, wsum = 0; conf = 0;
            for (int dy = 0; dy <= 1; dy++) for (int dx = 0; dx <= 1; dx++) { int xx = Math.Max(0, Math.Min(TN - 1, x0 + dx)), yy = Math.Max(0, Math.Min(TN - 1, y0 + dy)); int i = yy * TN + xx; if (t.Conf[i] == 0) continue; double w = (dx == 0 ? 1 - ax : ax) * (dy == 0 ? 1 - ay : ay) + 1e-6; s += t.H[i] * w; wsum += w; conf = Math.Max(conf, t.Conf[i]); }
            return wsum > 0 ? s / wsum : 0;
        }
        public double TerrainDelta(double x0, double y0, double x1, double y1) { int c0, c1; double a = EstZ(x0, y0, out c0), b = EstZ(x1, y1, out c1); return c0 > 0 && c1 > 0 ? b - a : 0; }
        public byte[] TerrainBytes() { TerrainModel t = Terrain(); byte[] r = new byte[TN * TN * 5]; Buffer.BlockCopy(t.H, 0, r, 0, TN * TN * 4); Buffer.BlockCopy(t.Conf, 0, r, TN * TN * 4, TN * TN); return r; }

        // soil cost of a footprint: mean of the best crop value (0..255) within radius; -1 when a masked line (road/stream) or the wrong side of a rich mask is inside
        public double SoilCost(double x, double y, double radius, bool regionRich)
        {
            RawArray g = Grid; if (g == null) return 0; byte[] d = g.Data; int c0 = Col(x), r0 = Col(y), R = Math.Max(1, (int)(radius / Cell)); double s = 0; int n = 0;
            for (int dy = -R; dy <= R; dy += 2) for (int dx = -R; dx <= R; dx += 2)
            {
                if (dx * dx + dy * dy > R * R) continue; int col = c0 + dx, row = r0 + dy; if (col < 2 || row < 2 || col >= GN - 2 || row >= GN - 2) return -1; int o = (row * GN + col) * 4;
                if ((d[o + 3] > 0) != regionRich) return -1; int v = d[o + 2]; int mx = 0; for (int yy = -4; yy <= 4; yy += 4) for (int xx = -4; xx <= 4; xx += 4) { int qq = d[((row + yy < 0 ? 0 : (row + yy >= GN ? GN - 1 : row + yy)) * GN + (col + xx < 0 ? 0 : (col + xx >= GN ? GN - 1 : col + xx))) * 4 + 2]; if (qq > mx) mx = qq; }
                if (v < 0.45 * mx) return -1; s += Math.Max(d[o], Math.Max(d[o + 1], d[o + 2])); n++;
            }
            return n == 0 ? -1 : s / n;
        }
    }
}
