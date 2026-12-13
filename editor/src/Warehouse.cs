// Domesday - the warehouse's reader (PLATFORM.md phase 2): the files the game mod writes under
// <game>\...\Mods\DomesdayBridge\data\warehouse\ (index.json, events_<T>.ndjson, days_<T>.ndjson).
// A timeline's history is its parent's records up to its branch point, then its own: Stitch() walks the chain.
// Read only: nothing here writes to the warehouse or to a save.
using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Text;
using System.Text.RegularExpressions;
using System.Web.Script.Serialization;

namespace Domesday
{
    public static class Warehouse
    {
        static readonly CultureInfo CI = CultureInfo.InvariantCulture;
        static readonly Regex SeqRx = new Regex("\"seq\":(\\d+)", RegexOptions.Compiled);
        static readonly Regex IdRx = new Regex("^t\\d+$", RegexOptions.Compiled);

        public static string Dir() { string b = GameLink.BridgeDir(); return b == null ? null : Path.Combine(b, "data", "warehouse"); }

        static Dictionary<string, object> Index()
        {
            string d = Dir(); if (d == null) throw new UserError("the game was not found, so neither was the mod's warehouse");
            string f = Path.Combine(d, "index.json");
            if (!File.Exists(f)) throw new UserError(!GameLink.ModInstalled() ? GameLink.NoModHelp : "the mod has not written its warehouse yet (no index.json in " + d + "): start the game with the mod");
            JavaScriptSerializer js = new JavaScriptSerializer(); js.MaxJsonLength = int.MaxValue;
            Dictionary<string, object> ix = js.DeserializeObject(ReadShared(f)) as Dictionary<string, object>;
            if (ix == null) throw new UserError("the warehouse's index.json could not be read");
            return ix;
        }
        // the game may be appending to a file while we read it
        static string ReadShared(string f)
        {
            using (FileStream s = new FileStream(f, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete))
            using (StreamReader r = new StreamReader(s, Encoding.UTF8)) return r.ReadToEnd();
        }
        static Dictionary<string, object> Obj(Dictionary<string, object> d, string k) { object o; return d != null && d.TryGetValue(k, out o) ? o as Dictionary<string, object> : null; }
        static string Str(Dictionary<string, object> d, string k) { object o; return d != null && d.TryGetValue(k, out o) && o != null ? Convert.ToString(o, CI) : null; }
        static long Num(Dictionary<string, object> d, string k, long def) { object o; if (d == null || !d.TryGetValue(k, out o) || o == null) return def; try { return Convert.ToInt64(o, CI); } catch { return def; } }

        // the chain from the root down to `tid`: (timeline, last seq taken from it)
        static List<KeyValuePair<string, long>> Chain(Dictionary<string, object> ix, string tid)
        {
            Dictionary<string, object> tls = Obj(ix, "timelines");
            if (tls == null || !tls.ContainsKey(tid)) throw new UserError("no timeline " + tid);
            List<KeyValuePair<string, long>> up = new List<KeyValuePair<string, long>>();
            string cur = tid; long cut = long.MaxValue; HashSet<string> seen = new HashSet<string>();
            while (cur != null && tls.ContainsKey(cur) && seen.Add(cur))
            {
                up.Add(new KeyValuePair<string, long>(cur, cut));
                Dictionary<string, object> t = Obj(tls, cur);
                string parent = Str(t, "parent");
                cut = Num(t, "from", 0);
                cur = parent;
            }
            up.Reverse();
            return up;
        }
        // the JSON lines of `kind` ("days" or "events") along the chain, each with the timeline it came from
        static List<string> Stitch(string kind, string tid, out Dictionary<string, object> ix)
        {
            ix = Index();
            if (string.IsNullOrEmpty(tid)) tid = Str(ix, "current");
            if (tid == null || !IdRx.IsMatch(tid)) throw new UserError("bad timeline name");
            List<string> lines = new List<string>();
            foreach (KeyValuePair<string, long> part in Chain(ix, tid))
            {
                string f = Path.Combine(Dir(), kind + "_" + part.Key + ".ndjson");
                if (!File.Exists(f)) continue;
                foreach (string raw in ReadShared(f).Split('\n'))
                {
                    string line = raw.Trim(); if (line.Length < 2 || line[0] != '{') continue;
                    Match m = SeqRx.Match(line); long seq = m.Success ? long.Parse(m.Groups[1].Value, CI) : 0;
                    if (seq > part.Value) continue;                       // past the point the child branched off
                    lines.Add(line.Substring(0, line.Length - 1) + ",\"timeline\":\"" + part.Key + "\"}");
                }
            }
            return lines;
        }

        public static string TimelinesJson()
        {
            string d = Dir(); string f = d == null ? null : Path.Combine(d, "index.json");
            if (f == null || !File.Exists(f)) { JW w = new JW(); w.Obj().P("ok", false).P("folder", d).P("why", d == null ? "the game was not found" : !GameLink.ModInstalled() ? GameLink.NoModHelp : "the mod has not written its warehouse yet: start the game with the mod").End(); return w.ToString(); }
            return "{\"ok\":true,\"folder\":" + Q(d) + ",\"index\":" + ReadShared(f) + "}";
        }
        public static string LinesJson(string kind, string tid)
        {
            Dictionary<string, object> ix; List<string> lines = Stitch(kind, tid, out ix);
            return "{\"ok\":true,\"timeline\":" + Q(string.IsNullOrEmpty(tid) ? Str(ix, "current") : tid) + ",\"count\":" + lines.Count + ",\"rows\":[" + string.Join(",", lines.ToArray()) + "]}";
        }

        // the days as CSV: one row a day, the town's totals, the weather, and a column per kind of building
        public static string DaysCsv(string tid)
        {
            Dictionary<string, object> ix; List<string> lines = Stitch("days", tid, out ix);
            JavaScriptSerializer js = new JavaScriptSerializer(); js.MaxJsonLength = int.MaxValue;
            List<Dictionary<string, object>> rows = new List<Dictionary<string, object>>(); SortedSet<int> kinds = new SortedSet<int>();
            foreach (string l in lines)
            {
                Dictionary<string, object> r = js.DeserializeObject(l) as Dictionary<string, object>; if (r == null) continue; rows.Add(r);
                Dictionary<string, object> b = Obj(r, "buildings"); if (b != null) foreach (string k in b.Keys) { int n; if (int.TryParse(k, NumberStyles.Integer, CI, out n)) kinds.Add(n); }
            }
            StringBuilder sb = new StringBuilder();
            List<string> head = new List<string> { "timeline", "seq", "game_day", "year", "month", "day_of_year", "people", "families", "wealth", "firewood", "silver", "influence", "buildings", "building_sites", "rain", "snow", "cloud", "wind", "lying_snow", "drought" };
            foreach (int k in kinds) head.Add("building_type_" + k);
            sb.Append(string.Join(",", head.ToArray())).Append("\r\n");
            foreach (Dictionary<string, object> r in rows)
            {
                long families = 0, wealth = 0, firewood = 0;
                object regs; if (r.TryGetValue("regions", out regs) && regs is object[])
                    foreach (object o in (object[])regs) { Dictionary<string, object> g = o as Dictionary<string, object>; families += Num(g, "families", 0); wealth += Num(g, "wealth", 0); firewood += Num(g, "firewood", 0); }
                Dictionary<string, object> w = Obj(r, "weather"); Dictionary<string, object> b = Obj(r, "buildings");
                List<string> cells = new List<string> { Str(r, "timeline"), Str(r, "seq"), Str(r, "day"), Str(r, "year"), Str(r, "month"), Str(r, "dayOfYear"), Str(r, "people"),
                    families.ToString(CI), wealth.ToString(CI), firewood.ToString(CI), Str(r, "silver"), Str(r, "influence"), Str(r, "built"), Str(r, "sites"),
                    Str(w, "rain"), Str(w, "snow"), Str(w, "cloud"), Str(w, "wind"), Str(w, "lyingSnow"), Str(w, "drought") };
                foreach (int k in kinds) cells.Add(Num(b, k.ToString(CI), 0).ToString(CI));
                sb.Append(string.Join(",", cells.ConvertAll(Cell).ToArray())).Append("\r\n");
            }
            return sb.ToString();
        }
        static string Cell(string s) { if (s == null) return ""; return s.IndexOfAny(new[] { ',', '"', '\n' }) >= 0 ? "\"" + s.Replace("\"", "\"\"") + "\"" : s; }
        static string Q(string s) { JW w = new JW(); w.Val(s); return w.ToString(); }
    }
}
