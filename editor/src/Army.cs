// Domesday - squads, bandit camps, the retinue, single units, pond resizing, and adding new nodes (borrowing from other saves when needed).
using System;
using System.Collections.Generic;
using System.Globalization;

namespace Domesday
{
    public partial class Session
    {
        static readonly string[] NodeTypes = { "Clay", "Stone", "Iron", "Salt", "Berries", "Mushrooms", "Fish", "Eel", "SmallGame" };

        // ---------------- lookups ----------------
        List<Prop> Squad(int i) { List<List<Prop>> q = Squads; if (i < 0 || i >= q.Count) throw new UserError("no such squad"); return q[i]; }
        static string SquadType(List<Prop> q) { return EnumShort(S(q, "squadType")); }
        public string SquadLabel(int i) { List<List<Prop>> q = Squads; if (i < 0 || i >= q.Count) return "squad " + i; string n = S(q[i], "Name"); return n.Length > 0 ? n : SquadType(q[i]) + " squad"; }

        // an encamped squad points at its camp by position
        public int SquadCamp(List<Prop> q)
        {
            double[] c = V(q, "campLocation"); if (!Sane(c)) return -1;
            int best = -1; double bd = 900; List<List<Prop>> bl = Buildings;
            for (int i = 0; i < bl.Count; i++) { double[] v = V(Sub(bl[i], "transf"), "Translation"); double d = Dist(v[0], v[1], c[0], c[1]); if (I(bl[i], "bType") != 100) d += 400; if (d < bd) { bd = d; best = i; } }
            return best;
        }
        static bool UnitInSquad(List<Prop> u, int id) { return id > 0 && (I(u, "squadID") == id || I(u, "assignedSquadID") == id || I(u, "assignedEquippedSquadID") == id); }
        List<int> SquadUnits(int id) { List<int> r = new List<int>(); List<List<Prop>> us = Units; for (int k = 0; k < us.Count; k++) if (UnitInSquad(us[k], id)) r.Add(k); return r; }
        int NodeOfSquad(int id) { if (id <= 0) return -1; List<List<Prop>> ns = Nodes; for (int i = 0; i < ns.Count; i++) if (I(ns[i], "squadID") == id) return i; return -1; }
        int NextSquadId()
        {
            int m = 0;
            foreach (List<Prop> q in Squads) m = Math.Max(m, I(q, "ID"));
            foreach (List<Prop> u in Units) { m = Math.Max(m, I(u, "squadID")); m = Math.Max(m, I(u, "assignedSquadID")); m = Math.Max(m, I(u, "assignedEquippedSquadID")); }
            foreach (List<Prop> n in Nodes) m = Math.Max(m, I(n, "squadID"));
            foreach (List<Prop> r in Regions) m = Math.Max(m, I(r, "retinueSquadID"));
            return m + 1;
        }
        int BanditLord() { List<List<Prop>> ls = Lords; for (int i = 0; i < ls.Count; i++) if (Bo(ls[i], "isBandit")) return i; return -1; }

        // direct edits on clones that are not in the document yet (no undo records needed)
        static void Put(List<Prop> l, string name, long v)
        {
            Prop p = Gvas.Find(l, name); if (p == null) return; object o = p.Value;
            if (o is int) p.Value = (int)v; else if (o is long) p.Value = v; else if (o is byte) p.Value = (byte)v; else if (o is float) p.Value = (float)v; else if (o is double) p.Value = (double)v; else if (o is uint) p.Value = (uint)v; else if (o is short) p.Value = (short)v;
        }
        static void PutBool(List<Prop> l, string name, bool v) { Prop p = Gvas.Find(l, name); if (p != null && p.Value is bool) p.Value = v; }
        static void ClearArr(List<Prop> l, string name)
        {
            object o = Gvas.Val(l, name);
            if (o is RawArray) { RawArray a = (RawArray)o; a.Count = 0; a.Data = new byte[0]; }
            else if (o is StructArray) ((StructArray)o).Items.Clear();
            else if (o is StringArray) ((StringArray)o).Items.Clear();
        }
        static void RelinkUnit(List<Prop> u, int oldId, int newId)
        {
            foreach (string f in new string[] { "squadID", "assignedSquadID", "assignedEquippedSquadID" }) { Prop p = Gvas.Find(u, f); if (p != null && p.Value is int && (int)p.Value == oldId) p.Value = newId; }
            Put(u, "HoundOwnerIndex", -1); List<Prop> task = Sub(u, "Task"); if (task != null) Put(task, "targetUnitIndex", -1);
        }

        // ---------------- other saves as donors ----------------
        delegate bool DonorTest(Session other);
        Session FindDonor(DonorTest test)
        {
            string ver = S(Doc.Root, "Version"), level = S(Doc.Root, "LevelName"); List<SlotInfo> all = Library.Scan(false);
            for (int pass = 0; pass < 2; pass++)
                foreach (SlotInfo si in all)
                {
                    if (si.Slot == SourceSlot || si.Slot == Slot || !si.HasMain || si.Error != null || si.Version != ver) continue;
                    if ((si.Level == level) != (pass == 0)) continue;   // same map first
                    Session o; try { o = Session.Open(Dir, si.Slot); } catch { continue; }
                    bool ok; try { ok = test(o); } catch { ok = false; }
                    if (ok) return o;
                }
            return null;
        }

        // ---------------- placement checks ----------------
        // 0 = fine, 1 = too close to a road, 2 = in water
        int PlaceProblem(Survey sv, List<double[]> marks, List<double[]> learned, double x, double y, double clear)
        {
            if (sv != null && MapData.InWater(sv, x, y)) return 2;
            if (clear > 0) { double d = Library.RoadDistance(marks, learned, x, y); if (sv != null) d = Math.Min(d, MapData.RoadDist(sv, x, y)); if (d < clear) return 1; }
            return 0;
        }
        // nudges a spot to the nearest place that is on dry ground and clear of roads; returns a sentence for the report ("" when nothing changed)
        string PlaceFix(ref double x, ref double y, double clear, bool force)
        {
            string level = S(Doc.Root, "LevelName"); Survey sv = MapData.Get(level); List<double[]> marks = Library.Marks(level), learned = Library.RoadsFor(level);
            if (double.IsNaN(x) || double.IsNaN(y) || Math.Abs(x) > 126000 || Math.Abs(y) > 126000) throw new UserError("that spot is outside the map");
            if (force) clear = 0;
            int p = PlaceProblem(sv, marks, learned, x, y, clear); if (p == 0) return "";
            for (double r = 500; r <= 20000; r += 500)
            {
                int steps = Math.Max(8, (int)(r / 350));
                for (int k = 0; k < steps; k++)
                {
                    double a = k * 2 * Math.PI / steps, nx = x + Math.Cos(a) * r, ny = y + Math.Sin(a) * r;
                    if (Math.Abs(nx) > 126000 || Math.Abs(ny) > 126000 || PlaceProblem(sv, marks, learned, nx, ny, clear) != 0) continue;
                    x = nx; y = ny; return p == 2 ? " Moved " + Math.Round(r / 100) + " m onto dry ground." : " Moved " + Math.Round(r / 100) + " m to keep clear of a road.";
                }
            }
            if (p == 2) throw new UserError("that spot is in water and there is no dry ground within 200 m");
            return " Note: this is closer than " + Math.Round(clear / 100) + " m to a road, and no clear spot was found within 200 m.";
        }
        public string PlaceCheckJson(double x, double y)
        {
            string level = S(Doc.Root, "LevelName"); Survey sv = MapData.Get(level); List<double[]> marks = Library.Marks(level), learned = Library.RoadsFor(level);
            bool water = sv != null && MapData.InWater(sv, x, y); double wd = sv == null ? double.MaxValue : MapData.WaterDist(sv, x, y);
            double rd = Library.RoadDistance(marks, learned, x, y); if (sv != null) rd = Math.Min(rd, MapData.RoadDist(sv, x, y));
            double slope = sv == null ? double.NaN : MapData.Slope(sv, x, y);
            if (double.IsNaN(slope)) { int c0, c1, c2, c3; double a = EstZ(x - 600, y, out c0), b = EstZ(x + 600, y, out c1), c = EstZ(x, y - 600, out c2), d = EstZ(x, y + 600, out c3); if (c0 > 0 && c1 > 0 && c2 > 0 && c3 > 0) slope = Math.Sqrt((b - a) * (b - a) + (d - c) * (d - c)) / 1200.0; }
            JW w = new JW(); w.Obj().P("water", water);
            if (wd < 1e12) w.PN("riverDist", wd, 0); else w.Key("riverDist").Null();
            if (rd < 1e12) w.PN("roadDist", rd, 0); else w.Key("roadDist").Null();
            if (!double.IsNaN(slope)) w.PN("slope", slope, 3); else w.Key("slope").Null();
            double ht = sv == null ? double.NaN : MapData.Height(sv, x, y);
            if (!double.IsNaN(ht)) w.PN("height", ht, 0); else w.Key("height").Null();
            w.P("survey", sv != null).End(); return w.ToString();
        }

        // ---------------- squads ----------------
        public void MoveSquad(int i, double x, double y)
        {
            List<Prop> q = Squad(i); int id = I(q, "ID"); int ni = NodeOfSquad(id);
            if (ni >= 0) { MoveNode(ni, x, y); return; }   // a herd travels with its node
            double[] c = V(q, "Center"); int camp = SquadCamp(q); List<int> mine = SquadUnits(id);
            if (!Sane(c)) { if (camp >= 0) c = V(Sub(Buildings[camp], "transf"), "Translation"); else if (mine.Count > 0) c = V(Sub(Units[mine[0]], "transf"), "Translation"); else throw new UserError("this squad has no position to move"); }
            double dx = x - c[0], dy = y - c[1], dz = TerrainDelta(c[0], c[1], x, y);
            ShiftSquad(q, dx, dy, dz);
            foreach (int k in mine) ShiftUnit(Units[k], dx, dy, dz);
            if (camp >= 0) ShiftBuilding(Buildings[camp], dx, dy, dz);
        }

        public void DeleteSquad(int i)
        {
            List<Prop> q = Squad(i); int id = I(q, "ID"); string type = SquadType(q); int ni = NodeOfSquad(id);
            if (ni >= 0) { DeleteNode(ni); return; }
            if (type == "Militia" || type == "Retinue") throw new UserError("a " + type.ToLowerInvariant() + " is made of a settlement's own people and cannot be deleted here");
            int camp = SquadCamp(q); if (camp >= 0) ListRemove(Buildings, camp);
            List<List<Prop>> us = Units; for (int k = us.Count - 1; k >= 0; k--) if (UnitInSquad(us[k], id)) RemoveUnit(k);
            ListRemove(Squads, Squads.IndexOf(q));
            foreach (List<Prop> o in Squads) { if (I(o, "targetSquadID") == id) SetP(o, "targetSquadID", 0); if (I(o, "targetSquad") == id) SetP(o, "targetSquad", 0); }
            foreach (List<Prop> l in Lords) foreach (List<Prop> g in SubArr(l, "ctrlGroup")) { StructArray sa = Gvas.Val(g, "squads") as StructArray; if (sa == null) continue; for (int k = sa.Items.Count - 1; k >= 0; k--) if (I(sa.Items[k], "Value") == id) ListRemove(sa.Items, k); }
        }

        public string SetSquadSize(int i, int size)
        {
            List<Prop> q = Squad(i); int id = I(q, "ID"); string type = SquadType(q); size = Math.Max(1, Math.Min(200, size));
            if (type == "Militia") throw new UserError("militia are villagers; change the settlement's families instead");
            List<List<Prop>> us = Units; List<int> mine = SquadUnits(id);
            if (mine.Count == 0) throw new UserError("this squad has no units in the save to copy");
            Random rnd = new Random(id * 7919 + size);
            for (int k = mine.Count; k < size; k++) { List<Prop> u = Gvas.CloneProps(us[mine[rnd.Next(mine.Count)]]); JitterUnit(u, rnd.Next(-400, 400), rnd.Next(-400, 400)); Put(u, "HoundOwnerIndex", -1); List<Prop> task = Sub(u, "Task"); if (task != null) Put(task, "targetUnitIndex", -1); ListInsert(us, us.Count, u); }
            for (int k = mine.Count - 1; k >= size; k--) RemoveUnit(mine[k]);
            if (type == "Wildlife" || type == "Bandits" || size > I(q, "maxSize")) SetP(q, "maxSize", size);
            return SquadLabel(i) + " now has " + size + " units";
        }

        static int BanditDonor(Session s)
        {
            int best = -1, bs = -1; List<List<Prop>> qs = s.Squads;
            for (int i = 0; i < qs.Count; i++)
            {
                if (SquadType(qs[i]) != "Bandits") continue; int id = I(qs[i], "ID"), alive = 0;
                foreach (List<Prop> u in s.Units) if (I(u, "squadID") == id && !Bo(u, "dead")) alive++;
                if (alive == 0) continue;
                int score = alive + (s.SquadCamp(qs[i]) >= 0 ? 1000 : 0) + (EnumShort(S(qs[i], "Control")) == "Encamped" ? 500 : 0);
                if (score > bs) { bs = score; best = i; }
            }
            return best;
        }

        public string AddBandits(double x, double y, int size, bool force)
        {
            int lord = BanditLord(); if (lord < 0) throw new UserError("this save has no outlaw faction to own a camp");
            string note = PlaceFix(ref x, ref y, 3500, force);
            Session src = this; int di = BanditDonor(this);
            if (di < 0) { src = FindDonor(delegate (Session o) { return BanditDonor(o) >= 0; }); if (src == null) throw new UserError("there is no bandit squad to copy, in this save or in any other save of this game version"); di = BanditDonor(src); }
            List<Prop> dq = src.Squads[di]; int oldId = I(dq, "ID"), newId = NextSquadId(), dcamp = src.SquadCamp(dq); long days = I(Doc.Root, "daysTotal");

            List<Prop> q = Gvas.CloneProps(dq);
            Put(q, "ID", newId); Put(q, "ownerPawnSetupIndex", lord); Put(q, "targetSquadID", 0); Put(q, "targetSquad", 0); Put(q, "splitFromSquad", 0); Put(q, "ralliedOnDay", days); Put(q, "lootValue", 0);
            ClearArr(q, "killTimes"); ClearArr(q, "deathTimes"); ClearArr(q, "engagedSquads"); PutBool(q, "isEngaged", false); PutBool(q, "enemySpotted", false); PutBool(q, "bGoingHome", false); Put(q, "engagementPercentage", 0);
            List<Prop> camp = null; if (dcamp >= 0) { camp = Gvas.CloneProps(src.Buildings[dcamp]); Put(camp, "ownerPawnID", lord); }
            List<List<Prop>> fresh = new List<List<Prop>>();
            foreach (List<Prop> du in src.Units)
            {
                if (I(du, "squadID") != oldId || Bo(du, "dead")) continue; List<Prop> u = Gvas.CloneProps(du);
                RelinkUnit(u, oldId, newId); Put(u, "squadID", newId); Put(u, "assignedSquadID", newId); Put(u, "assignedEquippedSquadID", newId); Put(u, "ownerPawnSetupIndex", lord);
                Put(u, "hp", 100); PutBool(u, "dead", false); PutBool(u, "deadAndAnimationFinished", false); Put(u, "DaysTotalWhenBorn", days);
                fresh.Add(u);
            }
            ListInsert(Squads, Squads.Count, q); int qi = Squads.Count - 1;
            if (camp != null) ListInsert(Buildings, Buildings.Count, camp);
            foreach (List<Prop> u in fresh) ListInsert(Units, Units.Count, u);

            double[] origin = camp != null ? V(Sub(camp, "transf"), "Translation") : V(q, "Center");
            bool sameLevel = S(src.Doc.Root, "LevelName") == S(Doc.Root, "LevelName"); int conf; double ez = EstZ(x, y, out conf);
            double dx = x - origin[0], dy = y - origin[1], dz = sameLevel ? TerrainDelta(origin[0], origin[1], x, y) : (conf > 0 ? ez - origin[2] : 0);
            ShiftSquad(q, dx, dy, dz); if (camp != null) ShiftBuilding(camp, dx, dy, dz); foreach (List<Prop> u in fresh) ShiftUnit(u, dx, dy, dz);
            int count = fresh.Count; if (size > 0 && size != count) { SetSquadSize(qi, size); count = Math.Max(1, Math.Min(200, size)); }
            return "Added a bandit camp with " + count + " brigands" + (camp == null ? " (no camp building to copy)" : "") + (src != this ? ", copied from " + src.Slot : "") + "." + note;
        }

        // ---------------- adding nodes ----------------
        void PlaceLinked(List<Prop> node, List<Prop> pond, List<Prop> squad, double x, double y, double dz)
        {
            double[] loc = V(node, "Location"); double dx = x - loc[0], dy = y - loc[1]; int region = RegionAt(x, y);
            double[] rc = region >= 0 ? V(Regions[region], "Center") : null;
            Shift(Gvas.Val(node, "Location"), dx, dy, dz);
            foreach (List<Prop> c in SubArr(node, "savedResources"))
            {
                ShiftT(Sub(c, "transf"), dx, dy, dz); Shift(Gvas.Val(c, "belongsToPos"), dx, dy, dz);
                if (rc != null) { RawStruct rp = Gvas.Val(c, "regionPos") as RawStruct; if (rp != null) SetVec(rp, rc[0], rc[1], rc[2]); }
            }
            if (pond != null) ShiftBuilding(pond, dx, dy, dz);
            if (squad != null)
            {
                int id = I(squad, "ID"); ShiftSquad(squad, dx, dy, dz);
                if (rc != null) { RawStruct o = Gvas.Val(squad, "originRegionLocation") as RawStruct; if (o != null && Sane(Gvas.Vec(o))) SetVec(o, rc[0], rc[1], rc[2]); }
                foreach (List<Prop> u in Units) if (I(u, "squadID") == id) { ShiftUnit(u, dx, dy, dz); if (rc != null) { RawStruct mp = Gvas.Val(u, "migratedToPos") as RawStruct; if (mp != null && Sane(Gvas.Vec(mp))) SetVec(mp, rc[0], rc[1], rc[2]); } }
            }
        }

        static int NodeDonor(Session s, string type, bool rich)
        {
            int best = -1, bs = -1; List<List<Prop>> ns = s.Nodes;
            for (int i = 0; i < ns.Count; i++)
            {
                if (EnumShort(S(ns[i], "nodeType")) != type) continue; int score = 1 + (Bo(ns[i], "bRichNode") == rich ? 2 : 0);
                if (NeedsPieces(type)) score += Math.Min(40, SubArr(ns[i], "savedResources").Count) * 2;   // a worked-out deposit makes a poor template
                if (type == "Fish") score += s.PondBuildingFor(ns[i]) >= 0 ? 200 : 0;
                if (type == "SmallGame") { int id = I(ns[i], "squadID"), n = 0; foreach (List<Prop> u in s.Units) if (I(u, "squadID") == id) n++; if (id <= 0 || n == 0 || s.SquadIndexById(id) < 0) continue; score += 8; }
                if (score > bs) { bs = score; best = i; }
            }
            return best;
        }
        static bool NeedsPieces(string type) { return type == "Stone" || type == "Berries" || type == "Mushrooms" || type == "Fish" || type == "Eel"; }
        static bool NodeComplete(Session s, string type, int i) { return i >= 0 && (type != "Fish" || s.PondBuildingFor(s.Nodes[i]) >= 0) && (!NeedsPieces(type) || SubArr(s.Nodes[i], "savedResources").Count > 0); }

        int ImportNode(Session o, int j, double x, double y)
        {
            List<Prop> src = o.Nodes[j], n = Gvas.CloneProps(src); int pb = o.PondBuildingFor(src), si = o.SquadIndexById(I(src, "squadID")); List<Prop> pond = null, squad = null;
            if (pb >= 0) { pond = Gvas.CloneProps(o.Buildings[pb]); ListInsert(Buildings, Buildings.Count, pond); }
            if (si >= 0)
            {
                int oldId = I(o.Squads[si], "ID"), newId = NextSquadId(); squad = Gvas.CloneProps(o.Squads[si]); Put(squad, "ID", newId); Put(n, "squadID", newId);
                ClearArr(squad, "killTimes"); ClearArr(squad, "deathTimes"); ClearArr(squad, "engagedSquads");
                ListInsert(Squads, Squads.Count, squad);
                foreach (List<Prop> ou in o.Units) if (I(ou, "squadID") == oldId && !Bo(ou, "dead")) { List<Prop> u = Gvas.CloneProps(ou); RelinkUnit(u, oldId, newId); ListInsert(Units, Units.Count, u); }
            }
            ListInsert(Nodes, Nodes.Count, n);
            double[] loc = V(n, "Location"); bool sameLevel = S(o.Doc.Root, "LevelName") == S(Doc.Root, "LevelName"); int conf; double ez = EstZ(x, y, out conf);
            PlaceLinked(n, pond, squad, x, y, sameLevel ? TerrainDelta(loc[0], loc[1], x, y) : (conf > 0 ? ez - loc[2] : 0));
            return Nodes.Count - 1;
        }

        public string AddNode(string type, double x, double y, bool rich, bool force)
        {
            if (Array.IndexOf(NodeTypes, type) < 0) throw new UserError("unknown resource type '" + type + "'");
            string note; Survey sv = MapData.Get(S(Doc.Root, "LevelName"));
            if (type == "Eel" && sv != null && sv.Rivers.Count > 0)
            {
                // eels live in the river: snap to the nearest stretch of it
                if (Math.Abs(x) > 126000 || Math.Abs(y) > 126000) throw new UserError("that spot is outside the map");
                double px, py, d = MapData.NearestRiver(sv, x, y, out px, out py); if (d > 1e12) throw new UserError("this map has no river for eels");
                note = d > 300 ? " Moved " + Math.Round(d / 100) + " m into the river, where eels live." : ""; x = px; y = py;
            }
            else note = PlaceFix(ref x, ref y, type == "Fish" ? 6500 : (type == "SmallGame" ? 0 : 3500), force);
            int local = NodeDonor(this, type, rich), idx; string from = "";
            if (NodeComplete(this, type, local)) idx = CloneNode(local, x, y);
            else
            {
                Session o = FindDonor(delegate (Session s) { return NodeComplete(s, type, NodeDonor(s, type, rich)); });
                if (o != null) { idx = ImportNode(o, NodeDonor(o, type, rich), x, y); from = ", copied from " + o.Slot; }
                else if (local >= 0) { idx = CloneNode(local, x, y); note += type == "Fish" ? " No pond could be copied, so this is open-water fish." : " Only a worked-out " + type + " node could be copied."; }
                else throw new UserError("there is no " + type + " node to copy, in this save or in any other save of this game version");
            }
            // a new node starts with the full stock for its kind, whatever state the copied one was in
            SetNodeRich(idx, rich, false);
            if (type == "Clay" || type == "Iron" || type == "Salt") SetP(Node(idx), "resourceCount", rich ? 1180 : 118);
            SyncStrength(NodeRegion(Node(idx)), type);
            return "Added " + type + " as node " + idx + from + "." + note;
        }

        // ---------------- ponds ----------------
        void ScaleVecArray(object rawArray, double cx, double cy, double k)
        {
            RawArray a = rawArray as RawArray; if (a == null || a.Count == 0 || a.ElemSize != 24) return; byte[] nv = (byte[])a.Data.Clone();
            for (int i = 0; i < a.Count; i++) { int o = i * 24; double x = cx + (BitConverter.ToDouble(nv, o) - cx) * k, y = cy + (BitConverter.ToDouble(nv, o + 8) - cy) * k; Buffer.BlockCopy(BitConverter.GetBytes(x), 0, nv, o, 8); Buffer.BlockCopy(BitConverter.GetBytes(y), 0, nv, o + 8, 8); }
            SetBytes(a.Data, 0, nv);
        }
        public string ResizePond(int i, double radius)
        {
            List<Prop> n = Node(i); int pb = PondBuildingFor(n); if (pb < 0) throw new UserError("this node has no pond to resize");
            List<Prop> b = Buildings[pb]; RawArray border = Gvas.Val(b, "fieldBorderPoints") as RawArray;
            if (border == null || border.Count < 3 || border.ElemSize != 24) throw new UserError("this pond has no outline in the save");
            double cx = 0, cy = 0; for (int k = 0; k < border.Count; k++) { cx += BitConverter.ToDouble(border.Data, k * 24); cy += BitConverter.ToDouble(border.Data, k * 24 + 8); }
            cx /= border.Count; cy /= border.Count; double r0 = 0; for (int k = 0; k < border.Count; k++) r0 += Dist(BitConverter.ToDouble(border.Data, k * 24), BitConverter.ToDouble(border.Data, k * 24 + 8), cx, cy);
            r0 /= border.Count; if (r0 < 50) throw new UserError("this pond's outline is degenerate");
            radius = Math.Max(800, Math.Min(15000, radius)); double f = radius / r0; if (Math.Abs(f - 1) < 0.004) return "Pond unchanged";
            ScaleVecArray(border, cx, cy, f); ScaleVecArray(Gvas.Val(b, "FieldPoints"), cx, cy, f);
            foreach (List<Prop> e in SubArr(b, "Extensions")) { ScaleVecArray(Gvas.Val(e, "FieldPoints"), cx, cy, f); ScaleVecArray(Gvas.Val(e, "cornerPoints"), cx, cy, f); ScaleVecArray(Gvas.Val(e, "triangulated"), cx, cy, f); }
            int total = 0; double area = f * f;
            foreach (List<Prop> c in SubArr(n, "savedResources"))
            {
                List<Prop> tr = Sub(c, "transf"); RawStruct t = tr == null ? null : Gvas.Val(tr, "Translation") as RawStruct;
                if (t != null) { double[] v = Gvas.Vec(t); if (Sane(v)) SetVec(t, cx + (v[0] - cx) * f, cy + (v[1] - cy) * f, v[2]); }
                // stock follows the water surface: a normal pond holds about 11-13 fish per piece, a rich one 26
                int cap = Math.Max(3, Math.Min(80, (int)Math.Round(I(c, "capacity") * area))), amt = Math.Max(0, Math.Min(cap, (int)Math.Round(I(c, "amt") * area)));
                SetP(c, "capacity", cap); SetP(c, "amt", amt); total += cap;
            }
            return "Pond is now about " + Math.Round(radius * 2 / 100) + " m across and holds up to " + total + " fish";
        }

        // ---------------- units and the retinue ----------------
        void SetFloat(List<Prop> l, string name, double v) { Prop p = Gvas.Find(l, name); if (p == null) return; if (p.Value is double) SetVal(p, v); else if (p.Value is float) SetVal(p, (float)v); }
        public string SetUnit(int i, Req r)
        {
            List<List<Prop>> us = Units; if (i < 0 || i >= us.Count) throw new UserError("no such unit"); List<Prop> u = us[i];
            if (r.Has("name"))
            {
                Prop p = Gvas.Find(u, "CustomName"); if (p == null) throw new UserError("this unit has no name in the save");
                string nv = r.Str("name", "").Trim(); if (nv.Length > 40) nv = nv.Substring(0, 40); string old = p.Value as string;
                if (old != null && old.Length > 0 && old[0] == (char)0xE000) nv = (char)0xE000 + nv;
                if (!(old == null && nv.Length == 0)) SetVal(p, nv);
            }
            if (r.Has("melee")) SetFloat(u, "meleeTraining", Math.Max(0, Math.Min(100, r.Num("melee", 0))));
            if (r.Has("archery")) SetFloat(u, "archeryTraining", Math.Max(0, Math.Min(100, r.Num("archery", 0))));
            return null;
        }

        // every retinue squad with the region it belongs to: {region, squadIndex}
        List<int[]> Retinues()
        {
            List<int[]> list = new List<int[]>(); HashSet<int> seen = new HashSet<int>(); List<List<Prop>> rs = Regions, qs = Squads;
            for (int r = 0; r < rs.Count; r++) { int id = I(rs[r], "retinueSquadID"), si = SquadIndexById(id); if (si >= 0 && seen.Add(id)) list.Add(new int[] { r, si }); }
            for (int i = 0; i < qs.Count; i++)
            {
                if (SquadType(qs[i]) != "Retinue" || !seen.Add(I(qs[i], "ID"))) continue;
                double[] o = V(qs[i], "originRegionLocation"), c = V(qs[i], "Center"); list.Add(new int[] { Sane(o) ? RegionAt(o[0], o[1]) : RegionAt(c[0], c[1]), i });
            }
            return list;
        }
        Dictionary<string, double> RetinueXpNow() { Dictionary<string, double> xp = RetinueXp.Load(Slot); if (xp.Count == 0 && SourceSlot != Slot) xp = RetinueXp.Load(SourceSlot); return xp; }
        void RetinueJson(JW w)
        {
            Dictionary<string, double> xp = RetinueXpNow(); List<List<Prop>> qs = Squads, us = Units; long days = I(Doc.Root, "daysTotal");
            w.Key("retinue").Arr();
            foreach (int[] e in Retinues())
            {
                List<Prop> q = qs[e[1]]; int id = I(q, "ID");
                w.Obj().P("region", e[0]).P("squadId", id).P("squad", e[1]).P("name", S(q, "Name")).P("maxSize", I(q, "maxSize")).Key("units").Arr();
                for (int k = 0; k < us.Count; k++)
                {
                    if (!UnitInSquad(us[k], id)) continue; string name = S(us[k], "CustomName"); double v;
                    w.Obj().P("i", k).P("name", name).Key("age").Null().PN("melee", F(us[k], "meleeTraining"), 3).PN("archery", F(us[k], "archeryTraining"), 3);
                    if (xp.TryGetValue(name, out v)) w.PN("xp", v, 2); else w.Key("xp").Null();
                    w.P("days", Math.Max(0, days - Convert.ToInt64(Gvas.Val(us[k], "DaysTotalWhenBorn") ?? 0L, CI))).P("rallied", I(us[k], "squadID") == id).End();
                }
                w.EndArr().End();
            }
            w.EndArr();
        }
        // experience is not part of the save: it is kept beside it and handed to the game bridge
        public string SetRetinueXp(Req r)
        {
            Dictionary<string, double> xp = RetinueXpNow(); List<List<Prop>> us = Units; int n = 0;
            if (r.Has("all"))
            {
                double v = Math.Max(0, Math.Min(1000, r.Num("all", 5)));
                foreach (int[] e in Retinues()) { int id = I(Squads[e[1]], "ID"); foreach (List<Prop> u in us) { if (!UnitInSquad(u, id)) continue; string name = S(u, "CustomName"); if (name.Length == 0) continue; xp[name] = v; n++; } }
            }
            Dictionary<string, object> vals = r.Obj("values") as Dictionary<string, object>;
            if (vals != null) foreach (KeyValuePair<string, object> kv in vals)
            {
                int ui; if (!int.TryParse(kv.Key, NumberStyles.Integer, CI, out ui) || ui < 0 || ui >= us.Count) continue; string name = S(us[ui], "CustomName"); if (name.Length == 0) continue;
                if (kv.Value == null) xp.Remove(name); else xp[name] = Math.Max(0, Math.Min(1000, Convert.ToDouble(kv.Value, CI)));
                n++;
            }
            bool lua = RetinueXp.Save(Slot, S(Doc.Root, "saveName"), xp);
            return "Experience stored for " + n + " retainer" + (n == 1 ? "" : "s") + (lua ? "; the game bridge applies it while the game runs" : "; the game folder was not found, so it is kept in Domesday only");
        }
    }
}
