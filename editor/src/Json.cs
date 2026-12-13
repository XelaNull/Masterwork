// Domesday - tiny JSON writer (fast, no reflection) and request helpers.
using System;
using System.Collections.Generic;
using System.Globalization;
using System.Text;

namespace Domesday
{
    public class JW
    {
        public StringBuilder S = new StringBuilder(1 << 14);
        Stack<bool> first = new Stack<bool>(); bool afterKey;
        void Sep() { if (afterKey) { afterKey = false; return; } if (first.Count > 0) { if (first.Peek()) { first.Pop(); first.Push(false); } else S.Append(','); } }
        public JW Obj() { Sep(); S.Append('{'); first.Push(true); return this; }
        public JW End() { first.Pop(); S.Append('}'); return this; }
        public JW Arr() { Sep(); S.Append('['); first.Push(true); return this; }
        public JW EndArr() { first.Pop(); S.Append(']'); return this; }
        public JW Key(string k) { Sep(); Esc(k); S.Append(':'); afterKey = true; return this; }
        public JW Val(string v) { Sep(); if (v == null) S.Append("null"); else Esc(v); return this; }
        public JW Val(bool v) { Sep(); S.Append(v ? "true" : "false"); return this; }
        public JW Val(long v) { Sep(); S.Append(v.ToString(CultureInfo.InvariantCulture)); return this; }
        public JW Val(double v) { Sep(); if (double.IsNaN(v) || double.IsInfinity(v)) S.Append("null"); else S.Append(v.ToString("R", CultureInfo.InvariantCulture)); return this; }
        public JW Num(double v, int decimals) { Sep(); if (double.IsNaN(v) || double.IsInfinity(v)) S.Append("null"); else S.Append(Math.Round(v, decimals).ToString(CultureInfo.InvariantCulture)); return this; }
        public JW Null() { Sep(); S.Append("null"); return this; }
        public JW Raw(string json) { Sep(); S.Append(json); return this; }
        public JW P(string k, string v) { return Key(k).Val(v); }
        public JW P(string k, bool v) { return Key(k).Val(v); }
        public JW P(string k, long v) { return Key(k).Val(v); }
        public JW P(string k, double v) { return Key(k).Val(v); }
        public JW PN(string k, double v, int d) { return Key(k).Num(v, d); }
        void Esc(string s)
        {
            S.Append('"');
            foreach (char c in s)
            {
                switch (c)
                {
                    case '"': S.Append("\\\""); break;
                    case '\\': S.Append("\\\\"); break;
                    case '\n': S.Append("\\n"); break;
                    case '\r': S.Append("\\r"); break;
                    case '\t': S.Append("\\t"); break;
                    default: if (c < 32 || c == (char)0xE000 || c == (char)0x2028 || c == (char)0x2029) S.Append("\\u").Append(((int)c).ToString("x4")); else S.Append(c); break;
                }
            }
            S.Append('"');
        }
        public override string ToString() { return S.ToString(); }
    }

    public class Req
    {
        public Dictionary<string, object> D;
        public Req(Dictionary<string, object> d) { D = d ?? new Dictionary<string, object>(); }
        public bool Has(string k) { return D.ContainsKey(k) && D[k] != null; }
        public string Str(string k, string def) { return Has(k) ? Convert.ToString(D[k], CultureInfo.InvariantCulture) : def; }
        public double Num(string k, double def) { return Has(k) ? Convert.ToDouble(D[k], CultureInfo.InvariantCulture) : def; }
        public int Int(string k, int def) { return Has(k) ? (int)Math.Round(Convert.ToDouble(D[k], CultureInfo.InvariantCulture)) : def; }
        public bool Bool(string k, bool def) { return Has(k) ? Convert.ToBoolean(D[k], CultureInfo.InvariantCulture) : def; }
        public object Obj(string k) { return Has(k) ? D[k] : null; }
        public Req Sub(string k) { return new Req(Has(k) ? D[k] as Dictionary<string, object> : null); }
        public object[] Arr(string k) { if (!Has(k)) return new object[0]; object[] a = D[k] as object[]; if (a != null) return a; System.Collections.ArrayList al = D[k] as System.Collections.ArrayList; return al != null ? al.ToArray() : new object[0]; }
        public static double D2(object o) { return Convert.ToDouble(o, CultureInfo.InvariantCulture); }
    }

    public class UserError : Exception { public UserError(string m) : base(m) { } }
}
