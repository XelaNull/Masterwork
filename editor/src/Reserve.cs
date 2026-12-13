// Domesday - the game's own hunting and fishing reserve, kept in step with what the editor does to herds and ponds.
// Read from the game's code (knowledge\game\hunting-and-fishing-reserve-limits.md), not tested in the running game.
// A region keeps one number per product in savedRegions[].craftingConsumptionLimits: a map from the product's good number
// (30 fish, 32 eel, 330 small game, 9 pelts) to a ConsumptionLimit structure whose one field, limitPerGoodType, maps the
// kind of limit (318 hunting, 319 fishing) to the number. Hunters and fishers stop at it. The game writes it only when
// the region is settled: floor(0.9 x a herd's maxSize) under (330, 318) with the same number under (9, 318), and
// floor(0.7 x a pond's summed capacity) under (30 or 32, 319); with several herds or ponds in a region the one that
// comes last leaves its number. It is never rewritten, and a load copies the saved map back whole. An unticked limit is
// a missing entry and means no reserve. So every edit here that changes a herd's size or a pond's capacity, or brings a
// herd or pond into or out of a region, has to carry the number along: Begin notes the herds and ponds as they stand,
// Commit works out what the game's set-up would have written for them and what it would write now, and an entry that
// still holds the old default gets the new one. An entry that holds anything else was set by hand (or was out of step
// already) and is left alone. The check (ReserveRows) and the repair (SetReserveDefault) are for saves already made wrong.
using System;
using System.Collections.Generic;
using System.Text;

namespace Domesday
{
    public class ReserveDue { public int Value, Node, Size, Nodes; }

    public partial class Session
    {
        const int ReserveUnknown = int.MinValue;
        // A settled region that had no herd (or pond) when the game wrote its numbers has no entry for it. true: when the
        // editor brings it its first one, the default the game would have written is added. false: nothing is ever added
        // where there is no entry, whatever the reason.
        static readonly bool ReserveAddFirst = true;
        static readonly int[][] ReservePairs = { new int[] { 30, 319 }, new int[] { 32, 319 }, new int[] { 330, 318 }, new int[] { 9, 318 } };
        List<double[]> reserveWas; List<Prop>[] reserveRegions; string reserveSettled;
        public string ReserveNote = "";

        static int RPair(int product, int key) { return product * 1000 + key; }
        static string ReserveWhat(int product, int key) { return product == 30 ? "fishing reserve" : product == 32 ? "eel reserve" : product == 330 ? "hunting reserve" : product == 9 && key == 318 ? "pelts row of the hunting reserve" : (key == 318 ? "hunting" : "fishing") + " reserve for good " + product; }
        static string ReserveThing(int product) { return product == 30 ? "pond" : product == 32 ? "eel water" : "herd"; }
        static string Cap(string s) { return s.Length == 0 ? s : char.ToUpperInvariant(s[0]) + s.Substring(1); }
        // the game's own sum: the product in single precision, then the engine's floor (twice the number less a half, rounded to even, halved)
        public static int ReserveShare(int max, float share) { float f = (float)((float)max * share); float g = (float)((float)(f + f) - 0.5f); return (int)Math.Round((double)g, MidpointRounding.ToEven) >> 1; }
        // a node's size as the game's set-up reads it: a herd's maxSize, else the summed capacity of the pieces. -1: a herd
        // whose squad is not in the save (the game then takes a fixed number that was not read)
        int ReserveSize(List<Prop> n)
        {
            int id = I(n, "squadID"); if (id > 0) { int si = SquadIndexById(id); return si < 0 ? -1 : I(Squads[si], "maxSize"); }
            int cap = 0; foreach (List<Prop> c in SubArr(n, "savedResources")) cap += I(c, "capacity"); return cap;
        }
        // The herds and ponds as they stand, with all that decides which region's number each one sets and what it is:
        // {node, product (30 fish, 32 eel, 330 small game), size, x, y, the owning region's centre from the first piece (NaN where there is none)}.
        // Cheap on purpose: Begin takes one before every edit, and looks up no region.
        List<double[]> ReserveNodes()
        {
            List<double[]> l = new List<double[]>(); List<List<Prop>> ns = Nodes;
            for (int i = 0; i < ns.Count; i++)
            {
                string t = EnumShort(S(ns[i], "nodeType")); if (t != "Fish" && t != "Eel" && t != "SmallGame") continue;
                double[] p = V(ns[i], "Location"), rp = null; foreach (List<Prop> c in SubArr(ns[i], "savedResources")) { rp = V(c, "regionPos"); break; }
                bool own = rp != null && Sane(rp); l.Add(new double[] { i, t == "Fish" ? 30 : t == "Eel" ? 32 : 330, ReserveSize(ns[i]), p[0], p[1], own ? rp[0] : double.NaN, own ? rp[1] : double.NaN });
            }
            return l;
        }
        string ReserveSettled() { StringBuilder sb = new StringBuilder(); foreach (List<Prop> r in Regions) sb.Append(Bo(r, "isSettled") ? '1' : '0'); return sb.ToString(); }
        static bool ReserveSame(List<double[]> a, List<double[]> b) { if (a.Count != b.Count) return false; for (int i = 0; i < a.Count; i++) for (int k = 0; k < a[i].Length; k++) if (!a[i][k].Equals(b[i][k])) return false; return true; }
        // What the game's set-up would write for each region, given such a list: it walks the nodes in order and the last
        // one of a product leaves its number. all: also for regions that are not settled (where the game writes nothing).
        Dictionary<int, ReserveDue>[] ReserveDefaults(List<double[]> nodes, string settled, bool all)
        {
            Dictionary<int, ReserveDue>[] d = new Dictionary<int, ReserveDue>[settled.Length]; for (int r = 0; r < d.Length; r++) d[r] = new Dictionary<int, ReserveDue>();
            foreach (double[] n in nodes)
            {
                int r = double.IsNaN(n[5]) ? -1 : CentreIndex(n[5], n[6]); if (r < 0) r = RegionAt(n[3], n[4]);   // the same answer as NodeRegion
                if (r < 0 || r >= d.Length || (!all && settled[r] != '1')) continue;
                int kind = (int)n[1], size = (int)n[2], v = size < 0 ? ReserveUnknown : ReserveShare(size, kind == 330 ? 0.9f : 0.7f);
                foreach (int[] pk in ReservePairs)
                {
                    if (pk[0] != kind && !(kind == 330 && pk[0] == 9)) continue;
                    ReserveDue o, x = new ReserveDue(); int k = RPair(pk[0], pk[1]); d[r].TryGetValue(k, out o); x.Value = v; x.Node = (int)n[0]; x.Size = size; x.Nodes = (o == null ? 0 : o.Nodes) + 1; d[r][k] = x;
                }
            }
            return d;
        }
        Dictionary<int, ReserveDue>[] ReserveDefaults(bool all) { return ReserveDefaults(ReserveNodes(), ReserveSettled(), all); }

        // ---------------- the saved map ----------------
        static MapVal ReserveInner(List<Prop> region, int product, out MapVal outer, out int oi)
        {
            outer = Gvas.Val(region, "craftingConsumptionLimits") as MapVal; oi = -1; if (outer == null || outer.IsSet) { outer = null; return null; }
            for (int i = 0; i < outer.Keys.Count && i < outer.Values.Count; i++) if (outer.Keys[i] is int && (int)outer.Keys[i] == product) { oi = i; MapVal m = Gvas.Val(outer.Values[i] as List<Prop>, "limitPerGoodType") as MapVal; return m == null || m.IsSet ? null : m; }
            return null;
        }
        static bool ReserveGet(List<Prop> region, int product, int key, out int value)
        {
            MapVal outer; int oi; MapVal inner = ReserveInner(region, product, out outer, out oi); value = 0; if (inner == null) return false;
            for (int i = 0; i < inner.Keys.Count && i < inner.Values.Count; i++) if (inner.Keys[i] is int && (int)inner.Keys[i] == key && inner.Values[i] is int) { value = (int)inner.Values[i]; return true; }
            return false;
        }
        static TypeName IntType() { TypeName t = new TypeName(); t.Name = "IntProperty"; return t; }
        bool ReserveSet(List<Prop> region, int product, int key, int value)
        {
            MapVal outer; int oi; MapVal inner = ReserveInner(region, product, out outer, out oi); if (outer == null || (oi >= 0 && inner == null)) return false;
            if (inner == null)
            {
                // a new entry, shaped like the ones the game wrote in this save (or, where there is none to copy, as every surveyed save has them); not in the document yet, so it needs no undo records of its own
                Prop tpl = null, p; foreach (object o in outer.Values) { tpl = Gvas.Find(o as List<Prop>, "limitPerGoodType"); if (tpl != null && tpl.Value is MapVal) break; tpl = null; }
                if (tpl != null) p = Gvas.CloneProp(tpl); else { p = new Prop(); p.Name = "limitPerGoodType"; p.Type = new TypeName(); p.Type.Name = "MapProperty"; p.Type.Inner.Add(IntType()); p.Type.Inner.Add(IntType()); }
                inner = new MapVal(); inner.Keys.Add(key); inner.Values.Add(value); p.Value = inner;
                List<Prop> st = new List<Prop>(); st.Add(p); ListInsert(outer.Keys, outer.Keys.Count, (object)product); ListInsert(outer.Values, outer.Values.Count, (object)st); return true;
            }
            for (int i = 0; i < inner.Keys.Count && i < inner.Values.Count; i++) if (inner.Keys[i] is int && (int)inner.Keys[i] == key) { ListSet(inner.Values, i, (object)value); return true; }
            ListInsert(inner.Keys, inner.Keys.Count, (object)key); ListInsert(inner.Values, inner.Values.Count, (object)value); return true;
        }
        // as the game's own "unlimited" call does: the number goes, and the product's entry with it when nothing is left in it
        void ReserveRemove(List<Prop> region, int product, int key)
        {
            MapVal outer; int oi; MapVal inner = ReserveInner(region, product, out outer, out oi); if (inner == null) return;
            for (int i = Math.Min(inner.Keys.Count, inner.Values.Count) - 1; i >= 0; i--) if (inner.Keys[i] is int && (int)inner.Keys[i] == key) { ListRemove(inner.Keys, i); ListRemove(inner.Values, i); }
            if (inner.Keys.Count == 0) { ListRemove(outer.Keys, oi); ListRemove(outer.Values, oi); }
        }

        // ---------------- in step with every edit ----------------
        void ReserveBegin()
        {
            ReserveNote = ""; reserveWas = null;
            try { reserveSettled = ReserveSettled(); reserveRegions = Regions.ToArray(); reserveWas = ReserveNodes(); } catch { reserveWas = null; }
        }
        // called by Commit while the transaction is still open, so what it writes is part of the same undo step
        void ReserveSync()
        {
            List<double[]> was = reserveWas; List<Prop>[] regs = reserveRegions; string wasSettled = reserveSettled; reserveWas = null; reserveRegions = null; reserveSettled = null;
            if (was == null) return;
            try
            {
                List<double[]> now0 = ReserveNodes(); string settled = ReserveSettled(); if (settled == wasSettled && ReserveSame(was, now0)) return;   // nothing that decides a reserve was touched
                // before and after are worked out together here, so both see the same map of regions
                Dictionary<int, ReserveDue>[] before = ReserveDefaults(was, wasSettled, false), after = ReserveDefaults(now0, settled, false); List<List<Prop>> rs = Regions; StringBuilder note = new StringBuilder();
                for (int r = 0; r < rs.Count && r < regs.Length && r < before.Length && r < after.Length; r++)
                {
                    if (!ReferenceEquals(rs[r], regs[r])) continue;   // the list of regions itself was edited: nothing can be said about this one
                    string name = S(rs[r], "CustomName").Trim(); int meat = -1;
                    foreach (int[] pk in ReservePairs)
                    {
                        ReserveDue b, a; bool hb = before[r].TryGetValue(RPair(pk[0], pk[1]), out b), ha = after[r].TryGetValue(RPair(pk[0], pk[1]), out a);
                        if ((!hb && !ha) || (hb && ha && b.Value == a.Value)) continue;
                        int now, outcome; bool has = ReserveGet(rs[r], pk[0], pk[1], out now); string what = ReserveWhat(pk[0], pk[1]), say = null;
                        if ((hb && b.Value == ReserveUnknown) || (ha && a.Value == ReserveUnknown)) { outcome = 1; say = "The " + what + " of " + name + " was left as it is: a herd there has no squad in the save, so the game's default cannot be worked out."; }
                        else if (has && ha && now == a.Value) outcome = 0;   // already what the game would write
                        else if (hb && !has) { outcome = 2; if (ha) say = name + " has no " + what + " (unticked in the game, or never written), so none was added."; }
                        else if (hb ? now != b.Value : has) { outcome = 3; say = "The " + what + " of " + name + " stays at " + now + ": that is not the game's default" + (hb ? " (" + b.Value + ")" : "") + ", so it was set by hand or was out of step already." + (ha ? " The default would now be " + a.Value + "." : ""); }
                        else if (!ha) { outcome = 4; ReserveRemove(rs[r], pk[0], pk[1]); say = "The " + what + " of " + name + " (" + now + ") was taken out: the game keeps none in a region without a " + ReserveThing(pk[0]) + "."; }
                        else if (!has && !ReserveAddFirst) { outcome = 2; say = name + " has no " + what + ", so none was added."; }
                        else if (!ReserveSet(rs[r], pk[0], pk[1], a.Value)) { outcome = 5; say = "This save has no place for a " + what + " in " + name + ", so none was added."; }
                        else if (has) { outcome = 6; say = "The " + what + " of " + name + " went from " + now + " to " + a.Value + ", the game's default for the new size."; }
                        else { outcome = 7; say = name + " now has a " + what + " of " + a.Value + ", the game's default: it had no " + ReserveThing(pk[0]) + " before."; }
                        if (pk[0] == 330) meat = outcome; else if (pk[0] == 9 && (outcome == meat || outcome == 2)) say = null;   // the pelts row follows the meat row: one sentence for both; a missing pelts row is nothing to report, hunters do not read it
                        if (say != null) note.Append(note.Length > 0 ? " " : "").Append(say);
                    }
                }
                ReserveNote = note.ToString();
            }
            catch (Exception ex) { ReserveNote = "The hunting and fishing reserves could not be brought in step (" + ex.Message + ")."; }
        }
        public string WithReserveNote(string msg) { if (string.IsNullOrEmpty(ReserveNote)) return msg; msg = (msg ?? "").TrimEnd(); return (msg.Length == 0 ? "" : msg + (msg.EndsWith(".") ? " " : ". ")) + ReserveNote; }

        // ---------------- the check, and the repair ----------------
        public string ReserveJson() { JW w = new JW(); w.Obj().Key("rows"); ReserveRows(w); w.End(); return w.ToString(); }
        // one row per reserve a region has or would have. state: instep | differs | none | extra | unsettled | unknown | other
        void ReserveRows(JW w)
        {
            w.Arr(); Dictionary<int, ReserveDue>[] due = ReserveDefaults(true); List<List<Prop>> rs = Regions;
            for (int r = 0; r < rs.Count; r++)
            {
                string name = S(rs[r], "CustomName").Trim(); bool settled = Bo(rs[r], "isSettled"); List<int[]> pairs = new List<int[]>(ReservePairs);
                MapVal outer = Gvas.Val(rs[r], "craftingConsumptionLimits") as MapVal;
                if (outer != null && !outer.IsSet) for (int i = 0; i < outer.Keys.Count && i < outer.Values.Count; i++)
                {
                    MapVal inner = Gvas.Val(outer.Values[i] as List<Prop>, "limitPerGoodType") as MapVal; if (inner == null || !(outer.Keys[i] is int)) continue; int product = (int)outer.Keys[i];
                    foreach (object k in inner.Keys) if (k is int && ((int)k == 318 || (int)k == 319) && !pairs.Exists(delegate (int[] q) { return q[0] == product && q[1] == (int)k; })) pairs.Add(new int[] { product, (int)k });
                }
                for (int pi = 0; pi < pairs.Count; pi++)
                {
                    int product = pairs[pi][0], key = pairs[pi][1], now; ReserveDue d; bool hd = due[r].TryGetValue(RPair(product, key), out d), has = ReserveGet(rs[r], product, key, out now), known = pi < ReservePairs.Length, twin = product == 9 && key == 318;
                    if (!has && (!hd || (twin && !settled))) continue;
                    bool sure = hd && d.Value != ReserveUnknown; string what = ReserveWhat(product, key), thing = ReserveThing(product), state, text;
                    if (!settled && has) { state = "extra"; text = Cap(what) + " " + now + ", though " + name + " is not settled: the game would have written none."; }
                    else if (!settled) { state = "unsettled"; text = name + " is not settled, so it has no " + what + " yet: the game writes one on the day the region is settled" + (sure ? " (" + d.Value + " for the present size)." : "."); }
                    else if (!hd && !known) { state = "other"; text = Cap(what) + ": " + now + ". Domesday does not know the game's default for this one."; }
                    else if (!hd) { state = "extra"; text = Cap(what) + " " + now + ", but " + name + " has no " + thing + " in this save: the number does nothing for now."; }
                    else if (!sure) { state = "unknown"; text = (has ? Cap(what) + " " + now : "No " + what) + ": the herd listed last has no squad in the save, so the game's default cannot be worked out."; }
                    else if (!has && twin) { state = "none"; text = "The pelts row of the hunting reserve is not set. Hunters do not read that row."; }
                    else if (!has) { state = "none"; text = "No " + what + " for " + (product == 32 ? "eel water of " : "a " + thing + " of ") + d.Size + ": " + (key == 318 ? "hunters may take the last animal" : product == 32 ? "fishers may take the last eel" : "fishers may take the last fish") + ". The game's own default would be " + d.Value + "."; }
                    else if (now == d.Value) { state = "instep"; text = Cap(what) + " " + now + " of " + d.Size + ": this is the game's own default."; }
                    else { state = "differs"; text = Cap(what) + " " + now + " of " + d.Size + ": the game's own default would be " + d.Value + "."; }
                    if (settled && hd && d.Nodes > 1 && !twin) text += " " + name + " has " + d.Nodes + " " + (product == 32 ? "eel waters" : thing + "s") + " and one number for all of them; the game takes it from the one listed last in the save.";
                    w.Obj().P("region", r).P("name", name).P("settled", settled).P("product", product).P("key", key).P("twin", twin).P("state", state);
                    if (has) w.P("limit", now); else w.Key("limit").Null();
                    if (sure) w.P("def", d.Value).P("size", d.Size); else w.Key("def").Null();
                    w.P("node", hd ? d.Node : -1).P("nodes", hd ? d.Nodes : 0).P("canFix", settled && sure && (state == "differs" || (state == "none" && !twin))).P("text", text).End();
                }
            }
            w.EndArr();
        }
        public string ReserveLabel(int region, int product, int key) { return ReserveWhat(product, key) + " of " + (region >= 0 && region < Regions.Count ? S(Regions[region], "CustomName").Trim() : "region " + region); }
        // the repair, by hand only: the editor cannot tell a number the player chose from one that was left behind
        public string SetReserveDefault(int region, int product, int key)
        {
            List<List<Prop>> rs = Regions; if (region < 0 || region >= rs.Count) throw new UserError("no such region");
            ReserveDue d; if (!ReserveDefaults(false)[region].TryGetValue(RPair(product, key), out d)) throw new UserError("the game would keep no such reserve in this region, so there is nothing to set");
            if (d.Value == ReserveUnknown) throw new UserError("the game's default cannot be worked out here: the herd has no squad in the save");
            int now, tn; bool has = ReserveGet(rs[region], product, key, out now);
            if (!(has && now == d.Value) && !ReserveSet(rs[region], product, key, d.Value)) throw new UserError("this save has no place for limits in this region");
            if (product == 330 && !(ReserveGet(rs[region], 9, 318, out tn) && tn == d.Value)) ReserveSet(rs[region], 9, 318, d.Value);   // the game writes the pelts row with it
            return Cap(ReserveWhat(product, key)) + " of " + S(rs[region], "CustomName").Trim() + " set to " + d.Value + ", the game's own default" + (has ? " (it was " + now + ")." : ".");
        }
    }
}
