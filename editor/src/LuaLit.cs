// Domesday - reads the Lua data files the game mod writes (a `return { ... }` of plain values) and turns them into
// JSON. Only literals: tables, strings (with %q escapes), numbers, true/false/nil, `--` comments. No code is run.
using System;
using System.Collections.Generic;
using System.Globalization;
using System.Text;

namespace Domesday
{
    public class LuaTable
    {
        public List<KeyValuePair<object, object>> Items = new List<KeyValuePair<object, object>>();
        public object Get(string key) { foreach (KeyValuePair<object, object> kv in Items) if (kv.Key is string && (string)kv.Key == key) return kv.Value; return null; }
        public LuaTable Table(string key) { return Get(key) as LuaTable; }
    }

    public class LuaLit
    {
        static readonly CultureInfo CI = CultureInfo.InvariantCulture;
        readonly string s; int i;
        LuaLit(string text) { s = text; }

        public static object Parse(string text)
        {
            LuaLit p = new LuaLit(text); p.Skip();
            if (p.Word("return")) p.Skip();
            object v = p.Value(); p.Skip();
            if (p.i < p.s.Length) throw new FormatException("unexpected text at " + p.i);
            return v;
        }

        void Skip()
        {
            while (i < s.Length)
            {
                char c = s[i];
                if (char.IsWhiteSpace(c)) { i++; continue; }
                if (c == '-' && i + 1 < s.Length && s[i + 1] == '-')
                {
                    i += 2;
                    if (i + 1 < s.Length && s[i] == '[' && s[i + 1] == '[') { int e = s.IndexOf("]]", i, StringComparison.Ordinal); i = e < 0 ? s.Length : e + 2; }
                    else { while (i < s.Length && s[i] != '\n') i++; }
                    continue;
                }
                break;
            }
        }
        bool Word(string w)
        {
            if (string.CompareOrdinal(s, i, w, 0, w.Length) != 0) return false;
            int e = i + w.Length; if (e < s.Length && (char.IsLetterOrDigit(s[e]) || s[e] == '_')) return false;
            i = e; return true;
        }
        object Value()
        {
            Skip(); if (i >= s.Length) throw new FormatException("unexpected end");
            char c = s[i];
            if (c == '{') return Table();
            if (c == '"' || c == '\'') return Str();
            if (Word("true")) return true;
            if (Word("false")) return false;
            if (Word("nil")) return null;
            return Num();
        }
        LuaTable Table()
        {
            LuaTable t = new LuaTable(); i++; long next = 1;
            while (true)
            {
                Skip(); if (i >= s.Length) throw new FormatException("unclosed table");
                if (s[i] == '}') { i++; return t; }
                object key; object val;
                if (s[i] == '[') { i++; key = Value(); Skip(); Expect(']'); Skip(); Expect('='); val = Value(); }
                else if (char.IsLetter(s[i]) || s[i] == '_')
                {
                    int st = i; while (i < s.Length && (char.IsLetterOrDigit(s[i]) || s[i] == '_')) i++;
                    string name = s.Substring(st, i - st); Skip();
                    if (i < s.Length && s[i] == '=' && !(i + 1 < s.Length && s[i + 1] == '=')) { i++; key = name; val = Value(); }
                    else { i = st; key = next++; val = Value(); }
                }
                else { key = next++; val = Value(); }
                if (key is double && (double)key == Math.Floor((double)key)) key = (long)(double)key;
                t.Items.Add(new KeyValuePair<object, object>(key, val));
                Skip(); if (i < s.Length && (s[i] == ',' || s[i] == ';')) i++;
            }
        }
        void Expect(char c) { if (i >= s.Length || s[i] != c) throw new FormatException("expected '" + c + "' at " + i); i++; }
        string Str()
        {
            char q = s[i++]; StringBuilder b = new StringBuilder();
            while (true)
            {
                if (i >= s.Length) throw new FormatException("unclosed string");
                char c = s[i++];
                if (c == q) return b.ToString();
                if (c != '\\') { b.Append(c); continue; }
                char e = s[i++];
                switch (e)
                {
                    case 'n': b.Append('\n'); break;
                    case 'r': b.Append('\r'); break;
                    case 't': b.Append('\t'); break;
                    case 'a': b.Append('\a'); break;
                    case 'b': b.Append('\b'); break;
                    case 'f': b.Append('\f'); break;
                    case 'v': b.Append('\v'); break;
                    case '\r': if (i < s.Length && s[i] == '\n') i++; b.Append('\n'); break;
                    case '\n': b.Append('\n'); break;
                    default:
                        if (char.IsDigit(e)) { int n = e - '0', k = 1; while (k < 3 && i < s.Length && char.IsDigit(s[i])) { n = n * 10 + (s[i++] - '0'); k++; } b.Append((char)n); }
                        else b.Append(e);
                        break;
                }
            }
        }
        object Num()
        {
            int st = i;
            if (s[i] == '-' || s[i] == '+') i++;
            if (i + 1 < s.Length && s[i] == '0' && (s[i + 1] == 'x' || s[i + 1] == 'X')) { i += 2; int h = i; while (i < s.Length && Uri.IsHexDigit(s[i])) i++; return (long)Convert.ToUInt64(s.Substring(h, i - h), 16) * (s[st] == '-' ? -1 : 1); }
            while (i < s.Length && (char.IsDigit(s[i]) || s[i] == '.' || s[i] == 'e' || s[i] == 'E' || ((s[i] == '-' || s[i] == '+') && (s[i - 1] == 'e' || s[i - 1] == 'E')))) i++;
            string t = s.Substring(st, i - st);
            if (t.Length == 0) throw new FormatException("unexpected '" + s[st] + "' at " + st);
            if (t == "-") throw new FormatException("bad number at " + st);
            long l; if (long.TryParse(t, NumberStyles.AllowLeadingSign, CI, out l)) return l;
            return double.Parse(t, NumberStyles.Float, CI);
        }

        // ---- to JSON: a table whose keys are exactly 1..n is an array, any other an object ----
        public static void Json(JW w, object v)
        {
            if (v == null) { w.Null(); return; }
            if (v is bool) { w.Val((bool)v); return; }
            if (v is long) { w.Val((long)v); return; }
            if (v is double) { w.Val((double)v); return; }
            if (v is string) { w.Val((string)v); return; }
            LuaTable t = v as LuaTable; if (t == null) { w.Null(); return; }
            bool arr = t.Items.Count > 0; long n = 1;
            foreach (KeyValuePair<object, object> kv in t.Items) if (!(kv.Key is long) || (long)kv.Key != n++) { arr = false; break; }
            if (arr) { w.Arr(); foreach (KeyValuePair<object, object> kv in t.Items) Json(w, kv.Value); w.EndArr(); return; }
            w.Obj(); foreach (KeyValuePair<object, object> kv in t.Items) { w.Key(Convert.ToString(kv.Key, CI)); Json(w, kv.Value); } w.End();
        }
    }
}
