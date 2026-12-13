// Domesday - schema survey: walks parsed documents and records every distinct property path with type, counts and observed values.
using System;
using System.Collections.Generic;
using System.Globalization;
using System.Text;

namespace Domesday
{
    public class SchemaEntry
    {
        public string Path, Type; public int Order; public long Count; public int Files;
        public double Min = double.MaxValue, Max = double.MinValue; public bool Numeric;
        public Dictionary<string, int> Samples = new Dictionary<string, int>(); public bool SamplesOverflow;
        public int MinLen = int.MaxValue, MaxLen = -1; public long Opaque;
        public HashSet<string> SeenIn = new HashSet<string>();
    }

    public class Schema
    {
        public Dictionary<string, SchemaEntry> Map = new Dictionary<string, SchemaEntry>();
        public List<SchemaEntry> Ordered = new List<SchemaEntry>();
        string file;

        SchemaEntry E(string path, string type)
        {
            SchemaEntry e; if (!Map.TryGetValue(path, out e)) { e = new SchemaEntry(); e.Path = path; e.Type = type; e.Order = Ordered.Count; Map[path] = e; Ordered.Add(e); }
            e.Count++; e.SeenIn.Add(file); return e;
        }
        void Num(SchemaEntry e, double v) { e.Numeric = true; if (v < e.Min) e.Min = v; if (v > e.Max) e.Max = v; Sample(e, v.ToString("0.###", CultureInfo.InvariantCulture)); }
        void Sample(SchemaEntry e, string s) { if (s == null) s = "<null>"; if (s.Length > 60) s = s.Substring(0, 57) + "..."; int c; if (e.Samples.TryGetValue(s, out c)) e.Samples[s] = c + 1; else if (e.Samples.Count < 40) e.Samples[s] = 1; else e.SamplesOverflow = true; }
        void Len(SchemaEntry e, int n) { if (n < e.MinLen) e.MinLen = n; if (n > e.MaxLen) e.MaxLen = n; }

        public void Add(string fileName, Document d) { file = fileName; Walk("", d.Root); }

        void Walk(string prefix, List<Prop> props)
        {
            foreach (Prop p in props)
            {
                string path = prefix.Length == 0 ? p.Name : prefix + "." + p.Name;
                SchemaEntry e = E(path, p.Type.Short());
                object v = p.Value;
                if (v is Opaque) { e.Opaque++; Len(e, ((Opaque)v).Data.Length); }
                else if (v is List<Prop>) Walk(path, (List<Prop>)v);
                else if (v is RawStruct) Sample(e, Describe.Raw(p.Type.StructName, ((RawStruct)v).Data));
                else if (v is StructArray) { StructArray a = (StructArray)v; Len(e, a.Items.Count); foreach (List<Prop> it in a.Items) Walk(path + "[]", it); }
                else if (v is RawArray) { RawArray a = (RawArray)v; Len(e, a.Count); string et = p.Type.Inner[0].Name; if (a.Count > 0 && a.Count <= 64 && (et == "IntProperty")) { for (int i = 0; i < a.Count; i++) Num(e, BitConverter.ToInt32(a.Data, i * 4)); } }
                else if (v is StringArray) { StringArray a = (StringArray)v; Len(e, a.Items.Count); foreach (string s in a.Items) Sample(e, Gvas.Clean(s)); }
                else if (v is MapVal)
                {
                    MapVal m = (MapVal)v; Len(e, m.Keys.Count);
                    for (int i = 0; i < m.Keys.Count; i++)
                    {
                        object k = m.Keys[i]; if (!(k is List<Prop>) && !(k is RawStruct)) Sample(e, "key:" + Convert.ToString(k, CultureInfo.InvariantCulture));
                        if (k is List<Prop>) Walk(path + "{key}", (List<Prop>)k);
                        if (!m.IsSet) { object x = m.Values[i]; if (x is List<Prop>) Walk(path + "{}", (List<Prop>)x); else if (!(x is RawStruct)) { SchemaEntry ve = E(path + "{}", p.Type.Inner[1].Short()); if (x is string) Sample(ve, Gvas.Clean((string)x)); else Num(ve, Convert.ToDouble(x, CultureInfo.InvariantCulture)); } }
                    }
                }
                else if (v is bool) Sample(e, (bool)v ? "true" : "false");
                else if (v is string) Sample(e, Gvas.Clean((string)v));
                else if (v == null) Sample(e, "<null>");
                else Num(e, Convert.ToDouble(v, CultureInfo.InvariantCulture));
            }
        }

        public string Report(int fileCount)
        {
            StringBuilder sb = new StringBuilder();
            foreach (SchemaEntry e in Ordered)
            {
                sb.Append(e.Path).Append("  :: ").Append(e.Type).Append("  x").Append(e.Count);
                if (e.SeenIn.Count != fileCount) sb.Append("  files=").Append(e.SeenIn.Count).Append('/').Append(fileCount);
                if (e.MaxLen >= 0) sb.Append("  len=").Append(e.MinLen == e.MaxLen ? e.MinLen.ToString() : e.MinLen + ".." + e.MaxLen);
                if (e.Opaque > 0) sb.Append("  OPAQUE=").Append(e.Opaque);
                if (e.Numeric && e.Samples.Count > 6) sb.Append("  range=").Append(e.Min.ToString("0.###", CultureInfo.InvariantCulture)).Append("..").Append(e.Max.ToString("0.###", CultureInfo.InvariantCulture));
                else if (e.Samples.Count > 0)
                {
                    List<KeyValuePair<string, int>> l = new List<KeyValuePair<string, int>>(e.Samples); l.Sort(delegate (KeyValuePair<string, int> a, KeyValuePair<string, int> b) { return b.Value.CompareTo(a.Value); });
                    sb.Append("  = "); int n = 0; foreach (KeyValuePair<string, int> kv in l) { if (n++ >= 10) { sb.Append(" ..."); break; } sb.Append(n > 1 ? " | " : "").Append(kv.Key); if (kv.Value > 1) sb.Append('(').Append(kv.Value).Append(')'); }
                    if (e.SamplesOverflow) sb.Append(" (+more)");
                }
                sb.AppendLine();
            }
            return sb.ToString();
        }
    }

    public static class Describe
    {
        public static string Raw(string structName, byte[] d)
        {
            CultureInfo ci = CultureInfo.InvariantCulture;
            switch (structName)
            {
                case "Vector": case "Rotator": if (d.Length == 24) return "(" + BitConverter.ToDouble(d, 0).ToString("0.#", ci) + ", " + BitConverter.ToDouble(d, 8).ToString("0.#", ci) + ", " + BitConverter.ToDouble(d, 16).ToString("0.#", ci) + ")"; break;
                case "Vector2D": if (d.Length == 16) return "(" + BitConverter.ToDouble(d, 0).ToString("0.###", ci) + ", " + BitConverter.ToDouble(d, 8).ToString("0.###", ci) + ")"; break;
                case "Quat": if (d.Length == 32) return "quat(" + BitConverter.ToDouble(d, 0).ToString("0.###", ci) + ", " + BitConverter.ToDouble(d, 8).ToString("0.###", ci) + ", " + BitConverter.ToDouble(d, 16).ToString("0.###", ci) + ", " + BitConverter.ToDouble(d, 24).ToString("0.###", ci) + ")"; break;
                case "LinearColor": if (d.Length == 16) return "rgba(" + BitConverter.ToSingle(d, 0).ToString("0.###", ci) + ", " + BitConverter.ToSingle(d, 4).ToString("0.###", ci) + ", " + BitConverter.ToSingle(d, 8).ToString("0.###", ci) + ", " + BitConverter.ToSingle(d, 12).ToString("0.###", ci) + ")"; break;
                case "Color": if (d.Length == 4) return "bgra(" + d[0] + "," + d[1] + "," + d[2] + "," + d[3] + ")"; break;
                case "DateTime": if (d.Length == 8) { long t = BitConverter.ToInt64(d, 0); try { return new DateTime(t).ToString("yyyy-MM-dd HH:mm:ss", ci); } catch { return "ticks " + t; } }
                    break;
                case "Guid": if (d.Length == 16) return new Guid(d).ToString();
                    break;
            }
            return (structName ?? "?") + "[" + d.Length + " bytes]";
        }
    }
}
