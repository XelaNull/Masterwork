// Domesday - the history a save already holds (PLATFORM.md section 4, phase 2's backfill):
// each region's last 365 days of stock, production and consumption; the trading post's every trade; each building's
// output by day; and the day each living person arrived. Read from a private copy of the save's bytes, never
// through the editor's open session, so the save the user is editing is untouched. Read only.
//
// Joining: a save keeps only 365 days, so older saves of the same game extend the history. Saves carry no game id;
// two saves are of one game when their histories agree wherever they overlap (the daily region logs, and the
// trade records, which run from the first trade). A save on another branch (an older save loaded and played
// differently) disagrees after the branch point and is left out.
using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Text;
using System.Threading;

namespace Domesday
{
    public static class SaveHistory
    {
        static readonly CultureInfo CI = CultureInfo.InvariantCulture;
        static readonly object Gate = new object();
        static readonly Dictionary<string, KeyValuePair<long, Hist>> Cache = new Dictionary<string, KeyValuePair<long, Hist>>();

        // ---------------- the model: what one save holds ----------------
        class Entry { public SortedDictionary<int, long> Stock, Made, Used; public string Sig; }
        class Trade { public int Day, Good, Amt, Price, From, To; public string Trader; public bool Import; public string Key { get { return Day + "/" + Good + "/" + Amt + "/" + Price + "/" + Trader + "/" + From + "/" + To; } } }
        class RegionLog { public string Name; public int Index = -1; public bool Mine; public SortedDictionary<int, Entry> Days = new SortedDictionary<int, Entry>(); }
        class Hist
        {
            public string Slot, Name, Level; public DateTime SavedOn; public int DaysTotal, Day, Year, K, Player, Treasury = -1;
            public List<string[]> Regions = new List<string[]>();          // i, name, lord, mine
            public List<RegionLog> Logs = new List<RegionLog>();
            public List<Trade> Trades = new List<Trade>();
            public string OutputJson = "[]", ArrivalsJson = "[]", PeopleJson = "{}", BuildingsJson = "[]";
            public int FirstLogDay { get { int f = int.MaxValue; foreach (RegionLog l in Logs) foreach (int d in l.Days.Keys) { if (d < f) f = d; break; } return f; } }
        }

        // the saves to choose from, newest first
        public static string SavesJson()
        {
            JW w = new JW(); w.Obj().P("ok", true).Key("saves").Arr();
            foreach (SlotInfo s in Library.Scan(false))
            {
                if (!s.HasMain || s.Error != null || s.Slot == "menu") continue;
                w.Obj().P("slot", s.Slot).P("name", s.Name).P("level", s.Level).P("savedOn", s.SavedOn == DateTime.MinValue ? null : s.SavedOn.ToString("yyyy-MM-dd HH:mm", CI)).End();
            }
            w.EndArr().End(); return w.ToString();
        }

        // the game may be writing the file: share it, and try again once if the bytes are caught half-written
        static byte[] ReadShared(string f)
        {
            using (FileStream s = new FileStream(f, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete))
            { byte[] b = new byte[s.Length]; int o = 0; while (o < b.Length) { int n = s.Read(b, o, b.Length - o); if (n <= 0) break; o += n; } return b; }
        }
        static Document ReadSave(string slot, out Document descr)
        {
            string dir = Library.Dir, main = Path.Combine(dir, slot + ".sav"), dp = Path.Combine(dir, slot + "_descr.sav");
            if (!File.Exists(main) || !File.Exists(dp)) throw new UserError("no save called " + slot);
            for (int attempt = 0; ; attempt++)
            {
                try
                {
                    descr = Gvas.Parse(ReadShared(dp)); byte[] b = ReadShared(main);
                    if (!SaveIO.IsGvas(b)) { object sz = Gvas.Val(descr.Root, "UncompressedSize"); if (!(sz is int)) throw new InvalidDataException("the save's description has no size"); b = Oodle.Decompress(b, (int)sz); }
                    return Gvas.Parse(b);
                }
                catch (UserError) { throw; }
                catch (Exception) { if (attempt >= 1) throw; Thread.Sleep(1500); }
            }
        }
        static Hist Get(string slot)
        {
            if (string.IsNullOrEmpty(slot) || slot.IndexOfAny(Path.GetInvalidFileNameChars()) >= 0) throw new UserError("bad save name");
            string main = Path.Combine(Library.Dir, slot + ".sav");
            long stamp = File.Exists(main) ? File.GetLastWriteTimeUtc(main).Ticks : 0;
            lock (Gate) { KeyValuePair<long, Hist> hit; if (Cache.TryGetValue(slot, out hit) && hit.Key == stamp) return hit.Value; }
            Document descr; Document doc = ReadSave(slot, out descr);
            Hist h = Read(slot, doc, descr);
            lock (Gate) Cache[slot] = new KeyValuePair<long, Hist>(stamp, h);
            return h;
        }

        static Hist Read(string slot, Document doc, Document descr)
        {
            // a private session over our own copy: only its lookups are used (who is the player, which region is whose)
            Session s = new Session(); s.Doc = doc; s.Descr = descr; s.Slot = slot;
            List<Prop> root = doc.Root; Hist h = new Hist();
            h.Slot = slot; h.Name = Session.S(descr.Root, "saveName"); h.Level = Session.S(descr.Root, "LevelName");
            RawStruct dt = Gvas.Val(descr.Root, "date") as RawStruct; if (dt != null) { try { h.SavedOn = new DateTime(BitConverter.ToInt64(dt.Data, 0)); } catch { } }
            h.Player = s.PlayerLord(); h.DaysTotal = Session.I(root, "daysTotal"); h.Day = Session.I(root, "day"); h.Year = Session.I(root, "Year");
            h.K = h.DaysTotal - (h.Year * 365 + h.Day);                       // a log's (Year, day) is game day Year*365 + day + K
            if (h.Player >= 0 && h.Player < s.Lords.Count) h.Treasury = Session.I(s.Lords[h.Player], "treasury");
            List<List<Prop>> regions = s.Regions;
            int[] lordOf = new int[regions.Count]; Dictionary<string, int> byName = new Dictionary<string, int>();
            for (int r = 0; r < regions.Count; r++)
            {
                lordOf[r] = s.LordOfRegion(r); string n = Session.S(regions[r], "CustomName"); if (n.Length > 0 && !byName.ContainsKey(n)) byName[n] = r;
                h.Regions.Add(new[] { r.ToString(CI), n, lordOf[r].ToString(CI), (h.Player >= 0 && lordOf[r] == h.Player) ? "1" : "0" });
            }
            StructArray logs = Gvas.Val(root, "productionLogs") as StructArray;
            if (logs != null) foreach (List<Prop> lg in logs.Items)
            {
                RegionLog rl = new RegionLog(); rl.Name = Gvas.Clean(Convert.ToString(Gvas.Val(lg, "regionName"), CI) ?? "");
                int ri; if (byName.TryGetValue(rl.Name, out ri)) { rl.Index = ri; rl.Mine = h.Player >= 0 && lordOf[ri] == h.Player; }
                foreach (List<Prop> e in Session.SubArr(lg, "EntriesForRegion"))
                {
                    List<Prop> ts = Session.Sub(e, "Timestamp");
                    Entry en = new Entry(); en.Stock = IntMap(Gvas.Val(e, "EndOfLogTotals")); en.Made = IntMap(Gvas.Val(e, "Produced")); en.Used = IntMap(Gvas.Val(e, "Consumed"));
                    StringBuilder sig = new StringBuilder(); foreach (KeyValuePair<int, long> kv in en.Stock) sig.Append(kv.Key).Append(':').Append(kv.Value).Append(',');
                    en.Sig = sig.ToString();
                    rl.Days[Session.I(ts, "Year") * 365 + Session.I(ts, "day") + h.K] = en;
                }
                h.Logs.Add(rl);
            }
            StructArray trade = Gvas.Val(root, "tradeLog") as StructArray;
            if (trade != null) foreach (List<Prop> t in trade.Items)
                h.Trades.Add(new Trade { Day = Session.I(t, "daysTotal"), Good = Session.I(t, "goodType"), Amt = Session.I(t, "goodAmt"), Price = Session.I(t, "priceTotal"), Trader = Session.S(t, "traderName"), From = Byte(t, "fromRegionIndex"), To = Byte(t, "toRegionIndex"), Import = Session.Bo(t, "isImport") });

            // each building's output by item and day
            JW w = new JW(); w.Arr();
            List<List<Prop>> bs = s.Buildings;
            for (int i = 0; i < bs.Count; i++)
            {
                List<List<Prop>> map = Session.SubArr(bs[i], "productionLogMap"); if (map.Count == 0) continue;
                double[] p = Session.V(Session.Sub(bs[i], "transf"), "Translation");
                foreach (List<Prop> m in map)
                {
                    List<List<Prop>> es = Session.SubArr(m, "productionTrackerEntries"); if (es.Count == 0) continue;
                    w.Obj().P("b", i).P("bType", Session.I(bs[i], "bType")).P("owner", Session.I(bs[i], "ownerPawnID")).P("region", s.RegionAt(p[0], p[1])).P("good", Session.I(m, "ItemType")).Key("days").Arr();
                    foreach (List<Prop> e in es) w.Arr().Val((long)Session.I(e, "DayProduced")).Val((long)Session.I(e, "QuantityProduced")).EndArr();
                    w.EndArr().End();
                }
            }
            w.EndArr(); h.OutputJson = w.ToString();

            // the day each of the player's living units came into the game (the game has no births: families arrive),
            // with its role; the page decides which roles are people
            w = new JW(); w.Arr();
            foreach (List<Prop> u in s.Units)
            {
                if (Session.I(u, "ownerPawnSetupIndex") != h.Player) continue;
                string role = Session.S(u, "currentUnitRole"); int c = role.IndexOf("::"); if (c >= 0) role = role.Substring(c + 2);
                w.Arr().Val((long)Session.I(u, "DaysTotalWhenBorn")).Val(role).EndArr();
            }
            w.EndArr(); h.ArrivalsJson = w.ToString();

            // the people register: the player's people (not their beasts) and each family's home and workplaces
            w = new JW(); w.Obj().Key("people").Arr();
            foreach (List<Prop> u in s.Units)
            {
                if (Session.I(u, "ownerPawnSetupIndex") != h.Player) continue;
                string role = Session.S(u, "currentUnitRole"); int c = role.IndexOf("::"); if (c >= 0) role = role.Substring(c + 2);
                if (!PeopleRoles.Contains(role)) continue;
                double[] p = Session.V(Session.Sub(u, "transf"), "Translation");
                w.Obj().P("n", Session.S(u, "CustomName")).P("role", role).P("fam", Session.I(u, "workerFamilyID")).P("came", (long)Session.I(u, "DaysTotalWhenBorn"))
                    .P("dead", Session.Bo(u, "dead")).PN("hp", Session.F(u, "hp"), 0).P("hungry", Session.Bo(u, "isHungry")).P("cold", Session.Bo(u, "isCold"))
                    .PN("melee", Session.F(u, "meleeTraining"), 2).P("squad", Session.I(u, "squadID")).P("region", s.RegionAt(p[0], p[1]))
                    .Key("quirks").Arr(); foreach (string q in Session.Names(u, "quirks")) w.Val(q); w.EndArr();
                w.End();
            }
            w.EndArr().Key("families").Obj();
            Dictionary<int, List<int>> homes = new Dictionary<int, List<int>>(), works = new Dictionary<int, List<int>>();
            for (int i = 0; i < bs.Count; i++)
            {
                if (Session.I(bs[i], "ownerPawnID") != h.Player) continue;
                List<int> occ = Ints(bs[i], "occupantFamilyIDs");
                foreach (int f in occ) { if (!homes.ContainsKey(f)) homes[f] = new List<int>(); homes[f].Add(i); }
                foreach (int f in Ints(bs[i], "assignedFamilyIDs")) { if (occ.Contains(f)) continue; if (!works.ContainsKey(f)) works[f] = new List<int>(); works[f].Add(i); }
            }
            HashSet<int> fams = new HashSet<int>(homes.Keys); fams.UnionWith(works.Keys);
            foreach (int f in fams)
            {
                w.Key(f.ToString(CI)).Obj().Key("home").Arr(); List<int> l;
                if (homes.TryGetValue(f, out l)) foreach (int b in l) w.Obj().P("b", b).P("bType", Session.I(bs[b], "bType")).End();
                w.EndArr().Key("work").Arr();
                if (works.TryGetValue(f, out l)) foreach (int b in l) w.Obj().P("b", b).P("bType", Session.I(bs[b], "bType")).End();
                w.EndArr().End();
            }
            w.End().End(); h.PeopleJson = w.ToString();

            // the building ledger: each of the player's buildings, its families, stock, output and how its time went
            w = new JW(); w.Arr();
            for (int i = 0; i < bs.Count; i++)
            {
                List<Prop> b = bs[i]; if (Session.I(b, "ownerPawnID") != h.Player) continue;
                double[] p = Session.V(Session.Sub(b, "transf"), "Translation");
                List<List<Prop>> ext = Session.SubArr(b, "Extensions");
                w.Obj().P("b", i).P("bType", Session.I(b, "bType")).P("built", Session.Bo(b, "wasFullyConstructed")).P("builtOn", Session.I(b, "DayConstructionFinished"))
                    .PN("hp", Session.F(b, "localHp"), 0).P("paused", Session.Bo(b, "paused")).P("upgrading", Session.Bo(b, "isBeingUpgraded")).P("onFire", Session.Bo(b, "onFire"))
                    .P("priority", Session.I(b, "Priority")).P("workers", Session.I(b, "activeWorkers")).P("ext", ext.Count > 0 ? Session.I(ext[0], "Type") : 0).P("artisan", Session.I(b, "artisanJob"))
                    .P("upgrades", Ints(b, "upgradesDone").Count).P("crop", EnumWord(Session.S(b, "cropType"))).PN("expertise", Session.F(Session.Sub(b, "ExpertiseData"), "Expertise"), 1)
                    .P("region", s.RegionAt(p[0], p[1])).PN("x", p[0], 0).PN("y", p[1], 0);
                w.Key("families").Arr(); foreach (int f in Ints(b, "assignedFamilyIDs")) w.Val((long)f); w.EndArr();
                w.Key("occupants").Arr(); foreach (int f in Ints(b, "occupantFamilyIDs")) w.Val((long)f); w.EndArr();
                w.Key("stock").Arr(); foreach (List<Prop> g in Session.SubArr(b, "Inventory")) w.Arr().Val((long)Session.I(g, "Type")).Val((long)Session.I(g, "amt")).EndArr(); w.EndArr();
                // output: per good the last 365 and 30 days, and the building's daily total over the last 365
                SortedDictionary<int, long> daily = new SortedDictionary<int, long>();
                w.Key("output").Arr();
                foreach (List<Prop> m in Session.SubArr(b, "productionLogMap"))
                {
                    long y = 0, mo = 0, all = 0; int first = int.MaxValue;
                    foreach (List<Prop> e in Session.SubArr(m, "productionTrackerEntries"))
                    {
                        int d = Session.I(e, "DayProduced"), q = Session.I(e, "QuantityProduced"); all += q; if (d < first) first = d;
                        if (d > h.DaysTotal - 365) { y += q; long v; daily.TryGetValue(d, out v); daily[d] = v + q; }
                        if (d > h.DaysTotal - 30) mo += q;
                    }
                    if (all > 0) w.Obj().P("good", Session.I(m, "ItemType")).P("year", y).P("month", mo).P("all", all).P("since", first == int.MaxValue ? 0 : first).End();
                }
                w.EndArr().Key("daily").Arr(); foreach (KeyValuePair<int, long> d in daily) w.Arr().Val((long)d.Key).Val(d.Value).EndArr(); w.EndArr();
                w.Key("time").Arr();
                foreach (List<Prop> t in Session.SubArr(b, "ProductionTrackerTimeEntries"))
                    w.Obj().P("what", EnumWord(Session.S(t, "productionCategory"))).PN("time", Session.F(t, "timeTaken"), 3).P("tasks", Session.I(t, "numberOfTasksComplete")).End();
                w.EndArr();
                w.End();
            }
            w.EndArr(); h.BuildingsJson = w.ToString();
            return h;
        }
        static string EnumWord(string s) { int c = s.IndexOf("::"); return c >= 0 ? s.Substring(c + 2) : s; }

        public static string BuildingsJson(string slot)
        {
            Hist h = Get(slot);
            JW w = new JW(); w.Obj().P("ok", true).P("slot", h.Slot).P("name", h.Name).P("level", h.Level).P("daysTotal", h.DaysTotal).P("day", h.Day).P("year", h.Year).P("k", h.K).P("player", h.Player);
            w.Key("buildings").Raw(h.BuildingsJson).Key("people").Raw(h.PeopleJson);
            // the player's trades, summed. The trade log covers the whole map (every lord's trading post); its region
            // numbers are the save's region order (savedRegions), and 255 is abroad.
            HashSet<int> mine = new HashSet<int>(); foreach (string[] r in h.Regions) if (r[3] == "1") mine.Add(int.Parse(r[0], CI));
            long sold = 0, paid = 0, nSold = 0, nBought = 0, soldYear = 0; Dictionary<int, long[]> byGood = new Dictionary<int, long[]>();
            int firstMine = 0;
            foreach (Trade t in h.Trades)
            {
                bool out_ = mine.Contains(t.From) && !mine.Contains(t.To), in_ = mine.Contains(t.To) && !mine.Contains(t.From);
                if (!out_ && !in_) continue;
                if (firstMine == 0) firstMine = t.Day;
                if (out_) { sold += t.Price; nSold++; if (t.Day > h.DaysTotal - 365) soldYear += t.Price; } else if (in_) { paid += t.Price; nBought++; }
                long[] g; if (!byGood.TryGetValue(t.Good, out g)) byGood[t.Good] = g = new long[4];
                if (out_) { g[0] += t.Amt; g[1] += t.Price; } else if (in_) { g[2] += t.Amt; g[3] += t.Price; }
            }
            w.Key("trade").Obj().P("count", nSold + nBought).P("sold", sold).P("soldYear", soldYear).P("paid", paid).P("nSold", nSold).P("nBought", nBought).P("since", firstMine).P("mapCount", h.Trades.Count).Key("goods").Arr();
            foreach (KeyValuePair<int, long[]> g in byGood) w.Obj().P("good", g.Key).P("soldAmt", g.Value[0]).P("soldFor", g.Value[1]).P("boughtAmt", g.Value[2]).P("paidFor", g.Value[3]).End();
            w.EndArr().End();
            w.End(); return w.ToString();
        }
        static readonly HashSet<string> PeopleRoles = new HashSet<string> { "Husband", "Wife", "Son", "Daughter", "Retainer", "Soldier" };
        static List<int> Ints(List<Prop> l, string n)
        {
            List<int> r = new List<int>(); object v = Gvas.Val(l, n);
            RawArray a = v as RawArray; if (a != null && a.Count > 0 && a.ElemSize == 4) { for (int k = 0; k < a.Count; k++) r.Add(BitConverter.ToInt32(a.Data, k * 4)); return r; }
            System.Collections.IEnumerable e = v as System.Collections.IEnumerable; if (e != null && !(v is string)) foreach (object o in e) { try { r.Add(Convert.ToInt32(o, CI)); } catch { } }
            return r;
        }

        // ---------------- the people register: the save's people and the mod's records of them ----------------
        // The mod keeps its records per save (data\saves\<slot>.lua: a copy of each of its data files as text, made
        // when the game saved), so the register reads the copy that belongs to this save.
        public static string PeopleJson(string slot)
        {
            Hist h = Get(slot);
            JW w = new JW(); w.Obj().P("ok", true).P("slot", h.Slot).P("name", h.Name).P("level", h.Level).P("daysTotal", h.DaysTotal).P("day", h.Day).P("year", h.Year).P("k", h.K);
            w.Key("save").Raw(h.PeopleJson);
            w.Key("mod");
            string bridge = GameLink.BridgeDir();
            string f = bridge == null ? null : Path.Combine(bridge, "data", "saves", slot + ".lua");
            if (f == null || !File.Exists(f)) { w.Obj().P("ok", false).P("why", bridge == null ? "the game was not found" : !GameLink.ModInstalled() ? "the mod is not installed, so it has no records of this save" : "the mod has no records for this save (it was made before the mod kept them, or without the mod)").End(); }
            else
            {
                try
                {
                    LuaTable top = LuaLit.Parse(Encoding.UTF8.GetString(ReadShared(f))) as LuaTable;
                    LuaTable stamp = top == null ? null : top.Table("stamp"), files = top == null ? null : top.Table("files");
                    w.Obj().P("ok", true);
                    if (stamp != null) { object d = stamp.Get("daysTotal"); w.P("stampDay", d is long ? (long)d : -1); }
                    // the life journal: each person's dated lines, the village's own, and the families
                    LuaTable vil = LoadFile(files, "villager.lua"), lv = vil == null ? null : vil.Table("levels"); lv = lv == null ? null : lv.Table(h.Level);
                    w.Key("journal"); LuaLit.Json(w, lv == null ? null : lv.Table("people"));
                    w.Key("village"); LuaLit.Json(w, lv == null ? null : lv.Table("village"));
                    w.Key("began"); LuaLit.Json(w, lv == null ? null : lv.Get("began"));
                    // what each person has learned in each trade
                    LuaTable ex = LoadFile(files, "workshop_expertise.lua"); ex = ex == null ? null : ex.Table(h.Level);
                    w.Key("expertise"); LuaLit.Json(w, ex == null ? null : ex.Table("fam"));
                    w.End();
                }
                catch (Exception ex) { w.Obj().P("ok", false).P("why", "the mod's records for this save could not be read: " + ex.Message).End(); }
            }
            w.End(); return w.ToString();
        }
        static LuaTable LoadFile(LuaTable files, string name)
        {
            string text = files == null ? null : files.Get(name) as string; if (string.IsNullOrEmpty(text)) return null;
            return LuaLit.Parse(text) as LuaTable;
        }
        static SortedDictionary<int, long> IntMap(object v)
        {
            SortedDictionary<int, long> d = new SortedDictionary<int, long>(); MapVal m = v as MapVal; if (m == null) return d;
            for (int i = 0; i < m.Keys.Count && i < m.Values.Count; i++) { try { d[Convert.ToInt32(m.Keys[i], CI)] = Convert.ToInt64(m.Values[i], CI); } catch { } }
            return d;
        }
        static int Byte(List<Prop> l, string n) { object v = Gvas.Val(l, n); try { return v == null ? -1 : Convert.ToInt32(v, CI); } catch { return -1; } }

        // ---------------- joining saves of one game ----------------
        // Do two saves agree? Region logs: every whole day both hold must have the same end-of-day stock in every region
        // (the day each was saved on is cut short, so it is not compared). Trades: the older save's trades must be
        // the newer one's, in order, up to the older save's day. Returns the days and trades compared, or -1 on a
        // disagreement.
        static int Agree(Hist older, Hist newer, out string why)
        {
            why = null; int compared = 0, cut = Math.Min(older.DaysTotal, newer.DaysTotal);
            Dictionary<string, RegionLog> nl = new Dictionary<string, RegionLog>(); foreach (RegionLog l in newer.Logs) nl[l.Name] = l;
            int days = 0, bad = 0;
            foreach (RegionLog ol in older.Logs)
            {
                RegionLog m; if (!nl.TryGetValue(ol.Name, out m)) continue;
                foreach (KeyValuePair<int, Entry> e in ol.Days)
                {
                    if (e.Key >= cut) continue; Entry ne; if (!m.Days.TryGetValue(e.Key, out ne)) continue;
                    days++; if (ne.Sig != e.Value.Sig) bad++;
                }
            }
            if (bad > 0) { why = "their stores differ on " + bad + " of " + days + " region-days they share"; return -1; }
            compared += days;
            if (older.Trades.Count > 0)
            {
                // the newer save's trades up to the older one's day, aligned on the older save's first trade
                List<string> a = new List<string>(), b = new List<string>();
                foreach (Trade t in older.Trades) a.Add(t.Key);
                int first = older.Trades[0].Day;
                foreach (Trade t in newer.Trades) if (t.Day >= first && t.Day <= older.DaysTotal) b.Add(t.Key);
                // align on the older save's first trade, or, if the newer log has dropped its oldest ones, on the newer one's first
                int ia = 0, ib = b.IndexOf(a[0]);
                if (ib < 0 && b.Count > 0) { ib = 0; ia = a.IndexOf(b[0]); }
                if (b.Count > 0 && ia < 0) { why = "they have no trades in common"; return -1; }
                int n = b.Count == 0 ? 0 : Math.Min(a.Count - ia, b.Count - ib);
                for (int i = 0; i < n; i++) if (a[ia + i] != b[ib + i]) { why = "their trades part at trade " + (ia + i + 1); return -1; }
                compared += n;
            }
            if (compared == 0) why = "they share no days and no trades";
            return compared;
        }

        // the save and every older save of the same game, linked through any save already known to be of it
        public static string Json(string slot, bool join)
        {
            Hist target = Get(slot);
            List<Hist> chain = new List<Hist> { target }; List<string[]> left = new List<string[]>();
            if (join)
            {
                List<Hist> cands = new List<Hist>();
                foreach (SlotInfo si in Library.Scan(false))
                {
                    if (si.Slot == slot || si.Slot == "menu" || !si.HasMain || si.Error != null || si.Level != target.Level) continue;
                    try { Hist h = Get(si.Slot); if (h.DaysTotal <= target.DaysTotal) cands.Add(h); else left.Add(new[] { si.Slot, si.Name, "it is later in the game than this save" }); }
                    catch (Exception ex) { left.Add(new[] { si.Slot, si.Name, "it could not be read: " + ex.Message }); }
                }
                cands.Sort(delegate (Hist a, Hist b) { return b.DaysTotal.CompareTo(a.DaysTotal); });   // newest first
                foreach (Hist c in cands)
                {
                    string lastWhy = null; bool linked = false;
                    foreach (Hist k in chain)
                    {
                        if (k.DaysTotal < c.DaysTotal) continue;
                        string why; int n = Agree(c, k, out why);
                        if (n > 0) { linked = true; break; }
                        lastWhy = why;
                        if (n < 0) break;                                    // a disagreement with a known save settles it
                    }
                    if (linked) chain.Add(c); else left.Add(new[] { c.Slot, c.Name, lastWhy ?? "nothing to compare" });
                }
            }
            return Write(target, chain, left, join);
        }

        static string Write(Hist t, List<Hist> chain, List<string[]> left, bool join)
        {
            JW w = new JW(); w.Obj().P("ok", true).P("slot", t.Slot).P("name", t.Name).P("level", t.Level).P("daysTotal", t.DaysTotal).P("day", t.Day).P("year", t.Year)
                .P("k", t.K).P("player", t.Player).P("joined", join);
            if (t.Treasury >= 0) w.P("treasury", t.Treasury);
            w.Key("regions").Arr(); foreach (string[] r in t.Regions) w.Obj().P("i", int.Parse(r[0], CI)).P("name", r[1]).P("lord", int.Parse(r[2], CI)).P("mine", r[3] == "1").End(); w.EndArr();

            // where each part came from: the newest save that holds a day gives it
            w.Key("sources").Arr();
            foreach (Hist h in chain) w.Obj().P("slot", h.Slot).P("name", h.Name).P("daysTotal", h.DaysTotal).P("savedOn", h.SavedOn == DateTime.MinValue ? null : h.SavedOn.ToString("yyyy-MM-dd HH:mm", CI)).P("firstDay", h.FirstLogDay == int.MaxValue ? 0 : h.FirstLogDay).End();
            w.EndArr();
            w.Key("notJoined").Arr(); foreach (string[] l in left) w.Obj().P("slot", l[0]).P("name", l[1]).P("why", l[2]).End(); w.EndArr();

            w.Key("logs").Arr();
            foreach (RegionLog rl in t.Logs)
            {
                SortedDictionary<int, KeyValuePair<Entry, int>> days = new SortedDictionary<int, KeyValuePair<Entry, int>>();
                for (int si = 0; si < chain.Count; si++)
                    foreach (RegionLog l in chain[si].Logs)
                    {
                        if (l.Name != rl.Name) continue;
                        foreach (KeyValuePair<int, Entry> e in l.Days)
                        {
                            // a save's own save day is cut short: a newer save's copy of it wins, and the older one's is used only if nothing else has it
                            if (days.ContainsKey(e.Key)) continue;
                            if (si > 0 && e.Key >= chain[si].DaysTotal) continue;
                            days[e.Key] = new KeyValuePair<Entry, int>(e.Value, si);
                        }
                    }
                w.Obj().P("region", rl.Name).P("i", rl.Index).P("mine", rl.Mine).Key("days").Arr();
                foreach (KeyValuePair<int, KeyValuePair<Entry, int>> d in days)
                {
                    Entry e = d.Value.Key;
                    w.Obj().P("t", d.Key).P("src", d.Value.Value);
                    Map(w, "stock", e.Stock); Map(w, "made", e.Made); Map(w, "used", e.Used);
                    w.End();
                }
                w.EndArr().End();
            }
            w.EndArr();

            // trades: the target's own, and any older ones only an older save still holds
            List<Trade> trades = new List<Trade>(t.Trades); int firstDay = trades.Count > 0 ? trades[0].Day : int.MaxValue;
            for (int si = 1; si < chain.Count; si++)
            {
                List<Trade> earlier = new List<Trade>(); foreach (Trade x in chain[si].Trades) if (x.Day < firstDay) earlier.Add(x);
                if (earlier.Count > 0) { trades.InsertRange(0, earlier); firstDay = trades[0].Day; }
            }
            w.Key("trade").Arr();
            foreach (Trade x in trades) w.Obj().P("day", x.Day).P("good", x.Good).P("amt", x.Amt).P("price", x.Price).P("trader", x.Trader).P("from", x.From).P("to", x.To).P("import", x.Import).End();
            w.EndArr();
            w.Key("output").Raw(t.OutputJson).Key("arrivals").Raw(t.ArrivalsJson);
            w.End(); return w.ToString();
        }
        static void Map(JW w, string key, SortedDictionary<int, long> m) { w.Key(key).Obj(); foreach (KeyValuePair<int, long> kv in m) w.P(kv.Key.ToString(CI), kv.Value); w.End(); }
    }
}
