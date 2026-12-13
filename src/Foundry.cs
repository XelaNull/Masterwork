// Domesday - save library, per-map site atlas, the "compose home region" solver, resource reshuffle, and the export pipeline.
using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Text;

namespace Domesday
{
    public class SlotInfo
    {
        public string Slot, Name, Level, Version; public DateTime SavedOn; public long Size; public long Stamp; public bool HasMain;
        public bool Deep; public int Day, Year; public List<double[]> Sites = new List<double[]>(); public List<string> SiteTypes = new List<string>(); public List<double[]> Roads = new List<double[]>(); public int Regions; public string Error;
    }

    public static class Library
    {
        public static string Dir; static Dictionary<string, SlotInfo> cache = new Dictionary<string, SlotInfo>();
        static readonly CultureInfo CI = CultureInfo.InvariantCulture;

        public static List<SlotInfo> Scan(bool deep)
        {
            List<SlotInfo> res = new List<SlotInfo>(); if (!Directory.Exists(Dir)) return res;
            foreach (string f in Directory.GetFiles(Dir, "*_descr.sav"))
            {
                string slot = Path.GetFileName(f); slot = slot.Substring(0, slot.Length - "_descr.sav".Length); string main = Path.Combine(Dir, slot + ".sav");
                long stamp = File.GetLastWriteTimeUtc(f).Ticks ^ (File.Exists(main) ? File.GetLastWriteTimeUtc(main).Ticks : 0);
                SlotInfo s; if (!cache.TryGetValue(slot, out s) || s.Stamp != stamp) { s = new SlotInfo(); s.Slot = slot; s.Stamp = stamp; cache[slot] = s; ReadDescr(s, f, main); }
                if (deep && !s.Deep && s.HasMain && s.Error == null) ReadDeep(s, main);
                res.Add(s);
            }
            res.Sort(delegate (SlotInfo a, SlotInfo b) { return b.SavedOn.CompareTo(a.SavedOn); });
            return res;
        }
        static void ReadDescr(SlotInfo s, string descr, string main)
        {
            try
            {
                Document d = Gvas.Parse(File.ReadAllBytes(descr)); s.Name = Session.S(d.Root, "saveName"); s.Level = Session.S(d.Root, "LevelName"); s.Version = Session.S(d.Root, "Version");
                RawStruct dt = Gvas.Val(d.Root, "date") as RawStruct; if (dt != null) { try { s.SavedOn = new DateTime(BitConverter.ToInt64(dt.Data, 0)); } catch { } }
                s.HasMain = File.Exists(main); if (s.HasMain) s.Size = new FileInfo(main).Length;
            }
            catch (Exception ex) { s.Error = ex.Message; }
        }
        static void ReadDeep(SlotInfo s, string main)
        {
            try
            {
                Document d = Gvas.Parse(SaveIO.ReadRaw(main)); s.Day = Session.I(d.Root, "day"); s.Year = Session.I(d.Root, "Year");
                StructArray nodes = Gvas.Val(d.Root, "savedResourceNodes") as StructArray; StructArray regs = Gvas.Val(d.Root, "savedRegions") as StructArray; s.Regions = regs == null ? 0 : regs.Items.Count;
                if (nodes != null) foreach (List<Prop> n in nodes.Items) { double[] p = Session.V(n, "Location"); string t = Session.S(n, "nodeType"); int c = t.IndexOf("::"); if (c >= 0) t = t.Substring(c + 2); s.Sites.Add(new double[] { p[0], p[1], Session.Bo(n, "bRichNode") ? 1 : 0 }); s.SiteTypes.Add(t); }
                StructArray units = Gvas.Val(d.Root, "savedUnits") as StructArray; HashSet<long> seen = new HashSet<long>();
                if (units != null) foreach (List<Prop> u in units.Items) foreach (List<Prop> pp in Session.SubArr(u, "Path")) { if (!Session.Bo(pp, "bRoadPoint")) continue; double[] p = Session.V(pp, "Pos"); if (Math.Abs(p[0]) > 128000 || Math.Abs(p[1]) > 128000) continue; long key = ((long)Math.Round(p[0] / 600.0) << 24) ^ ((long)Math.Round(p[1] / 600.0) & 0xFFFFFF); if (seen.Add(key)) s.Roads.Add(new double[] { p[0], p[1] }); }
                s.Deep = true;
            }
            catch (Exception ex) { s.Error = ex.Message; }
        }
        public static string NextFreeSlot() { for (int n = 0; n < 10000; n++) { string s = "saveGame_" + n; if (!File.Exists(Path.Combine(Dir, s + ".sav")) && !File.Exists(Path.Combine(Dir, s + "_descr.sav"))) return s; } return "saveGame_" + DateTime.Now.Ticks; }

        public static List<double[]> SitesFor(string level)
        {
            List<double[]> r = new List<double[]>(); HashSet<long> seen = new HashSet<long>();
            foreach (SlotInfo s in Scan(true)) { if (s.Level != level) continue; foreach (double[] p in s.Sites) { long key = ((long)Math.Round(p[0] / 300.0) << 24) ^ ((long)Math.Round(p[1] / 300.0) & 0xFFFFFF); if (seen.Add(key)) r.Add(p); } }
            return r;
        }

        public static List<double[]> RoadsFor(string level)
        {
            List<double[]> r = new List<double[]>(); HashSet<long> seen = new HashSet<long>();
            foreach (SlotInfo s in Scan(true)) { if (s.Level != level) continue; foreach (double[] p in s.Roads) { long key = ((long)Math.Round(p[0] / 600.0) << 24) ^ ((long)Math.Round(p[1] / 600.0) & 0xFFFFFF); if (seen.Add(key)) r.Add(p); } }
            return r;
        }
        public static string AppDir;
        public static string NotesPath(string level) { string d = Path.Combine(AppDir, "data", "maps"); Directory.CreateDirectory(d); string safe = ""; foreach (char c in level ?? "map") safe += char.IsLetterOrDigit(c) || c == '_' ? c : '_'; return Path.Combine(d, safe + ".json"); }
        public static List<double[]> Marks(string level)
        {
            List<double[]> res = new List<double[]>(); string f = NotesPath(level); if (!File.Exists(f)) return res;
            try
            {
                System.Web.Script.Serialization.JavaScriptSerializer js = new System.Web.Script.Serialization.JavaScriptSerializer(); js.MaxJsonLength = int.MaxValue;
                Dictionary<string, object> d = js.DeserializeObject(File.ReadAllText(f)) as Dictionary<string, object>; object[] roads = d != null && d.ContainsKey("roads") ? d["roads"] as object[] : null;
                if (roads != null) foreach (object o in roads) { object[] a = o as object[]; if (a == null || a.Length < 4) continue; double[] line = new double[a.Length]; for (int i = 0; i < a.Length; i++) line[i] = Convert.ToDouble(a[i], CI); res.Add(line); }
            }
            catch { }
            return res;
        }
        // distance (cm) from a point to the nearest known road: marks drawn by the user, or points the game flagged as road on a walked path
        public static double RoadDistance(List<double[]> marks, List<double[]> learned, double x, double y)
        {
            double best = double.MaxValue;
            foreach (double[] p in learned) { double d = Math.Sqrt((p[0] - x) * (p[0] - x) + (p[1] - y) * (p[1] - y)); if (d < best) best = d; }
            foreach (double[] l in marks) for (int i = 0; i + 3 < l.Length; i += 2)
            {
                double ax = l[i], ay = l[i + 1], bx = l[i + 2], by = l[i + 3], dx = bx - ax, dy = by - ay, len2 = dx * dx + dy * dy; double t = len2 <= 0 ? 0 : ((x - ax) * dx + (y - ay) * dy) / len2; t = t < 0 ? 0 : (t > 1 ? 1 : t);
                double px = ax + t * dx, py = ay + t * dy, d = Math.Sqrt((px - x) * (px - x) + (py - y) * (py - y)); if (d < best) best = d;
            }
            return best;
        }

        public static string LibraryJson()
        {
            JW w = new JW(); w.Obj().P("dir", Dir).P("nextSlot", NextFreeSlot()).Key("slots").Arr();
            foreach (SlotInfo s in Scan(false)) w.Obj().P("slot", s.Slot).P("name", s.Name).P("level", s.Level).P("version", s.Version).P("savedOn", s.SavedOn.ToString("yyyy-MM-ddTHH:mm:ss", CI)).P("size", s.Size).P("ok", s.HasMain && s.Error == null).P("error", s.Error).P("hasThumb", File.Exists(Path.Combine(Dir, s.Slot + ".png"))).End();
            w.EndArr().End(); return w.ToString();
        }
        public static string MapsJson()
        {
            Dictionary<string, List<SlotInfo>> by = new Dictionary<string, List<SlotInfo>>();
            foreach (SlotInfo s in Scan(true)) { if (s.Level == null || !s.HasMain || s.Error != null) continue; List<SlotInfo> l; if (!by.TryGetValue(s.Level, out l)) { l = new List<SlotInfo>(); by[s.Level] = l; } l.Add(s); }
            JW w = new JW(); w.Obj().Key("maps").Arr();
            foreach (KeyValuePair<string, List<SlotInfo>> kv in by)
            {
                List<double[]> sites = SitesFor(kv.Key); int regions = 0; foreach (SlotInfo s in kv.Value) regions = Math.Max(regions, s.Regions);
                w.Obj().P("level", kv.Key).P("regions", regions).P("sites", sites.Count).Key("templates").Arr();
                kv.Value.Sort(delegate (SlotInfo a, SlotInfo b) { int x = (a.Year * 400 + a.Day).CompareTo(b.Year * 400 + b.Day); return x != 0 ? x : b.SavedOn.CompareTo(a.SavedOn); });
                foreach (SlotInfo s in kv.Value) w.Obj().P("slot", s.Slot).P("name", s.Name).P("day", s.Day).P("year", s.Year).P("nodes", s.Sites.Count).P("hasThumb", File.Exists(Path.Combine(Dir, s.Slot + ".png"))).End();
                w.EndArr().Key("sitePts").Arr(); foreach (double[] p in sites) w.Num(p[0], 0).Num(p[1], 0); w.EndArr().End();
            }
            w.EndArr().End(); return w.ToString();
        }
    }

    public partial class Session
    {
        public static Session Open(string dir, string slot)
        {
            SaveSlot f = SaveIO.Load(dir, slot); Session s = new Session(); s.Dir = dir; s.Slot = slot; s.SourceSlot = slot; s.Doc = f.Doc; s.Descr = f.Descr; return s;
        }

        static readonly string[] PlaceOrder = { "SmallGame", "Fish", "Eel", "Clay", "Stone", "Iron", "Salt", "Berries", "Mushrooms" };

        // ---- Compose: bring the wanted resources into the home region and lay them out compactly on poor soil ----
        public string Compose(Req q, List<double[]> atlas)
        {
            int home = HomeRegion(); if (home < 0) throw new UserError("this save has no player-held region to compose");
            string level = S(Doc.Root, "LevelName"); List<double[]> marks = Library.Marks(level), learned = Library.RoadsFor(level); Survey sv = MapData.Get(level);
            double[] camp = Camp(); bool homeRich = RegionIsRich(home); StringBuilder rep = new StringBuilder();
            double ring = q.Num("ring", 150) * 100, maxR = q.Num("maxDist", 260) * 100, pair = q.Num("pair", 80) * 100; bool keepGame = q.Bool("keepGame", false), free = q.Bool("free", false); Random rnd = new Random(q.Int("seed", 1));
            Dictionary<string, bool> wantRich = new Dictionary<string, bool>(); Dictionary<string, string> bring = new Dictionary<string, string>();
            foreach (object o in q.Arr("wants")) { Req wq = new Req(o as Dictionary<string, object>); string t = wq.Str("type", ""); if (t.Length == 0) continue; wantRich[t] = wq.Bool("rich", false); bring[t] = wq.Str("bring", "move"); }
            if (wantRich.Count == 0) throw new UserError("choose at least one resource");

            // 1. make sure every wanted type has a node to work with
            Dictionary<string, int> idx = new Dictionary<string, int>(); Dictionary<string, bool> brought = new Dictionary<string, bool>();
            foreach (string t in wantRich.Keys)
            {
                int found = -1, donor = -1; double bd = double.MaxValue; List<List<Prop>> ns = Nodes;
                for (int i = 0; i < ns.Count; i++)
                {
                    if (EnumShort(S(ns[i], "nodeType")) != t) continue; double[] p = V(ns[i], "Location");
                    if (NodeRegion(ns[i]) == home) { if (found < 0) found = i; continue; }
                    double score = Dist(p[0], p[1], camp[0], camp[1]) + (Bo(ns[i], "bRichNode") == wantRich[t] ? 0 : 60000) + (LordOfRegion(NodeRegion(ns[i])) >= 0 ? 150000 : 0);
                    if (score < bd) { bd = score; donor = i; }
                }
                if (found >= 0) { idx[t] = found; brought[t] = false; continue; }
                if (donor < 0 || bring[t] == "none") { rep.Append("No " + t + " node is available to bring home. "); continue; }
                string from = S(Regions[NodeRegion(ns[donor])], "CustomName").Trim();
                if (bring[t] == "clone") { double[] p = V(ns[donor], "Location"); idx[t] = CloneNode(donor, p[0], p[1]); rep.Append("Copied a " + t + " node from " + from + ". "); }
                else { idx[t] = donor; rep.Append("Took the " + t + " node from " + from + ". "); }
                brought[t] = true;
            }

            // 2. candidate sites. Known: places the game itself has put a resource on this map. Free: a grid near camp, where Domesday can only judge soil.
            List<double[]> cand = new List<double[]>(); List<double[]> raw = new List<double[]>();
            foreach (double[] s in atlas) raw.Add(new double[] { s[0], s[1], 0 });
            foreach (List<Prop> n in Nodes) { double[] p = V(n, "Location"); raw.Add(new double[] { p[0], p[1], 0 }); }
            for (double y = camp[1] - maxR; y <= camp[1] + maxR; y += 2500) for (double x = camp[0] - maxR; x <= camp[0] + maxR; x += 2500) raw.Add(new double[] { x, y, 1 });
            List<double[]> blocks = new List<double[]>(); int player = PlayerLord();
            foreach (List<Prop> b in Buildings) { if (I(b, "ownerPawnID") != player) continue; blocks.Add(V(Sub(b, "transf"), "Translation")); }
            foreach (double[] c in raw)
            {
                double d = Dist(c[0], c[1], camp[0], camp[1]); if (d < 6000 || d > maxR) continue; if (RegionAt(c[0], c[1]) != home) continue;
                bool blocked = false; foreach (double[] b in blocks) if (Dist(c[0], c[1], b[0], b[1]) < 5500) { blocked = true; break; }
                if (blocked) continue;
                // with a survey of the map, water is known: river spots are kept only for river fish and eels
                bool wet = sv != null && MapData.InWater(sv, c[0], c[1]);
                double soil = wet ? 0 : SoilCost(c[0], c[1], 3500, homeRich); if (soil < 0) continue; int conf; EstZ(c[0], c[1], out conf);
                double rdist = Library.RoadDistance(marks, learned, c[0], c[1]); if (sv != null) rdist = Math.Min(rdist, MapData.RoadDist(sv, c[0], c[1]));
                cand.Add(new double[] { c[0], c[1], soil, conf, c[2], rdist, wet ? 1 : 0 });
            }
            if (cand.Count == 0) throw new UserError("no usable sites near the camp; raise the search distance");

            // 3. fixed positions: home nodes that are not being arranged
            List<double[]> placed = new List<double[]>(); double[] gamePos = null, fishPos = null;
            { List<List<Prop>> ns = Nodes; for (int i = 0; i < ns.Count; i++) { string t = EnumShort(S(ns[i], "nodeType")); double[] p = V(ns[i], "Location"); if (NodeRegion(ns[i]) != home) continue; bool arranging = idx.ContainsKey(t) && idx[t] == i && !(t == "SmallGame" && keepGame && !brought[t]); if (!arranging) { placed.Add(p); if (t == "SmallGame") gamePos = p; if (t == "Fish" || t == "Eel") fishPos = p; } } }

            // the pond goes first unless the herd is to stay put; then the herd is brought to the pond
            string[] order = keepGame ? PlaceOrder : new string[] { "Fish", "Eel", "SmallGame", "Clay", "Stone", "Iron", "Salt", "Berries", "Mushrooms" };
            foreach (string t in order)
            {
                if (!idx.ContainsKey(t)) continue; int ni = idx[t]; double[] cur = V(Node(ni), "Location");
                bool stay = t == "SmallGame" && keepGame && !brought[t];
                if (!stay)
                {
                    bool ground = t != "SmallGame";   // a herd has no footprint, so it may go anywhere open
                    bool aquatic = sv != null && (t == "Fish" || t == "Eel") && PondBuildingFor(Node(ni)) < 0;   // river fish and eels belong in the river
                    if (aquatic) ground = false;
                    double clear = aquatic ? 0 : ((t == "Fish" || t == "Eel") ? 6500 : (ground ? 3500 : 0));
                    double ringT = (t == "Fish" || t == "Eel" || t == "SmallGame") ? ring * 0.9 : (t == "Berries" || t == "Mushrooms" ? ring : ring * 1.1);
                    double best = double.MaxValue; double[] pick = null;
                    foreach (double[] c in cand)
                    {
                        if (ground && !free && c[4] == 1) continue; if (c[5] < clear) continue;
                        if (sv != null && (c[6] == 1) != aquatic) continue;
                        bool ok = true; foreach (double[] p in placed) if (Dist(c[0], c[1], p[0], p[1]) < 7000) { ok = false; break; }
                        if (!ok) continue;
                        double d = Dist(c[0], c[1], camp[0], camp[1]); double cost = c[2] / 255.0 + Math.Abs(d - ringT) / ringT * 0.6 + (c[3] == 0 ? 0.15 : 0) + (c[4] == 1 ? 0.05 : 0) + rnd.NextDouble() * 0.04;
                        if ((t == "Fish" || t == "Eel") && gamePos != null) cost += Math.Max(0, Dist(c[0], c[1], gamePos[0], gamePos[1]) - pair) / pair * 1.5;
                        if (t == "SmallGame" && fishPos != null) cost += Math.Max(0, Dist(c[0], c[1], fishPos[0], fishPos[1]) - pair) / pair * 3;
                        if (cost < best) { best = cost; pick = c; }
                    }
                    if (pick == null) { rep.Append(aquatic ? "No stretch of river is within reach for " + t + "; it stays where it is. " : (ground && !free ? "No site the game has used is free for " + t + " within reach; it stays where it is. " : "No free site for " + t + ". ")); placed.Add(cur); }
                    else
                    {
                        if (Dist(cur[0], cur[1], pick[0], pick[1]) > 500) { MoveNode(ni, pick[0], pick[1]); rep.Append(t + " placed " + Math.Round(Dist(pick[0], pick[1], camp[0], camp[1]) / 100) + " m from camp" + (pick[4] == 1 ? " on a new site. " : " on a site the game has used. ")); }
                        cur = new double[] { pick[0], pick[1], 0 }; placed.Add(cur);
                    }
                }
                if (t == "SmallGame") gamePos = cur; if (t == "Fish" || t == "Eel") fishPos = cur;
                if (Bo(Node(ni), "bRichNode") != wantRich[t]) { SetNodeRich(ni, wantRich[t], true); rep.Append(t + (wantRich[t] ? " crowned. " : " set to normal. ")); }
                SyncStrength(home, t);
            }
            if (gamePos != null && fishPos != null) rep.Append("Pond to game: " + Math.Round(Dist(gamePos[0], gamePos[1], fishPos[0], fishPos[1]) / 100) + " m. ");
            if (marks.Count == 0 && learned.Count == 0 && (sv == null || sv.Roads.Count == 0)) rep.Append("No roads are known on this map yet, so check the result in game.");
            else if (sv != null) rep.Append("Placed with the surveyed roads and rivers of this map in mind.");
            return rep.ToString().Trim();
        }

        // ---- Reshuffle: re-roll where every node sits, using sites the game itself has used on this map ----
        public string Reshuffle(List<double[]> atlas, int seed, bool crowns)
        {
            Random rnd = new Random(seed); int moved = 0, crowned = 0; List<List<Prop>> ns = Nodes; int R = Regions.Count; string lv = S(Doc.Root, "LevelName"); List<double[]> roadMarks = Library.Marks(lv), roadLearned = Library.RoadsFor(lv); Survey sv = MapData.Get(lv);
            for (int r = 0; r < R; r++)
            {
                List<int> mine = new List<int>(); List<double[]> sites = new List<double[]>();
                for (int i = 0; i < ns.Count; i++) { double[] p = V(ns[i], "Location"); if (NodeRegion(ns[i]) == r) { mine.Add(i); sites.Add(new double[] { p[0], p[1] }); } }
                foreach (double[] s in atlas)
                {
                    if (RegionAt(s[0], s[1]) != r || Library.RoadDistance(roadMarks, roadLearned, s[0], s[1]) <= 3000) continue;
                    if (sv != null && !MapData.InWater(sv, s[0], s[1]) && MapData.RoadDist(sv, s[0], s[1]) <= 3000) continue;
                    sites.Add(new double[] { s[0], s[1] });
                }
                for (int k = sites.Count - 1; k > 0; k--) { int j = rnd.Next(k + 1); double[] tmp = sites[k]; sites[k] = sites[j]; sites[j] = tmp; }
                List<double[]> used = new List<double[]>();
                foreach (int ni in mine)
                {
                    double[] pick = null;
                    // with a survey: river fish and eels only swap among river sites, everything else stays on dry land
                    string nt = EnumShort(S(Node(ni), "nodeType")); bool aquatic = (nt == "Fish" || nt == "Eel") && PondBuildingFor(Node(ni)) < 0;
                    foreach (double[] s in sites) { if (sv != null && MapData.InWater(sv, s[0], s[1]) != aquatic) continue; bool ok = true; foreach (double[] u in used) if (Dist(s[0], s[1], u[0], u[1]) < 6000) { ok = false; break; } if (ok) { pick = s; break; } }
                    if (pick == null) continue; used.Add(pick); double[] cur = V(Node(ni), "Location");
                    if (Dist(cur[0], cur[1], pick[0], pick[1]) > 500) { MoveNode(ni, pick[0], pick[1]); moved++; }
                }
                if (crowns && mine.Count > 0)
                {
                    int want = RegionIsRich(r) ? 1 : 2; List<int> pool = new List<int>(mine); List<int> chosen = new List<int>();
                    while (chosen.Count < want && pool.Count > 0) { int k = rnd.Next(pool.Count); chosen.Add(pool[k]); pool.RemoveAt(k); }
                    foreach (int ni in mine) { bool rich = chosen.Contains(ni); if (Bo(Node(ni), "bRichNode") != rich) { SetNodeRich(ni, rich, true); crowned++; } }
                }
            }
            return moved + " nodes moved" + (crowns ? ", " + crowned + " crowns changed" : "");
        }

        // ---- Export ----
        public string Export(string target, string name, bool overwrite, byte[] png, bool touchDate, string appDir)
        {
            if (string.IsNullOrEmpty(target)) target = Slot;
            foreach (char c in target) if (!(char.IsLetterOrDigit(c) || c == '_' || c == '-')) throw new UserError("slot names may only use letters, digits, _ and -");
            string mainPath = Path.Combine(Dir, target + ".sav"), descrPath = Path.Combine(Dir, target + "_descr.sav");
            bool exists = File.Exists(mainPath) || File.Exists(descrPath);
            if (exists && !overwrite) throw new UserError("slot " + target + " already exists (tick 'overwrite' to replace it; a backup is kept)");
            // metadata (not journaled: it describes the file being written)
            Prop sn = Gvas.Find(Doc.Root, "saveName"); if (sn != null && !string.IsNullOrEmpty(name)) sn.Value = name;
            DateTime now = DateTime.Now; RawStruct rd = Gvas.Val(Doc.Root, "date") as RawStruct; if (touchDate && rd != null) Buffer.BlockCopy(BitConverter.GetBytes(now.Ticks), 0, rd.Data, 0, 8);
            byte[] raw = Gvas.Serialize(Doc);
            // verification 1: what we wrote parses back and re-serializes to the same bytes
            byte[] again = Gvas.Serialize(Gvas.Parse(raw)); if (!Same(raw, again)) throw new InvalidDataException("self-check failed: the document does not re-read identically; nothing was written");
            byte[] comp = Oodle.Compress(raw);
            // verification 2: the compressed stream decompresses to exactly those bytes
            if (!Same(Oodle.Decompress(comp, raw.Length), raw)) throw new InvalidDataException("self-check failed: compression round trip; nothing was written");
            Prop p;
            p = Gvas.Find(Descr.Root, "saveName"); if (p != null && !string.IsNullOrEmpty(name)) p.Value = name;
            p = Gvas.Find(Descr.Root, "saveSlot"); if (p != null) p.Value = target;
            p = Gvas.Find(Descr.Root, "UncompressedSize"); if (p == null) throw new InvalidDataException("descr has no UncompressedSize"); p.Value = raw.Length;
            RawStruct dd = Gvas.Val(Descr.Root, "date") as RawStruct; if (dd != null && rd != null) Buffer.BlockCopy(rd.Data, 0, dd.Data, 0, 8);
            byte[] descr = Gvas.Serialize(Descr);
            string stamp = now.ToString("yyyyMMdd-HHmmss"), backup = null; int backed = 0;
            if (exists)
            {
                backup = Path.Combine(appDir, "backups", stamp + "_" + target); Directory.CreateDirectory(backup);
                foreach (string f in Directory.GetFiles(Dir, target + "*")) { string fn = Path.GetFileName(f); if (fn == target + ".sav" || fn == target + ".png" || fn.StartsWith(target + "_descr") || fn.StartsWith(target + "_coat_")) { File.Copy(f, Path.Combine(backup, fn), true); backed++; } }
            }
            // both files are written in full to temporary files in the same folder first, then swapped in, so a crash or a full
            // disk never leaves a half-written save; if the second swap fails, the first file is put back from the backup
            string tmpMain = TempBeside(mainPath), tmpDescr = TempBeside(descrPath);
            try { WriteDurably(tmpMain, comp); WriteDurably(tmpDescr, descr); }
            catch { TryDelete(tmpMain); TryDelete(tmpDescr); throw; }
            try { SwapIn(tmpMain, mainPath); }
            catch { TryDelete(tmpMain); TryDelete(tmpDescr); throw; }
            try { SwapIn(tmpDescr, descrPath); }
            catch
            {
                TryDelete(tmpDescr);
                string old = backup == null ? null : Path.Combine(backup, target + ".sav");
                if (old != null && File.Exists(old)) { try { File.Copy(old, mainPath, true); } catch { } }
                throw;
            }
            string srcPng = Path.Combine(Dir, SourceSlot + ".png"), dstPng = Path.Combine(Dir, target + ".png");
            if (png != null && png.Length > 8) { string tmpPng = TempBeside(dstPng); try { WriteDurably(tmpPng, png); SwapIn(tmpPng, dstPng); } catch { TryDelete(tmpPng); throw; } }
            else if (SourceSlot != target && File.Exists(srcPng)) File.Copy(srcPng, dstPng, true);
            if (SourceSlot != target) for (int k = 0; k < 8; k++) { string s = Path.Combine(Dir, SourceSlot + "_coat_" + k + ".png"); if (File.Exists(s)) File.Copy(s, Path.Combine(Dir, target + "_coat_" + k + ".png"), true); }
            // change log next to the app
            try
            {
                string jd = Path.Combine(appDir, "data", "journals"); Directory.CreateDirectory(jd); StringBuilder sb = new StringBuilder();
                sb.AppendLine("# " + target + " — " + name).AppendLine().AppendLine("Written " + now.ToString("yyyy-MM-dd HH:mm:ss") + " from " + SourceSlot + " (" + S(Doc.Root, "LevelName") + ").").AppendLine();
                foreach (Txn t in Done) sb.AppendLine("- " + t.When.ToString("HH:mm:ss") + "  " + t.Desc);
                File.WriteAllText(Path.Combine(jd, stamp + "_" + target + ".md"), sb.ToString());
            }
            catch { }
            // the retinue's experience is kept beside the save; carry it to the new slot and hand it to the game bridge
            try { if (RetinueXp.Load(target).Count > 0) RetinueXp.CopySlot(target, target, name); else if (SourceSlot != target) RetinueXp.CopySlot(SourceSlot, target, name); } catch { }
            Slot = target; SourceSlot = target; MarkClean();
            JW w = new JW(); w.Obj().P("ok", true).P("slot", target).P("name", name).P("rawBytes", raw.Length).P("fileBytes", comp.Length).P("changes", Done.Count).P("backup", backup).P("backedUp", backed).End(); return w.ToString();
        }
        static bool Same(byte[] a, byte[] b) { if (a.Length != b.Length) return false; for (int i = 0; i < a.Length; i++) if (a[i] != b[i]) return false; return true; }

        // a temporary name in the same folder (so the swap is a rename on one volume) that neither the game nor the
        // library's "*_descr.sav" listing takes for a save
        static string TempBeside(string path) { return Path.Combine(Path.GetDirectoryName(path), "~" + Path.GetFileName(path) + "." + Guid.NewGuid().ToString("N").Substring(0, 8) + ".domesday-tmp"); }
        static void WriteDurably(string path, byte[] data)
        {
            using (FileStream fs = new FileStream(path, FileMode.CreateNew, FileAccess.Write, FileShare.None)) { fs.Write(data, 0, data.Length); fs.Flush(true); }
            if (new FileInfo(path).Length != data.Length) throw new IOException("the temporary file " + Path.GetFileName(path) + " was not written in full; nothing was replaced");
        }
        // File.Replace swaps the finished file in for the old one in one step; a new slot is a plain rename
        static void SwapIn(string tmp, string target)
        {
            if (File.Exists(target)) File.Replace(tmp, target, null, true);
            else File.Move(tmp, target);
        }
        static void TryDelete(string path) { try { if (File.Exists(path)) File.Delete(path); } catch { } }

        // the same structural check Export runs, without writing anything
        public string SelfCheckJson()
        {
            byte[] raw = Gvas.Serialize(Doc); bool ok = false; string err = null; int again = -1;
            try { byte[] b = Gvas.Serialize(Gvas.Parse(raw)); again = b.Length; ok = Same(raw, b); if (!ok) err = "the document does not re-read identically"; } catch (Exception ex) { err = ex.Message; }
            JW w = new JW(); w.Obj().P("ok", ok).P("rawBytes", raw.Length).P("reparsedBytes", again).P("error", err).P("units", Units.Count).P("squads", Squads.Count).P("buildings", Buildings.Count).P("nodes", Nodes.Count).End(); return w.ToString();
        }
    }
}
