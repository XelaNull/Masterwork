// Domesday - semantic layer: regions, lords, resource nodes, buildings, squads, units; and the editing operations on them.
using System;
using System.Collections.Generic;
using System.Globalization;

namespace Domesday
{
    public partial class Session
    {
        static readonly List<List<Prop>> Empty = new List<List<Prop>>();
        public List<List<Prop>> Items(string name) { StructArray a = Gvas.Val(Doc.Root, name) as StructArray; return a == null ? Empty : a.Items; }
        public List<List<Prop>> Regions { get { return Items("savedRegions"); } }
        public List<List<Prop>> Lords { get { return Items("savedLords"); } }
        public List<List<Prop>> Buildings { get { return Items("savedBuildings"); } }
        public List<List<Prop>> Units { get { return Items("savedUnits"); } }
        public List<List<Prop>> Nodes { get { return Items("savedResourceNodes"); } }
        public List<List<Prop>> Squads { get { return Items("squads"); } }

        public static double[] V(List<Prop> l, string n) { return Gvas.Vec(Gvas.Val(l, n)) ?? new double[3]; }
        public static string S(List<Prop> l, string n) { object v = Gvas.Val(l, n); return v == null ? "" : Gvas.Clean(Convert.ToString(v, CI)); }
        public static int I(List<Prop> l, string n) { object v = Gvas.Val(l, n); try { return v == null ? 0 : Convert.ToInt32(v, CI); } catch { return 0; } }
        public static double F(List<Prop> l, string n) { object v = Gvas.Val(l, n); try { return v == null ? 0 : Convert.ToDouble(v, CI); } catch { return 0; } }
        public static bool Bo(List<Prop> l, string n) { object v = Gvas.Val(l, n); return v is bool && (bool)v; }
        public static List<Prop> Sub(List<Prop> l, string n) { return Gvas.Val(l, n) as List<Prop>; }
        public static List<List<Prop>> SubArr(List<Prop> l, string n) { StructArray a = Gvas.Val(l, n) as StructArray; return a == null ? Empty : a.Items; }
        public static List<string> Names(List<Prop> l, string n) { StringArray a = Gvas.Val(l, n) as StringArray; return a == null ? new List<string>() : a.Items; }
        static string EnumShort(string s) { int c = s.IndexOf("::"); return c >= 0 ? s.Substring(c + 2) : s; }
        static double Dist(double ax, double ay, double bx, double by) { return Math.Sqrt((ax - bx) * (ax - bx) + (ay - by) * (ay - by)); }
        static bool Sane(double[] v) { return v != null && !double.IsNaN(v[0]) && !double.IsNaN(v[1]) && Math.Abs(v[0]) < 1e7 && Math.Abs(v[1]) < 1e7 && !(v[0] == 0 && v[1] == 0); }

        void Invalidate() { terrain = null; regionSamples = null; regionGrid = null; }

        // ---------------- lookups ----------------
        // Which region a spot is in. The save stores no borders, and the nearest region centre is a poor guess (a
        // region's centre can lie far from its town: on Foothills the AI lord's town is nearer Mistlitz's centre than
        // its own Schwarzholz's). But the save does say, for many points, which region they belong to: each resource
        // piece's regionPos, and each villager's home with the region they migrated to (migratedToPos), both exactly a
        // region's centre. The map is labelled by the nearest such point, on a 1000-unit grid (10 m).
        List<double[]> regionSamples; sbyte[] regionGrid;
        const int RG = 256; const double RGHalf = 128000, RGCell = 2 * RGHalf / RG;
        public int CentreIndex(double x, double y)
        {
            List<List<Prop>> rs = Regions;
            for (int i = 0; i < rs.Count; i++) { double[] c = V(rs[i], "Center"); if (Dist(x, y, c[0], c[1]) < 500) return i; }
            return -1;
        }
        // the points of known region: [x, y, region]
        public List<double[]> RegionSamples()
        {
            if (regionSamples != null) return regionSamples;
            List<double[]> s = new List<double[]>(); HashSet<long> cells = new HashSet<long>(); List<List<Prop>> rs = Regions;
            Action<double, double, int> add = delegate (double x, double y, int r)
            {
                if (r < 0 || double.IsNaN(x) || double.IsNaN(y) || Math.Abs(x) > RGHalf || Math.Abs(y) > RGHalf || (x == 0 && y == 0)) return;
                long key = ((long)Math.Floor(x / 500) << 24) ^ ((long)Math.Floor(y / 500) & 0xFFFFFF); if (!cells.Add(key)) return;
                s.Add(new double[] { x, y, r });
            };
            for (int i = 0; i < rs.Count; i++) { double[] c = V(rs[i], "Center"); add(c[0], c[1], i); }
            foreach (List<Prop> n in Nodes) foreach (List<Prop> c in SubArr(n, "savedResources")) { double[] rp = V(c, "regionPos"), p = V(Sub(c, "transf"), "Translation"); if (Sane(rp)) add(p[0], p[1], CentreIndex(rp[0], rp[1])); }
            foreach (List<Prop> c in Items("savedResources")) { double[] rp = V(c, "regionPos"), p = V(Sub(c, "transf"), "Translation"); if (Sane(rp)) add(p[0], p[1], CentreIndex(rp[0], rp[1])); }
            foreach (List<Prop> u in Units) { double[] m = V(u, "migratedToPos"), hp = V(u, "homePos"); if (Sane(m) && Sane(hp)) add(hp[0], hp[1], CentreIndex(m[0], m[1])); }
            regionSamples = s; return s;
        }
        int NearestSample(double x, double y)
        {
            int best = -1; double bd = double.MaxValue;
            foreach (double[] p in RegionSamples()) { double dx = p[0] - x, dy = p[1] - y, d = dx * dx + dy * dy; if (d < bd) { bd = d; best = (int)p[2]; } }
            return best;
        }
        public int RegionAt(double x, double y)
        {
            if (Math.Abs(x) >= RGHalf || Math.Abs(y) >= RGHalf || double.IsNaN(x) || double.IsNaN(y)) return NearestSample(x, y);
            if (regionGrid == null)
            {
                sbyte[] g = new sbyte[RG * RG];
                for (int r = 0; r < RG; r++) for (int c = 0; c < RG; c++) g[r * RG + c] = (sbyte)NearestSample(-RGHalf + (c + 0.5) * RGCell, -RGHalf + (r + 0.5) * RGCell);
                regionGrid = g;
            }
            return regionGrid[(int)((y + RGHalf) / RGCell) * RG + (int)((x + RGHalf) / RGCell)];
        }
        // a node's true region: its pieces record the centre of the region that owns them; fall back to the nearest centre
        public int NodeRegion(List<Prop> n)
        {
            foreach (List<Prop> c in SubArr(n, "savedResources")) { double[] rp = V(c, "regionPos"); if (Sane(rp)) { int r = CentreIndex(rp[0], rp[1]); if (r >= 0) return r; } break; }
            double[] p = V(n, "Location"); return RegionAt(p[0], p[1]);
        }
        public int PlayerLord() { List<List<Prop>> l = Lords; for (int i = 0; i < l.Count; i++) if (!Bo(l[i], "isAI") && !Bo(l[i], "isBandit")) return i; return -1; }
        public int LordOfRegion(int r)
        {
            double[] c = V(Regions[r], "Center"); List<List<Prop>> l = Lords;
            for (int i = 0; i < l.Count; i++) { RawArray a = Gvas.Val(l[i], "commandedRegionLocations") as RawArray; if (a == null || a.ElemSize != 24) continue; for (int k = 0; k < a.Count; k++) if (Dist(BitConverter.ToDouble(a.Data, k * 24), BitConverter.ToDouble(a.Data, k * 24 + 8), c[0], c[1]) < 500) return i; }
            return -1;
        }
        public int HomeRegion() { int p = PlayerLord(); if (p < 0) return -1; for (int r = 0; r < Regions.Count; r++) if (LordOfRegion(r) == p) return r; return -1; }
        public double[] Camp()
        {
            int p = PlayerLord(); double sx = 0, sy = 0; int n = 0;
            foreach (List<Prop> b in Buildings) { if (I(b, "ownerPawnID") != p) continue; int t = I(b, "bType"); if (t != 30 && t != 87 && t != 88) continue; double[] v = V(Sub(b, "transf"), "Translation"); sx += v[0]; sy += v[1]; n++; }
            if (n == 0) foreach (List<Prop> b in Buildings) { if (I(b, "ownerPawnID") != p) continue; double[] v = V(Sub(b, "transf"), "Translation"); sx += v[0]; sy += v[1]; n++; }
            if (n > 0) return new double[] { sx / n, sy / n };
            int h = HomeRegion(); if (h >= 0) { double[] c = V(Regions[h], "Center"); return new double[] { c[0], c[1] }; }
            return new double[] { 0, 0 };
        }
        int SquadIndexById(int id) { if (id <= 0) return -1; List<List<Prop>> q = Squads; for (int i = 0; i < q.Count; i++) if (I(q[i], "ID") == id) return i; return -1; }
        int PondBuildingFor(List<Prop> node)
        {
            string t = EnumShort(S(node, "nodeType")); if (t != "Fish" && t != "Eel") return -1;
            double[] loc = V(node, "Location"); int best = -1; double bd = 6000; List<List<Prop>> bl = Buildings;
            for (int i = 0; i < bl.Count; i++) { if (I(bl[i], "bType") != 39) continue; double[] v = V(Sub(bl[i], "transf"), "Translation"); double d = Dist(v[0], v[1], loc[0], loc[1]); if (d < bd) { bd = d; best = i; } }
            return best;
        }

        // ---------------- world JSON ----------------
        public string WorldJson()
        {
            JW w = new JW(); w.Obj();
            List<Prop> root = Doc.Root; int home = HomeRegion(), player = PlayerLord(); double[] camp = Camp();
            w.Key("meta").Obj().P("slot", Slot).P("source", SourceSlot).P("saveName", S(root, "saveName")).P("level", S(root, "LevelName")).P("version", S(root, "Version"))
                .P("day", I(root, "day")).P("year", I(root, "Year")).P("hasDaysTotal", Gvas.Find(root, "daysTotal") != null).P("daysTotal", I(root, "daysTotal")).P("dirty", Dirty).P("rev", Rev)
                .P("undo", Done.Count).P("redo", Undone.Count).P("home", home).P("player", player).Key("camp").Arr().Num(camp[0], 0).Num(camp[1], 0).EndArr();
            { RawStruct ds = Gvas.Val(root, "date") as RawStruct; if (ds != null) { w.Key("savedOn"); WriteRaw(w, "DateTime", ds.Data, 0, 8); } }
            w.End();

            List<List<Prop>> rs = Regions;
            w.Key("regions").Arr();
            for (int i = 0; i < rs.Count; i++)
            {
                List<Prop> r = rs[i]; double[] c = V(r, "Center"); int lord = LordOfRegion(i);
                w.Obj().P("i", i).P("name", S(r, "CustomName")).Key("c").Arr().Num(c[0], 0).Num(c[1], 0).Num(c[2], 0).EndArr().P("settled", Bo(r, "isSettled")).P("lord", lord)
                    .P("approval", I(r, "Approval")).P("order", I(r, "publicOrder")).P("wealth", I(r, "regionalWealth")).P("lv", I(r, "settlementLv")).P("devPoints", I(r, "devPoints")).P("families", SubArr(r, "workerFamilies").Count)
                    .Key("tags").Arr(); foreach (string t in Names(r, "regionTags")) w.Val(Gvas.Clean(t)); w.EndArr().End();
            }
            w.EndArr();
            // the points whose region the save records (see RegionAt): the map labels its regions from them
            w.Key("regionPoints").Arr(); foreach (double[] p in RegionSamples()) w.Arr().Num(p[0], 0).Num(p[1], 0).Val((long)p[2]).EndArr(); w.EndArr();

            List<List<Prop>> ls = Lords;
            w.Key("lords").Arr();
            for (int i = 0; i < ls.Count; i++)
            {
                List<Prop> l = ls[i]; RawStruct col = Gvas.Val(l, "playerColor") as RawStruct;
                w.Obj().P("i", i).P("name", S(l, "CustomName")).P("ai", Bo(l, "isAI")).P("bandit", Bo(l, "isBandit")).P("treasury", I(l, "treasury")).P("influence", I(l, "influence")).P("favour", I(l, "favour")).P("portrait", S(l, "portraitName"))
                    .P("quests", SubArr(l, "quests").Count).P("proposed", SubArr(l, "proposedQuests").Count);
                w.Key("color").Arr(); if (col != null) w.Val((long)col.Data[2]).Val((long)col.Data[1]).Val((long)col.Data[0]); w.EndArr();
                w.Key("traits").Arr(); foreach (string t in Names(l, "traits")) w.Val(Gvas.Clean(t)); w.EndArr().End();
            }
            w.EndArr();

            List<List<Prop>> ns = Nodes, us = Units, qs = Squads, bs = Buildings;
            Dictionary<int, int> unitsPerSquad = new Dictionary<int, int>();
            foreach (List<Prop> u in us) { int sid = I(u, "squadID"); int c; unitsPerSquad.TryGetValue(sid, out c); unitsPerSquad[sid] = c + 1; }
            w.Key("nodes").Arr();
            for (int i = 0; i < ns.Count; i++)
            {
                List<Prop> n = ns[i]; double[] p = V(n, "Location"); string type = EnumShort(S(n, "nodeType")); int sid = I(n, "squadID"); List<List<Prop>> ch = SubArr(n, "savedResources");
                int amt = I(n, "resourceCount"), cap = 0; foreach (List<Prop> c in ch) { amt += I(c, "amt"); cap += I(c, "capacity"); }
                int herd; unitsPerSquad.TryGetValue(sid, out herd); if (sid <= 0) herd = 0;
                w.Obj().P("i", i).P("type", type).P("rich", Bo(n, "bRichNode")).PN("x", p[0], 0).PN("y", p[1], 0).PN("z", p[2], 0).P("region", NodeRegion(n)).P("amount", amt).P("capacity", cap).P("squad", sid).P("herd", herd).P("pond", PondBuildingFor(n));
                w.Key("kids").Arr(); foreach (List<Prop> c in ch) { double[] cp = V(Sub(c, "transf"), "Translation"); w.Arr().Num(cp[0], 0).Num(cp[1], 0).EndArr(); }
                w.EndArr().End();
            }
            w.EndArr();

            w.Key("buildings").Arr();
            for (int i = 0; i < bs.Count; i++)
            {
                List<Prop> b = bs[i]; double[] p = V(Sub(b, "transf"), "Translation");
                w.Obj().P("i", i).P("bType", I(b, "bType")).PN("x", p[0], 0).PN("y", p[1], 0).P("owner", I(b, "ownerPawnID")).P("built", Bo(b, "wasFullyConstructed")).P("region", RegionAt(p[0], p[1]));
                w.Key("inv").Arr(); foreach (List<Prop> g in SubArr(b, "Inventory")) w.Arr().Val((long)I(g, "Type")).Val((long)I(g, "amt")).EndArr(); w.EndArr();
                RawArray poly = Gvas.Val(b, "fieldBorderPoints") as RawArray; w.Key("poly").Arr(); if (poly != null && poly.ElemSize == 24) for (int k = 0; k < poly.Count; k++) w.Num(BitConverter.ToDouble(poly.Data, k * 24), 0).Num(BitConverter.ToDouble(poly.Data, k * 24 + 8), 0); w.EndArr();
                w.End();
            }
            w.EndArr();

            w.Key("squads").Arr();
            for (int i = 0; i < qs.Count; i++)
            {
                List<Prop> q = qs[i]; double[] p = V(q, "Center"); int id = I(q, "ID"); int cnt; unitsPerSquad.TryGetValue(id, out cnt);
                w.Obj().P("i", i).P("id", id).P("name", S(q, "Name")).P("type", EnumShort(S(q, "squadType"))).PN("x", p[0], 0).PN("y", p[1], 0).P("maxSize", I(q, "maxSize")).P("units", cnt).P("owner", I(q, "ownerPawnSetupIndex")).P("control", EnumShort(S(q, "Control"))).P("camp", SquadCamp(q)).P("region", Sane(p) ? RegionAt(p[0], p[1]) : -1).End();
            }
            w.EndArr();

            // units as flat columns (compact)
            Dictionary<string, int> roleIx = new Dictionary<string, int>(); List<string> roles = new List<string>();
            w.Key("units").Arr();
            for (int i = 0; i < us.Count; i++)
            {
                List<Prop> u = us[i]; double[] p = V(Sub(u, "transf"), "Translation"); string role = EnumShort(S(u, "currentUnitRole")); int ri; if (!roleIx.TryGetValue(role, out ri)) { ri = roles.Count; roles.Add(role); roleIx[role] = ri; }
                w.Arr().Num(p[0], 0).Num(p[1], 0).Val((long)ri).Val((long)I(u, "squadID")).Val((long)I(u, "ownerPawnSetupIndex")).EndArr();
            }
            w.EndArr().Key("roles").Arr(); foreach (string r in roles) w.Val(r); w.EndArr();

            // water veins (decimated paths), roads, fallen trees
            w.Key("veins").Arr();
            foreach (List<Prop> v in Items("waterVeins"))
            {
                double[] p = V(v, "Pos"); RawArray path = Gvas.Val(v, "Path") as RawArray; w.Obj().PN("x", p[0], 0).PN("y", p[1], 0).Key("path").Arr();
                if (path != null && path.ElemSize == 24) { int step = Math.Max(1, path.Count / 80); for (int k = 0; k < path.Count; k += step) w.Num(BitConverter.ToDouble(path.Data, k * 24), 0).Num(BitConverter.ToDouble(path.Data, k * 24 + 8), 0); }
                w.EndArr().End();
            }
            w.EndArr();
            w.Key("roads").Arr();
            foreach (List<Prop> r in Items("savedRoads"))
            {
                w.Arr(); List<Prop> pos = Sub(Sub(r, "Curves"), "position"); if (pos != null) foreach (List<Prop> pt in SubArr(pos, "Points")) { double[] o = V(pt, "OutVal"); w.Num(o[0], 0).Num(o[1], 0); }
                w.EndArr();
            }
            w.EndArr();
            { RawArray tr = Gvas.Val(root, "toppledTrees2D") as RawArray; w.Key("trees").Arr(); if (tr != null && tr.ElemSize == 16) for (int k = 0; k < tr.Count; k++) w.Num(BitConverter.ToDouble(tr.Data, k * 16), 0).Num(BitConverter.ToDouble(tr.Data, k * 16 + 8), 0); w.EndArr(); }

            { List<double[]> lr = Library.RoadsFor(S(root, "LevelName")); w.Key("learnedRoads").Arr(); int stepR = Math.Max(1, lr.Count / 9000); for (int k = 0; k < lr.Count; k += stepR) w.Num(lr[k][0], 0).Num(lr[k][1], 0); w.EndArr(); }
            RetinueJson(w);
            w.Key("mercs").Arr(); foreach (List<Prop> m in Items("availableMercs")) w.Obj().P("name", S(m, "Name")).P("cost", I(m, "cost")).P("arrivesIn", I(m, "arrivesIn")).End(); w.EndArr();
            w.Key("relations").Arr(); foreach (List<Prop> m in Items("relationshipTags")) w.Obj().P("a", I(m, "pawnA_setupIndex")).P("b", I(m, "pawnB_setupIndex")).P("tag", S(m, "Tag")).End(); w.EndArr();
            w.Key("reserves"); ReserveRows(w);   // the game's hunting and fishing reserves against its own defaults (Reserve.cs)
            w.End(); return w.ToString();
        }

        // ---------------- node operations ----------------
        List<Prop> Node(int i) { List<List<Prop>> n = Nodes; if (i < 0 || i >= n.Count) throw new UserError("no such resource node"); return n[i]; }
        void Shift(object raw, double dx, double dy, double dz) { RawStruct s = raw as RawStruct; if (s == null || s.Data.Length < 24) return; double[] v = Gvas.Vec(s); if (!Sane(v)) return; SetVec(s, v[0] + dx, v[1] + dy, v[2] + dz); }
        void ShiftT(List<Prop> transform, double dx, double dy, double dz) { if (transform != null) Shift(Gvas.Val(transform, "Translation"), dx, dy, dz); }

        void ShiftBuilding(List<Prop> b, double dx, double dy, double dz)
        {
            ShiftT(Sub(b, "transf"), dx, dy, dz); ShiftVecArray(Gvas.Val(b, "fieldBorderPoints"), dx, dy, dz); ShiftVecArray(Gvas.Val(b, "FieldPoints"), dx, dy, dz); ShiftVecArray(Gvas.Val(b, "inventoryBelongLocations"), dx, dy, dz);
            Shift(Gvas.Val(b, "workAreaCenter"), dx, dy, dz); ShiftT(Sub(b, "residentialPrimaryBuildingTransform"), dx, dy, dz); ShiftT(Sub(b, "residentialSecondaryBuildingTransform"), dx, dy, dz);
            foreach (List<Prop> e in SubArr(b, "Extensions")) { ShiftT(Sub(e, "transf"), dx, dy, dz); ShiftVecArray(Gvas.Val(e, "FieldPoints"), dx, dy, dz); ShiftVecArray(Gvas.Val(e, "cornerPoints"), dx, dy, dz); ShiftVecArray(Gvas.Val(e, "triangulated"), dx, dy, dz); }
            foreach (List<Prop> st in SubArr(b, "stallTransforms")) ShiftT(st, dx, dy, dz);
        }
        void ShiftUnit(List<Prop> u, double dx, double dy, double dz)
        {
            ShiftT(Sub(u, "transf"), dx, dy, dz); List<Prop> fl = Sub(u, "finalLocation"); if (fl != null) Shift(Gvas.Val(fl, "Pos"), dx, dy, dz);
            foreach (List<Prop> pp in SubArr(u, "Path")) Shift(Gvas.Val(pp, "Pos"), dx, dy, dz);
            foreach (List<Prop> pp in SubArr(u, "LeadingPath")) Shift(Gvas.Val(pp, "Pos"), dx, dy, dz);
            ShiftVecArray(Gvas.Val(u, "checkpoints"), dx, dy, dz); Shift(Gvas.Val(u, "rallyingLocation"), dx, dy, dz); Shift(Gvas.Val(u, "retreatLocation"), dx, dy, dz);
            List<Prop> task = Sub(u, "Task");
            if (task != null)
            {
                foreach (string k in new string[] { "TargetLocation", "finalLocation" }) { List<Prop> pt = Sub(task, k); if (pt != null) Shift(Gvas.Val(pt, "Pos"), dx, dy, dz); }
                foreach (string k in new string[] { "targetEntityLocation", "resourceLocation" }) Shift(Gvas.Val(task, k), dx, dy, dz);
            }
        }
        void ShiftSquad(List<Prop> q, double dx, double dy, double dz)
        {
            foreach (string k in new string[] { "Center", "smoothCenter", "TargetLocation", "campLocation", "lastSquadTargetPosition" }) Shift(Gvas.Val(q, k), dx, dy, dz);
            foreach (string k in new string[] { "line", "lastCommandedLine", "lastMergeLine" }) { List<Prop> seg = Sub(q, k); if (seg != null) { Shift(Gvas.Val(seg, "A"), dx, dy, dz); Shift(Gvas.Val(seg, "B"), dx, dy, dz); } }
        }
        void MoveNodeLinked(List<Prop> node, List<Prop> pond, List<Prop> squad, double x, double y)
        {
            double[] loc = V(node, "Location"); double dx = x - loc[0], dy = y - loc[1];
            double dz = TerrainDelta(loc[0], loc[1], x, y);
            int oldRegion = NodeRegion(node), newRegion = RegionAt(x, y);
            Shift(Gvas.Val(node, "Location"), dx, dy, dz);
            double[] rc = newRegion >= 0 ? V(Regions[newRegion], "Center") : null;
            foreach (List<Prop> c in SubArr(node, "savedResources"))
            {
                ShiftT(Sub(c, "transf"), dx, dy, dz); Shift(Gvas.Val(c, "belongsToPos"), dx, dy, dz);
                if (newRegion != oldRegion && rc != null) { RawStruct rp = Gvas.Val(c, "regionPos") as RawStruct; if (rp != null) SetVec(rp, rc[0], rc[1], rc[2]); }
            }
            if (pond != null) ShiftBuilding(pond, dx, dy, dz);
            if (squad != null)
            {
                int id = I(squad, "ID"); ShiftSquad(squad, dx, dy, dz);
                if (newRegion != oldRegion && rc != null) { RawStruct o = Gvas.Val(squad, "originRegionLocation") as RawStruct; if (o != null && Sane(Gvas.Vec(o))) SetVec(o, rc[0], rc[1], Gvas.Vec(o)[2]); }
                foreach (List<Prop> u in Units) if (I(u, "squadID") == id) { ShiftUnit(u, dx, dy, dz); if (newRegion != oldRegion && rc != null) { RawStruct mp = Gvas.Val(u, "migratedToPos") as RawStruct; if (mp != null && Sane(Gvas.Vec(mp))) SetVec(mp, rc[0], rc[1], Gvas.Vec(mp)[2]); } }
            }
        }
        public void MoveNode(int i, double x, double y)
        {
            List<Prop> n = Node(i); int pb = PondBuildingFor(n), sq = SquadIndexById(I(n, "squadID"));
            int from = NodeRegion(n);
            MoveNodeLinked(n, pb >= 0 ? Buildings[pb] : null, sq >= 0 ? Squads[sq] : null, x, y);
            int to = RegionAt(x, y); if (to != from) { string t = EnumShort(S(n, "nodeType")); SyncStrength(from, t); SyncStrength(to, t); }
        }
        // a region shows a strength exactly when it holds a crowned node of that kind
        public void SyncStrength(int region, string type)
        {
            if (region < 0) return; bool has = false;
            foreach (List<Prop> n in Nodes) { if (EnumShort(S(n, "nodeType")) != type || !Bo(n, "bRichNode")) continue; if (NodeRegion(n) == region) { has = true; break; } }
            SetRegionTag(region, StrengthTag(type), has);
        }
        public void SwapNodes(int a, int b)
        {
            double[] pa = V(Node(a), "Location"), pb = V(Node(b), "Location"); MoveNode(a, pb[0], pb[1]); MoveNode(b, pa[0], pa[1]);
        }
        static string StrengthTag(string type) { return "strength_" + type; }
        public void SetRegionTag(int region, string tag, bool on)
        {
            if (region < 0) return; List<Prop> r = Regions[region];
            foreach (string arr in new string[] { "regionTags", "Tags" })
            {
                StringArray a = Gvas.Val(r, arr) as StringArray; if (a == null) continue; int at = -1; for (int k = 0; k < a.Items.Count; k++) if (Gvas.Clean(a.Items[k]) == tag) at = k;
                if (on && at < 0) ListInsert(a.Items, a.Items.Count, tag); else if (!on && at >= 0) ListRemove(a.Items, at);
            }
        }
        public void SetRegionTags(int region, List<string> tags)
        {
            List<Prop> r = Regions[region];
            foreach (string arr in new string[] { "regionTags", "Tags" }) { StringArray a = Gvas.Val(r, arr) as StringArray; if (a == null) continue; while (a.Items.Count > 0) ListRemove(a.Items, a.Items.Count - 1); foreach (string t in tags) ListInsert(a.Items, a.Items.Count, t); }
        }
        public void RenameRegion(int region, string name)
        {
            List<Prop> r = Regions[region]; string old = S(r, "CustomName"); SetP(r, "CustomName", name);
            foreach (List<Prop> pl in Items("productionLogs")) if (S(pl, "regionName") == old) SetP(pl, "regionName", name);
        }

        public void SetNodeRich(int i, bool rich, bool syncTag)
        {
            List<Prop> n = Node(i); string type = EnumShort(S(n, "nodeType")); double[] loc = V(n, "Location");
            SetP(n, "bRichNode", rich); int rc = I(n, "resourceCount"); List<List<Prop>> ch = SubArr(n, "savedResources");
            switch (type)
            {
                case "Clay": case "Iron": case "Salt": if (rich && rc < 600) SetP(n, "resourceCount", 1180); else if (!rich && rc >= 600) SetP(n, "resourceCount", 118); break;
                case "Stone": foreach (List<Prop> c in ch) SetP(c, "amt", rich ? 149 : 15); break;
                case "Fish": case "Eel": foreach (List<Prop> c in ch) { SetP(c, "amt", rich ? 20 : 10); SetP(c, "capacity", rich ? 26 : 13); } break;
                case "Berries": foreach (List<Prop> c in ch) SetP(c, "capacity", rich ? 17 : 8); break;
                case "Mushrooms": foreach (List<Prop> c in ch) SetP(c, "capacity", rich ? 10 : 3); break;
                case "SmallGame": SetHerd(n, rich ? 27 : 17); break;
            }
            if (syncTag) SyncStrength(NodeRegion(n), type);
        }
        void SetHerd(List<Prop> node, int size)
        {
            int si = SquadIndexById(I(node, "squadID")); if (si < 0) return; List<Prop> sq = Squads[si]; int id = I(sq, "ID"); SetP(sq, "maxSize", size);
            List<List<Prop>> us = Units; List<int> mine = new List<int>(); for (int k = 0; k < us.Count; k++) if (I(us[k], "squadID") == id) mine.Add(k);
            if (mine.Count == 0) return; Random rnd = new Random(id * 7919 + size);
            for (int k = mine.Count; k < size; k++) { List<Prop> u = Gvas.CloneProps(us[mine[rnd.Next(mine.Count)]]); JitterUnit(u, rnd.Next(-400, 400), rnd.Next(-400, 400)); ListInsert(us, us.Count, u); }
            for (int k = mine.Count - 1; k >= size; k--) RemoveUnit(mine[k]);
        }
        void JitterUnit(List<Prop> u, double dx, double dy)
        {
            // direct edits on a not-yet-inserted clone need no undo records
            List<Prop> tr = Sub(u, "transf"); RawStruct t = tr == null ? null : Gvas.Val(tr, "Translation") as RawStruct; if (t != null) { double[] v = Gvas.Vec(t); Gvas.SetVec(t, v[0] + dx, v[1] + dy, v[2]); }
            List<Prop> fl = Sub(u, "finalLocation"); RawStruct f = fl == null ? null : Gvas.Val(fl, "Pos") as RawStruct; if (f != null && t != null) { double[] v = Gvas.Vec(t); Gvas.SetVec(f, v[0], v[1], v[2]); }
            StructArray path = Gvas.Val(u, "Path") as StructArray; if (path != null) path.Items.Clear();
        }
        void RemoveUnit(int index)
        {
            List<List<Prop>> us = Units; ListRemove(us, index);
            foreach (List<Prop> u in us)
            {
                List<Prop> task = Sub(u, "Task"); if (task != null) { int t = I(task, "targetUnitIndex"); if (t == index) SetP(task, "targetUnitIndex", -1); else if (t > index) SetP(task, "targetUnitIndex", t - 1); }
                int h = I(u, "HoundOwnerIndex"); if (h == index) SetP(u, "HoundOwnerIndex", -1); else if (h > index) SetP(u, "HoundOwnerIndex", h - 1);
            }
        }

        public void SetNodeAmount(int i, int amount)
        {
            List<Prop> n = Node(i); string type = EnumShort(S(n, "nodeType")); List<List<Prop>> ch = SubArr(n, "savedResources");
            if (type == "Clay" || type == "Iron" || type == "Salt") { SetP(n, "resourceCount", amount); return; }
            if (type == "SmallGame") { SetHerd(n, Math.Max(1, Math.Min(120, amount))); return; }
            if (ch.Count == 0) throw new UserError("this node has no stock to set");
            int per = amount / ch.Count, extra = amount % ch.Count;
            for (int k = 0; k < ch.Count; k++) { int a = per + (k < extra ? 1 : 0); if (type == "Stone") SetP(ch[k], "amt", a); else { SetP(ch[k], "capacity", a); if (type == "Fish" || type == "Eel") SetP(ch[k], "amt", Math.Min(I(ch[k], "amt") == 0 ? a : Math.Max(I(ch[k], "amt"), 1), a)); } }
        }

        public int CloneNode(int i, double x, double y)
        {
            List<Prop> src = Node(i); List<Prop> n = Gvas.CloneProps(src); List<List<Prop>> ns = Nodes;
            int pb = PondBuildingFor(src), si = SquadIndexById(I(src, "squadID")); List<Prop> pond = null, squad = null;
            if (pb >= 0) { pond = Gvas.CloneProps(Buildings[pb]); ListInsert(Buildings, Buildings.Count, pond); }
            if (si >= 0)
            {
                int maxId = 0; foreach (List<Prop> q in Squads) maxId = Math.Max(maxId, I(q, "ID")); foreach (List<Prop> u in Units) maxId = Math.Max(maxId, I(u, "squadID"));
                int oldId = I(Squads[si], "ID"), newId = maxId + 1; squad = Gvas.CloneProps(Squads[si]); Gvas.Find(squad, "ID").Value = newId; Gvas.Find(n, "squadID").Value = newId;
                ListInsert(Squads, Squads.Count, squad);
                List<List<Prop>> us = Units; int count = us.Count;
                for (int k = 0; k < count; k++) if (I(us[k], "squadID") == oldId)
                    { List<Prop> u = Gvas.CloneProps(us[k]); foreach (string f in new string[] { "squadID", "assignedSquadID", "assignedEquippedSquadID" }) { Prop p = Gvas.Find(u, f); if (p != null && p.Value is int && (int)p.Value == oldId) p.Value = newId; } ListInsert(us, us.Count, u); }
            }
            ListInsert(ns, ns.Count, n);
            MoveNodeLinked(n, pond, squad, x, y);
            return ns.Count - 1;
        }
        public void DeleteNode(int i)
        {
            List<Prop> n = Node(i); int pb = PondBuildingFor(n), si = SquadIndexById(I(n, "squadID"));
            if (pb >= 0) ListRemove(Buildings, pb);
            if (si >= 0) { int id = I(Squads[si], "ID"); ListRemove(Squads, si); List<List<Prop>> us = Units; for (int k = us.Count - 1; k >= 0; k--) if (I(us[k], "squadID") == id) RemoveUnit(k); }
            ListRemove(Nodes, i);
        }

        // ---------------- buildings, goods ----------------
        List<Prop> Building(int i) { List<List<Prop>> b = Buildings; if (i < 0 || i >= b.Count) throw new UserError("no such building"); return b[i]; }
        public void MoveBuilding(int i, double x, double y) { List<Prop> b = Building(i); double[] p = V(Sub(b, "transf"), "Translation"); ShiftBuilding(b, x - p[0], y - p[1], TerrainDelta(p[0], p[1], x, y)); }
        public void DeleteBuilding(int i) { Building(i); ListRemove(Buildings, i); }
        static Prop IntProp(string name, int v) { Prop p = new Prop(); p.Name = name; p.Type = new TypeName(); p.Type.Name = "IntProperty"; p.Value = v; return p; }
        public void SetGood(int building, int type, int amt)
        {
            List<Prop> b = Building(building); StructArray inv = Gvas.Val(b, "Inventory") as StructArray; if (inv == null) throw new UserError("this building has no inventory");
            for (int k = 0; k < inv.Items.Count; k++) if (I(inv.Items[k], "Type") == type) { if (amt <= 0) ListRemove(inv.Items, k); else SetP(inv.Items[k], "amt", amt); return; }
            if (amt <= 0) return;
            List<Prop> g = new List<Prop>(); g.Add(IntProp("Type", type)); g.Add(IntProp("amt", amt)); ListInsert(inv.Items, inv.Items.Count, g);
        }

        // ---------------- calendar ----------------
        // mode "calendar": change the date shown in game, keep elapsed-day counters. mode "elapsed": also shift daysTotal by the same amount.
        public void SetDate(int day, int year, string mode)
        {
            List<Prop> root = Doc.Root; day = Math.Max(1, Math.Min(365, day)); year = Math.Max(1, year);
            int oldAbs = (I(root, "Year") - 1) * 365 + I(root, "day"), newAbs = (year - 1) * 365 + day, delta = newAbs - oldAbs;
            SetP(root, "day", day); SetP(root, "Year", year);
            if (mode == "elapsed" && Gvas.Find(root, "daysTotal") != null) SetP(root, "daysTotal", Math.Max(0, I(root, "daysTotal") + delta));
            if (mode == "elapsed" && Gvas.Find(root, "monthsTotal") != null) SetP(root, "monthsTotal", Math.Max(0, I(root, "monthsTotal") + delta / 30));
        }
    }
}
