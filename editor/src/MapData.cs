// Domesday - what the game bridge surveyed for a map: roads, rivers, heights, and a top-down photo cut into a tile pyramid.
using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Globalization;
using System.IO;
using System.Text;
using System.Web.Script.Serialization;

namespace Domesday
{
    public class SurveyLine
    {
        public double[] P;   // x0,y0,x1,y1,...
        public double[] W;   // width in cm at each point
        public double MinX, MinY, MaxX, MaxY, MaxW;
        public int Count { get { return P.Length / 2; } }
    }

    public class Survey
    {
        public string Level; public long Stamp; public bool Failed;
        public List<SurveyLine> Roads = new List<SurveyLine>(), Rivers = new List<SurveyLine>(), Lakes = new List<SurveyLine>();
        public int HN; public double HMinX, HMinY, HStep; public short[] H;
        public string Json;   // as the bridge wrote it, without the bulky height samples
    }

    public static class MapData
    {
        public static string AppDir; static readonly CultureInfo CI = CultureInfo.InvariantCulture;
        static Dictionary<string, Survey> cache = new Dictionary<string, Survey>();
        const int TilePx = 512;

        public static string SafeLevel(string level) { string safe = ""; foreach (char c in level ?? "") if (char.IsLetterOrDigit(c) || c == '_' || c == '-') safe += c; if (safe.Length == 0) throw new UserError("no map name given"); return safe; }
        public static string Dir(string level) { return Path.Combine(AppDir, "data", "maps", SafeLevel(level)); }
        static JavaScriptSerializer Js() { JavaScriptSerializer js = new JavaScriptSerializer(); js.MaxJsonLength = int.MaxValue; return js; }
        static double D(object o) { return Convert.ToDouble(o, CI); }
        static object[] A(object o) { object[] a = o as object[]; if (a != null) return a; System.Collections.ArrayList al = o as System.Collections.ArrayList; return al != null ? al.ToArray() : new object[0]; }

        // ---------------- survey ----------------
        public static Survey Get(string level)
        {
            if (string.IsNullOrEmpty(level)) return null; string safe; try { safe = SafeLevel(level); } catch { return null; }
            string f = Path.Combine(Dir(safe), "survey.json"); if (!File.Exists(f)) { cache.Remove(safe); return null; }
            long stamp = File.GetLastWriteTimeUtc(f).Ticks; Survey s;
            if (cache.TryGetValue(safe, out s) && s.Stamp == stamp) return s.Failed ? null : s;
            try { s = Parse(File.ReadAllText(f)); } catch { s = new Survey(); s.Failed = true; }
            s.Stamp = stamp; s.Level = safe; cache[safe] = s; return s.Failed ? null : s;
        }

        static void Lines(Dictionary<string, object> d, string key, List<SurveyLine> into)
        {
            if (!d.ContainsKey(key) || d[key] == null) return;
            foreach (object o in A(d[key]))
            {
                Dictionary<string, object> it = o as Dictionary<string, object>; if (it == null || !it.ContainsKey("pts")) continue; object[] pts = A(it["pts"]); if (pts.Length < 2) continue;
                SurveyLine l = new SurveyLine(); int n = pts.Length; l.P = new double[n * 2]; l.W = new double[n]; l.MinX = l.MinY = double.MaxValue; l.MaxX = l.MaxY = double.MinValue;
                object w; it.TryGetValue("w", out w); object[] wa = (w is object[] || w is System.Collections.ArrayList) ? A(w) : null; double w0 = (w != null && wa == null) ? D(w) : 0;
                for (int i = 0; i < n; i++)
                {
                    object[] p = A(pts[i]); double x = p.Length > 0 ? D(p[0]) : 0, y = p.Length > 1 ? D(p[1]) : 0; l.P[i * 2] = x; l.P[i * 2 + 1] = y;
                    l.W[i] = wa != null && wa.Length > 0 ? D(wa[Math.Min(i, wa.Length - 1)]) : w0; if (l.W[i] > l.MaxW) l.MaxW = l.W[i];
                    if (x < l.MinX) l.MinX = x; if (x > l.MaxX) l.MaxX = x; if (y < l.MinY) l.MinY = y; if (y > l.MaxY) l.MaxY = y;
                }
                into.Add(l);
            }
        }

        static Survey Parse(string text)
        {
            Dictionary<string, object> d = Js().DeserializeObject(text) as Dictionary<string, object>; if (d == null) throw new InvalidDataException("survey is not an object");
            Survey s = new Survey();
            Lines(d, "roads", s.Roads); Lines(d, "built", s.Roads); Lines(d, "rivers", s.Rivers); Lines(d, "lakes", s.Lakes);
            Dictionary<string, object> h = d.ContainsKey("height") ? d["height"] as Dictionary<string, object> : null;
            if (h != null && h.ContainsKey("z") && h.ContainsKey("n"))
            {
                int n = (int)D(h["n"]); object[] z = A(h["z"]);
                if (n > 1 && z.Length >= n * n)
                {
                    s.HN = n; s.HMinX = h.ContainsKey("minX") ? D(h["minX"]) : 0; s.HMinY = h.ContainsKey("minY") ? D(h["minY"]) : 0; s.HStep = h.ContainsKey("step") ? D(h["step"]) : 1; s.H = new short[n * n];
                    for (int i = 0; i < n * n; i++) { double v = z[i] == null ? 0 : D(z[i]); s.H[i] = (short)Math.Max(short.MinValue, Math.Min(short.MaxValue, Math.Round(v))); }
                }
            }
            s.Json = StripHeights(text);
            return s;
        }
        // the height samples are served separately as binary; cut them out of the JSON text without touching the rest
        static string StripHeights(string text)
        {
            int hi = text.IndexOf("\"height\""); if (hi < 0) return text; int zi = text.IndexOf("\"z\"", hi); if (zi < 0) return text;
            int open = text.IndexOf('[', zi); if (open < 0) return text; for (int k = zi + 3; k < open; k++) if (text[k] != ':' && !char.IsWhiteSpace(text[k])) return text;
            int close = text.IndexOf(']', open); if (close < 0) return text;
            int from = zi, to = close + 1; int after = to; while (after < text.Length && char.IsWhiteSpace(text[after])) after++;
            if (after < text.Length && text[after] == ',') to = after + 1;
            else { int before = from - 1; while (before >= 0 && char.IsWhiteSpace(text[before])) before--; if (before >= 0 && text[before] == ',') from = before; }
            return text.Substring(0, from) + text.Substring(to);
        }

        public static string MapDataJson(string level)
        {
            string safe = SafeLevel(level); Survey s = Get(safe); string of = Path.Combine(Dir(safe), "ortho.json"); string ortho = null;
            if (File.Exists(of)) { try { ortho = File.ReadAllText(of); Js().DeserializeObject(ortho); } catch { ortho = null; } }
            return "{\"survey\":" + (s == null ? "null" : s.Json) + ",\"ortho\":" + (ortho ?? "null") + "}";
        }
        public static byte[] HeightBytes(string level) { Survey s = Get(level); if (s == null || s.H == null) return null; byte[] b = new byte[s.H.Length * 2]; Buffer.BlockCopy(s.H, 0, b, 0, b.Length); return b; }
        public static string TilePath(string level, int z, int x, int y) { return Path.Combine(Dir(level), "ortho", z.ToString(CI), x.ToString(CI) + "_" + y.ToString(CI) + ".jpg"); }

        // ---------------- geometry ----------------
        static double SegDist(double x, double y, double ax, double ay, double bx, double by, out double t)
        {
            double dx = bx - ax, dy = by - ay, len2 = dx * dx + dy * dy; t = len2 <= 0 ? 0 : ((x - ax) * dx + (y - ay) * dy) / len2; t = t < 0 ? 0 : (t > 1 ? 1 : t);
            double px = ax + t * dx, py = ay + t * dy; return Math.Sqrt((px - x) * (px - x) + (py - y) * (py - y));
        }
        static bool Far(SurveyLine l, double x, double y, double reach) { return x < l.MinX - reach || x > l.MaxX + reach || y < l.MinY - reach || y > l.MaxY + reach; }
        static bool Inside(SurveyLine poly, double x, double y)
        {
            bool c = false; int n = poly.Count;
            for (int i = 0, j = n - 1; i < n; j = i++) { double xi = poly.P[i * 2], yi = poly.P[i * 2 + 1], xj = poly.P[j * 2], yj = poly.P[j * 2 + 1]; if ((yi > y) != (yj > y) && x < (xj - xi) * (y - yi) / (yj - yi) + xi) c = !c; }
            return c;
        }
        // distance to the nearest river bank (0 on the water); MaxValue when the map has no rivers
        public static double RiverBankDist(Survey s, double x, double y)
        {
            double best = double.MaxValue;
            foreach (SurveyLine l in s.Rivers)
            {
                if (best < 1e12 && Far(l, x, y, best + l.MaxW / 2)) continue;
                for (int i = 0; i + 1 < l.Count; i++) { double t, d = SegDist(x, y, l.P[i * 2], l.P[i * 2 + 1], l.P[i * 2 + 2], l.P[i * 2 + 3], out t); double e = Math.Max(0, d - (l.W[i] + (l.W[i + 1] - l.W[i]) * t) / 2); if (e < best) best = e; }
            }
            return best;
        }
        // the closest point on a river's centre line; returns its distance, or MaxValue when the map has no rivers
        public static double NearestRiver(Survey s, double x, double y, out double px, out double py)
        {
            double best = double.MaxValue; px = x; py = y;
            foreach (SurveyLine l in s.Rivers)
                for (int i = 0; i + 1 < l.Count; i++)
                {
                    double ax = l.P[i * 2], ay = l.P[i * 2 + 1], bx = l.P[i * 2 + 2], by = l.P[i * 2 + 3], t, d = SegDist(x, y, ax, ay, bx, by, out t);
                    double qx = ax + (bx - ax) * t, qy = ay + (by - ay) * t; if (Math.Abs(qx) > 120000 || Math.Abs(qy) > 120000) continue;
                    if (d < best) { best = d; px = qx; py = qy; }
                }
            return best;
        }
        // water: inside a lake, or closer to a river than half its width plus 15 m
        public static bool InWater(Survey s, double x, double y)
        {
            foreach (SurveyLine l in s.Lakes) if (!Far(l, x, y, 0) && Inside(l, x, y)) return true;
            return RiverBankDist(s, x, y) < 1500;
        }
        // distance to the nearest water edge of any kind
        public static double WaterDist(Survey s, double x, double y)
        {
            double best = RiverBankDist(s, x, y);
            foreach (SurveyLine l in s.Lakes)
            {
                if (!Far(l, x, y, 0) && Inside(l, x, y)) return 0; int n = l.Count;
                for (int i = 0, j = n - 1; i < n; j = i++) { double t, d = SegDist(x, y, l.P[j * 2], l.P[j * 2 + 1], l.P[i * 2], l.P[i * 2 + 1], out t); if (d < best) best = d; }
            }
            return best;
        }
        // distance to the centre line of the nearest surveyed road
        public static double RoadDist(Survey s, double x, double y)
        {
            double best = double.MaxValue;
            foreach (SurveyLine l in s.Roads)
            {
                if (best < 1e12 && Far(l, x, y, best)) continue;
                for (int i = 0; i + 1 < l.Count; i++) { double t, d = SegDist(x, y, l.P[i * 2], l.P[i * 2 + 1], l.P[i * 2 + 2], l.P[i * 2 + 3], out t); if (d < best) best = d; }
            }
            return best;
        }
        public static double Height(Survey s, double x, double y)
        {
            if (s.H == null) return double.NaN; double fx = (x - s.HMinX) / s.HStep, fy = (y - s.HMinY) / s.HStep; int n = s.HN;
            if (fx < 0 || fy < 0 || fx > n - 1 || fy > n - 1) return double.NaN;
            int x0 = Math.Min(n - 2, (int)fx), y0 = Math.Min(n - 2, (int)fy); double ax = fx - x0, ay = fy - y0;
            return s.H[y0 * n + x0] * (1 - ax) * (1 - ay) + s.H[y0 * n + x0 + 1] * ax * (1 - ay) + s.H[(y0 + 1) * n + x0] * (1 - ax) * ay + s.H[(y0 + 1) * n + x0 + 1] * ax * ay;
        }
        // rise over run (0.1 = a ten percent grade)
        public static double Slope(Survey s, double x, double y)
        {
            if (s.H == null) return double.NaN; double st = s.HStep; double a = Height(s, x - st, y), b = Height(s, x + st, y), c = Height(s, x, y - st), d = Height(s, x, y + st);
            if (double.IsNaN(a) || double.IsNaN(b) || double.IsNaN(c) || double.IsNaN(d)) return double.NaN;
            return Math.Sqrt((b - a) * (b - a) + (d - c) * (d - c)) / (2 * st);
        }

        // ---------------- import from the bridge ----------------
        class SrcTile { public string File; public double MinX, MinY, MaxX, MaxY; }

        public static string Import(string level)
        {
            string safe = SafeLevel(level); string bridge = GameLink.BridgeDir(); if (bridge == null) throw new UserError("the Manor Lords folder was not found");
            string src = Path.Combine(bridge, "data", "survey", safe), dst = Dir(safe); string sj = Path.Combine(src, "survey.json"), cj = Path.Combine(src, "capture.json");
            bool hasSurvey = File.Exists(sj), hasCap = File.Exists(cj);
            if (!hasSurvey && !hasCap) throw new UserError("the game has not written a survey for " + safe + " yet");
            Directory.CreateDirectory(dst); StringBuilder msg = new StringBuilder();
            if (hasSurvey)
            {
                string text = File.ReadAllText(sj); Survey s = Parse(text); File.WriteAllText(Path.Combine(dst, "survey.json"), text, new UTF8Encoding(false)); cache.Remove(safe);
                msg.Append("Survey: " + s.Roads.Count + " roads, " + s.Rivers.Count + " rivers" + (s.H != null ? ", " + s.HN + "x" + s.HN + " heights" : "") + ". ");
            }
            string ortho = null;
            if (hasCap) { int tiles; ortho = BuildOrtho(src, dst, out tiles); msg.Append("Photo map: " + tiles + " tiles written."); }
            JW w = new JW(); w.Obj().P("ok", true).P("level", safe).P("msg", msg.ToString().Trim()).P("survey", hasSurvey).Key("ortho"); if (ortho != null) w.Raw(ortho); else w.Null(); w.End(); return w.ToString();
        }

        // source tile as a 24-bit bitmap whose +x is world +X and +y is world +Y, alpha dropped and brightness gain applied
        static Bitmap LoadCanonical(string path, bool swap, bool flipX, bool flipY, double gain)
        {
            byte[] lut = new byte[256]; for (int i = 0; i < 256; i++) lut[i] = (byte)Math.Max(0, Math.Min(255, Math.Round(i * gain)));
            Bitmap dst;
            using (Bitmap src = new Bitmap(path))
            {
                int w = src.Width, h = src.Height; dst = new Bitmap(w, h, PixelFormat.Format24bppRgb);
                BitmapData sd = src.LockBits(new Rectangle(0, 0, w, h), ImageLockMode.ReadOnly, PixelFormat.Format32bppArgb), dd = dst.LockBits(new Rectangle(0, 0, w, h), ImageLockMode.WriteOnly, PixelFormat.Format24bppRgb);
                try
                {
                    byte[] srow = new byte[w * 4], drow = new byte[w * 3];
                    for (int y = 0; y < h; y++)
                    {
                        System.Runtime.InteropServices.Marshal.Copy(new IntPtr(sd.Scan0.ToInt64() + (long)y * sd.Stride), srow, 0, srow.Length);
                        for (int x = 0, si = 0, di = 0; x < w; x++, si += 4, di += 3) { drow[di] = lut[srow[si]]; drow[di + 1] = lut[srow[si + 1]]; drow[di + 2] = lut[srow[si + 2]]; }
                        System.Runtime.InteropServices.Marshal.Copy(drow, 0, new IntPtr(dd.Scan0.ToInt64() + (long)y * dd.Stride), drow.Length);
                    }
                }
                finally { src.UnlockBits(sd); dst.UnlockBits(dd); }
            }
            if (swap) dst.RotateFlip(RotateFlipType.Rotate90FlipX);   // transpose
            if (flipX) dst.RotateFlip(RotateFlipType.RotateNoneFlipX);
            if (flipY) dst.RotateFlip(RotateFlipType.RotateNoneFlipY);
            return dst;
        }
        static void Quality(Graphics g) { g.InterpolationMode = InterpolationMode.HighQualityBicubic; g.PixelOffsetMode = PixelOffsetMode.Half; g.CompositingMode = CompositingMode.SourceCopy; g.CompositingQuality = CompositingQuality.HighQuality; g.SmoothingMode = SmoothingMode.None; }
        static void SaveJpeg(Bitmap b, string path)
        {
            ImageCodecInfo codec = null; foreach (ImageCodecInfo c in ImageCodecInfo.GetImageEncoders()) if (c.MimeType == "image/jpeg") codec = c;
            Directory.CreateDirectory(Path.GetDirectoryName(path));
            using (EncoderParameters ep = new EncoderParameters(1)) { ep.Param[0] = new EncoderParameter(System.Drawing.Imaging.Encoder.Quality, 88L); b.Save(path, codec, ep); }
        }

        static string BuildOrtho(string src, string dst, out int written)
        {
            Dictionary<string, object> cap = Js().DeserializeObject(File.ReadAllText(Path.Combine(src, "capture.json"))) as Dictionary<string, object>; if (cap == null || !cap.ContainsKey("tiles")) throw new UserError("capture.json has no tiles");
            bool flipX = cap.ContainsKey("flipX") && Convert.ToBoolean(cap["flipX"], CI), flipY = cap.ContainsKey("flipY") && Convert.ToBoolean(cap["flipY"], CI), swap = cap.ContainsKey("swapXY") && Convert.ToBoolean(cap["swapXY"], CI);
            double gain = cap.ContainsKey("gain") && cap["gain"] != null ? D(cap["gain"]) : 1.9; double px = cap.ContainsKey("px") && cap["px"] != null ? D(cap["px"]) : 0;
            List<SrcTile> tiles = new List<SrcTile>(); double minX = double.MaxValue, minY = double.MaxValue, maxX = double.MinValue, maxY = double.MinValue, upp = double.MaxValue;
            foreach (object o in A(cap["tiles"]))
            {
                Dictionary<string, object> t = o as Dictionary<string, object>; if (t == null) continue; SrcTile st = new SrcTile(); st.File = Path.Combine(src, Path.GetFileName(Convert.ToString(t["file"], CI)));
                st.MinX = D(t["minX"]); st.MinY = D(t["minY"]); st.MaxX = D(t["maxX"]); st.MaxY = D(t["maxY"]); if (!File.Exists(st.File) || st.MaxX <= st.MinX || st.MaxY <= st.MinY) continue;
                tiles.Add(st); minX = Math.Min(minX, st.MinX); minY = Math.Min(minY, st.MinY); maxX = Math.Max(maxX, st.MaxX); maxY = Math.Max(maxY, st.MaxY);
                if (px <= 0) using (Image im = Image.FromFile(st.File)) px = swap ? im.Height : im.Width;
                upp = Math.Min(upp, (st.MaxX - st.MinX) / px);
            }
            if (tiles.Count == 0) throw new UserError("none of the captured image tiles could be found");
            double side = Math.Max(maxX - minX, maxY - minY); int top = (int)Math.Round(Math.Log(side / upp / TilePx, 2)); top = Math.Max(0, Math.Min(6, top));
            string outDir = Path.Combine(dst, "ortho"), work = Path.Combine(dst, "ortho_new"); if (Directory.Exists(work)) Directory.Delete(work, true); Directory.CreateDirectory(work); written = 0;

            // finest level straight from the captured tiles, a few of which are kept decoded at a time
            Dictionary<string, Bitmap> open = new Dictionary<string, Bitmap>(); List<string> order = new List<string>();
            try
            {
                int n = 1 << top; double tw = side / n;
                using (ImageAttributes ia = new ImageAttributes())
                {
                    ia.SetWrapMode(WrapMode.TileFlipXY);
                    for (int ty = 0; ty < n; ty++) for (int tx = 0; tx < n; tx++)
                    {
                        double wx0 = minX + tx * tw, wy0 = minY + ty * tw, wx1 = wx0 + tw, wy1 = wy0 + tw; Bitmap bmp = null; Graphics g = null;
                        try
                        {
                            foreach (SrcTile st in tiles)
                            {
                                double ix0 = Math.Max(wx0, st.MinX), iy0 = Math.Max(wy0, st.MinY), ix1 = Math.Min(wx1, st.MaxX), iy1 = Math.Min(wy1, st.MaxY); if (ix1 - ix0 <= tw * 1e-6 || iy1 - iy0 <= tw * 1e-6) continue;
                                Bitmap sb; if (!open.TryGetValue(st.File, out sb)) { while (order.Count >= 5) { open[order[0]].Dispose(); open.Remove(order[0]); order.RemoveAt(0); } sb = LoadCanonical(st.File, swap, flipX, flipY, gain); open[st.File] = sb; order.Add(st.File); }
                                if (bmp == null) { bmp = new Bitmap(TilePx, TilePx, PixelFormat.Format24bppRgb); g = Graphics.FromImage(bmp); g.Clear(Color.Black); Quality(g); }
                                double sx = (ix0 - st.MinX) / (st.MaxX - st.MinX) * sb.Width, sy = (iy0 - st.MinY) / (st.MaxY - st.MinY) * sb.Height, sw = (ix1 - ix0) / (st.MaxX - st.MinX) * sb.Width, sh = (iy1 - iy0) / (st.MaxY - st.MinY) * sb.Height;
                                int dx0 = (int)Math.Floor((ix0 - wx0) / tw * TilePx + 1e-6), dy0 = (int)Math.Floor((iy0 - wy0) / tw * TilePx + 1e-6), dx1 = (int)Math.Ceiling((ix1 - wx0) / tw * TilePx - 1e-6), dy1 = (int)Math.Ceiling((iy1 - wy0) / tw * TilePx - 1e-6);
                                g.DrawImage(sb, new Rectangle(dx0, dy0, Math.Max(1, dx1 - dx0), Math.Max(1, dy1 - dy0)), (float)sx, (float)sy, (float)sw, (float)sh, GraphicsUnit.Pixel, ia);
                            }
                            if (bmp != null) { g.Dispose(); g = null; SaveJpeg(bmp, Path.Combine(work, top.ToString(CI), tx.ToString(CI) + "_" + ty.ToString(CI) + ".jpg")); written++; }
                        }
                        finally { if (g != null) g.Dispose(); if (bmp != null) bmp.Dispose(); }
                    }
                    // each coarser level from the four tiles beneath it
                    for (int z = top - 1; z >= 0; z--)
                    {
                        int m = 1 << z;
                        for (int ty = 0; ty < m; ty++) for (int tx = 0; tx < m; tx++)
                        {
                            Bitmap bmp = null; Graphics g = null;
                            try
                            {
                                for (int q = 0; q < 4; q++)
                                {
                                    int cx = tx * 2 + (q & 1), cy = ty * 2 + (q >> 1); string cf = Path.Combine(work, (z + 1).ToString(CI), cx.ToString(CI) + "_" + cy.ToString(CI) + ".jpg"); if (!File.Exists(cf)) continue;
                                    if (bmp == null) { bmp = new Bitmap(TilePx, TilePx, PixelFormat.Format24bppRgb); g = Graphics.FromImage(bmp); g.Clear(Color.Black); Quality(g); }
                                    using (Bitmap child = new Bitmap(cf)) g.DrawImage(child, new Rectangle((q & 1) * TilePx / 2, (q >> 1) * TilePx / 2, TilePx / 2, TilePx / 2), 0f, 0f, (float)child.Width, (float)child.Height, GraphicsUnit.Pixel, ia);
                                }
                                if (bmp != null) { g.Dispose(); g = null; SaveJpeg(bmp, Path.Combine(work, z.ToString(CI), tx.ToString(CI) + "_" + ty.ToString(CI) + ".jpg")); written++; }
                            }
                            finally { if (g != null) g.Dispose(); if (bmp != null) bmp.Dispose(); }
                        }
                    }
                }
            }
            finally { foreach (Bitmap b in open.Values) b.Dispose(); }
            if (Directory.Exists(outDir)) Directory.Delete(outDir, true); Directory.Move(work, outDir);
            JW w = new JW(); w.Obj().Key("bounds").Arr().Num(minX, 1).Num(minY, 1).Num(minX + side, 1).Num(minY + side, 1).EndArr().P("tile", TilePx).P("levels", top + 1).P("stamp", DateTime.UtcNow.Ticks / 10000000L).PN("gain", gain, 2).End();
            string json = w.ToString(); File.WriteAllText(Path.Combine(dst, "ortho.json"), json, new UTF8Encoding(false)); return json;
        }
    }
}
