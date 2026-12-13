// Domesday - an open save: document, undo journal, and the generic "every flag" tree API (browse / get / set / array ops / search).
using System;
using System.Collections.Generic;
using System.Globalization;
using System.Text;

namespace Domesday
{
    public class Txn { public string Desc; public string Kind; public DateTime When = DateTime.Now; public List<Action> Undo = new List<Action>(), Redo = new List<Action>(); }

    public class Target
    {
        public List<Prop> List; public Prop P; public int Index = -1; public string Part; // Part: null | elem | entry | k | v
    }

    public partial class Session
    {
        public string Dir, Slot, SourceSlot; public Document Doc, Descr; public bool Dirty; public int Rev;
        public List<Txn> Done = new List<Txn>(), Undone = new List<Txn>(); Txn cur;
        static readonly CultureInfo CI = CultureInfo.InvariantCulture;

        // ---------------- journal ----------------
        public void Begin(string desc, string kind) { if (cur != null) throw new InvalidOperationException("nested transaction"); cur = new Txn(); cur.Desc = desc; cur.Kind = kind; ReserveBegin(); }
        // Dirty means: the journal differs from what was last opened or written (or the charter is a fresh forging that has no file yet)
        public int CleanAt; public bool Unwritten;
        void Mark() { Dirty = Unwritten || Done.Count != CleanAt; }
        public void MarkClean() { CleanAt = Done.Count; Unwritten = false; Dirty = false; }
        // the hunting and fishing reserves follow the edit inside the same undo step (Reserve.cs)
        public bool Commit() { if (cur != null && cur.Undo.Count > 0) ReserveSync(); Txn t = cur; cur = null; if (t == null || t.Undo.Count == 0) return false; Done.Add(t); Undone.Clear(); if (Done.Count <= CleanAt) CleanAt = -1; Mark(); Rev++; Invalidate(); return true; }
        public void Abort() { Txn t = cur; cur = null; if (t != null) for (int i = t.Undo.Count - 1; i >= 0; i--) t.Undo[i](); Invalidate(); }
        public void Describe(string d) { if (cur != null) cur.Desc = d; }
        void Rec(Action undo, Action redo) { if (cur == null) throw new InvalidOperationException("mutation outside transaction"); cur.Undo.Add(undo); cur.Redo.Add(redo); }
        public bool UndoOne() { if (Done.Count == 0) return false; Txn t = Done[Done.Count - 1]; Done.RemoveAt(Done.Count - 1); for (int i = t.Undo.Count - 1; i >= 0; i--) t.Undo[i](); Undone.Add(t); Rev++; Mark(); Invalidate(); return true; }
        public bool RedoOne() { if (Undone.Count == 0) return false; Txn t = Undone[Undone.Count - 1]; Undone.RemoveAt(Undone.Count - 1); foreach (Action a in t.Redo) a(); Done.Add(t); Rev++; Mark(); Invalidate(); return true; }

        // ---------------- mutation primitives (all undoable) ----------------
        public void SetVal(Prop p, object nv) { object ov = p.Value; if (Equals(ov, nv)) return; p.Value = nv; Rec(delegate { p.Value = ov; }, delegate { p.Value = nv; }); }
        public void SetBytes(byte[] target, int off, byte[] nv)
        {
            byte[] ov = new byte[nv.Length]; Buffer.BlockCopy(target, off, ov, 0, nv.Length);
            bool same = true; for (int i = 0; i < nv.Length; i++) if (ov[i] != nv[i]) { same = false; break; }
            if (same) return;
            Buffer.BlockCopy(nv, 0, target, off, nv.Length);
            Rec(delegate { Buffer.BlockCopy(ov, 0, target, off, ov.Length); }, delegate { Buffer.BlockCopy(nv, 0, target, off, nv.Length); });
        }
        public void SetVec(RawStruct s, double x, double y, double z) { byte[] nv = new byte[24]; Buffer.BlockCopy(BitConverter.GetBytes(x), 0, nv, 0, 8); Buffer.BlockCopy(BitConverter.GetBytes(y), 0, nv, 8, 8); Buffer.BlockCopy(BitConverter.GetBytes(z), 0, nv, 16, 8); SetBytes(s.Data, 0, nv); }
        public void ShiftVec(object rawStruct, double dx, double dy, double dz) { RawStruct s = rawStruct as RawStruct; if (s == null || s.Data.Length < 24) return; double[] v = Gvas.Vec(s); if (v[0] == 0 && v[1] == 0 && v[2] == 0) return; SetVec(s, v[0] + dx, v[1] + dy, v[2] + dz); }
        public void ShiftVecArray(object rawArray, double dx, double dy, double dz)
        {
            RawArray a = rawArray as RawArray; if (a == null || a.Count == 0 || a.ElemSize != 24) return;
            byte[] nv = (byte[])a.Data.Clone();
            for (int i = 0; i < a.Count; i++) { int o = i * 24; double x = BitConverter.ToDouble(nv, o) + dx, y = BitConverter.ToDouble(nv, o + 8) + dy, z = BitConverter.ToDouble(nv, o + 16) + dz; Buffer.BlockCopy(BitConverter.GetBytes(x), 0, nv, o, 8); Buffer.BlockCopy(BitConverter.GetBytes(y), 0, nv, o + 8, 8); Buffer.BlockCopy(BitConverter.GetBytes(z), 0, nv, o + 16, 8); }
            SetBytes(a.Data, 0, nv);
        }
        public void ListInsert<T>(List<T> l, int i, T item) { l.Insert(i, item); Rec(delegate { l.RemoveAt(i); }, delegate { l.Insert(i, item); }); }
        public void ListRemove<T>(List<T> l, int i) { T item = l[i]; l.RemoveAt(i); Rec(delegate { l.Insert(i, item); }, delegate { l.RemoveAt(i); }); }
        public void ListSet<T>(List<T> l, int i, T nv) { T ov = l[i]; l[i] = nv; Rec(delegate { l[i] = ov; }, delegate { l[i] = nv; }); }
        public void SetP(List<Prop> l, string name, object v) { Prop p = Gvas.Find(l, name); if (p != null) SetVal(p, v); }

        // ---------------- path resolution ----------------
        static Prop FindSeg(List<Prop> l, string seg)
        {
            int k = 0; string name = seg; int t = seg.LastIndexOf('~'); if (t > 0) { int kk; if (int.TryParse(seg.Substring(t + 1), out kk)) { k = kk; name = seg.Substring(0, t); } }
            foreach (Prop p in l) if (p.Name == name) { if (k == 0) return p; k--; }
            throw new UserError("no property '" + seg + "'");
        }
        public Target Resolve(string path)
        {
            Target t = new Target(); t.List = Doc.Root;
            foreach (string seg in (path ?? "").Split(new char[] { '/' }, StringSplitOptions.RemoveEmptyEntries))
            {
                if (t.List != null) { Target n = new Target(); n.P = FindSeg(t.List, seg); t = n; continue; }
                object v = Current(t);
                if (v is List<Prop>) { Target n = new Target(); n.P = FindSeg((List<Prop>)v, seg); t = n; continue; }
                if (t.Index < 0)
                {
                    int i; if (!int.TryParse(seg, out i)) throw new UserError("expected an index, got '" + seg + "'");
                    Target n = new Target(); n.P = t.P; n.Index = i;
                    if (v is StructArray) { if (i < 0 || i >= ((StructArray)v).Items.Count) throw new UserError("index out of range"); n.Part = "elem"; t = n; continue; }
                    if (v is StringArray) { if (i < 0 || i >= ((StringArray)v).Items.Count) throw new UserError("index out of range"); n.Part = "elem"; t = n; continue; }
                    if (v is RawArray) { if (i < 0 || i >= ((RawArray)v).Count) throw new UserError("index out of range"); n.Part = "elem"; t = n; continue; }
                    if (v is MapVal) { if (i < 0 || i >= ((MapVal)v).Keys.Count) throw new UserError("index out of range"); n.Part = "entry"; t = n; continue; }
                }
                else if (t.Part == "entry" && (seg == "k" || seg == "v")) { Target n = new Target(); n.P = t.P; n.Index = t.Index; n.Part = seg; t = n; continue; }
                throw new UserError("cannot descend into '" + seg + "'");
            }
            return t;
        }
        object Current(Target t)
        {
            if (t.List != null) return t.List;
            object v = t.P.Value; if (t.Index < 0) return v;
            if (t.Part == "elem") { if (v is StructArray) return ((StructArray)v).Items[t.Index]; if (v is StringArray) return ((StringArray)v).Items[t.Index]; return null; }
            if (t.Part == "k") return ((MapVal)v).Keys[t.Index];
            if (t.Part == "v") return ((MapVal)v).Values[t.Index];
            return null;
        }
        TypeName CurrentType(Target t)
        {
            if (t.P == null) return null; if (t.Index < 0) return t.P.Type;
            if (t.Part == "elem" || t.Part == "k") return t.P.Type.Inner[0];
            if (t.Part == "v") return t.P.Type.Inner[1];
            return null;
        }

        // ---------------- value <-> JSON ----------------
        static string EditorType(TypeName t, object v)
        {
            if (t == null) return "none";
            switch (t.Name)
            {
                case "IntProperty": case "UInt32Property": case "Int64Property": case "UInt64Property": case "Int8Property": case "Int16Property": case "UInt16Property": return "int";
                case "FloatProperty": case "DoubleProperty": return "float";
                case "BoolProperty": return "bool";
                case "ByteProperty": return v is string ? "enum" : "int";
                case "EnumProperty": return "enum";
                case "StrProperty": case "NameProperty": case "ObjectProperty": return "str";
                case "StructProperty":
                    switch (t.StructName) { case "Vector": case "Rotator": return "vec3"; case "Vector2D": return "vec2"; case "Quat": return "quat"; case "Color": return "color"; case "LinearColor": return "lcolor"; case "DateTime": return "datetime"; case "Guid": return "guid"; }
                    return "hex";
            }
            return "none";
        }
        static void WriteScalar(JW w, TypeName t, object v)
        {
            if (v == null) { w.Null(); return; }
            if (v is bool) { w.Val((bool)v); return; }
            if (v is string) { w.Val(Gvas.Clean((string)v)); return; }
            if (v is float) { w.Val((double)(float)v); return; }
            if (v is double) { w.Val((double)v); return; }
            if (v is ulong) { ulong u = (ulong)v; if (u > 9007199254740991UL) w.Val(u.ToString(CI)); else w.Val((long)u); return; }
            if (v is RawStruct) { WriteRaw(w, t == null ? null : t.StructName, ((RawStruct)v).Data, 0, ((RawStruct)v).Data.Length); return; }
            if (v is Opaque) { w.Val("<" + ((Opaque)v).Data.Length + " opaque bytes>"); return; }
            w.Val(Convert.ToInt64(v, CI));
        }
        static void WriteRaw(JW w, string sn, byte[] d, int o, int len)
        {
            switch (sn)
            {
                case "Vector": case "Rotator": if (len == 24) { w.Arr().Val(BitConverter.ToDouble(d, o)).Val(BitConverter.ToDouble(d, o + 8)).Val(BitConverter.ToDouble(d, o + 16)).EndArr(); return; } break;
                case "Vector2D": if (len == 16) { w.Arr().Val(BitConverter.ToDouble(d, o)).Val(BitConverter.ToDouble(d, o + 8)).EndArr(); return; } break;
                case "Quat": if (len == 32) { w.Arr().Val(BitConverter.ToDouble(d, o)).Val(BitConverter.ToDouble(d, o + 8)).Val(BitConverter.ToDouble(d, o + 16)).Val(BitConverter.ToDouble(d, o + 24)).EndArr(); return; } break;
                case "LinearColor": if (len == 16) { w.Arr().Val((double)BitConverter.ToSingle(d, o)).Val((double)BitConverter.ToSingle(d, o + 4)).Val((double)BitConverter.ToSingle(d, o + 8)).Val((double)BitConverter.ToSingle(d, o + 12)).EndArr(); return; } break;
                case "Color": if (len == 4) { w.Arr().Val((long)d[o]).Val((long)d[o + 1]).Val((long)d[o + 2]).Val((long)d[o + 3]).EndArr(); return; } break;
                case "DateTime": if (len == 8) { long t = BitConverter.ToInt64(d, o); try { w.Val(new DateTime(t).ToString("yyyy-MM-ddTHH:mm:ss", CI)); } catch { w.Val(t.ToString(CI)); } return; } break;
                case "Guid": if (len == 16) { byte[] g = new byte[16]; Buffer.BlockCopy(d, o, g, 0, 16); w.Val(new Guid(g).ToString()); return; } break;
            }
            StringBuilder sb = new StringBuilder(); for (int i = 0; i < len && i < 64; i++) sb.Append(d[o + i].ToString("x2")); if (len > 64) sb.Append("..."); w.Val(sb.ToString());
        }
        static object RawElem(TypeName et, RawArray a, int i)
        {
            int es = a.ElemSize, o = i * es;
            switch (et.Name)
            {
                case "IntProperty": return BitConverter.ToInt32(a.Data, o);
                case "UInt32Property": return BitConverter.ToUInt32(a.Data, o);
                case "FloatProperty": return BitConverter.ToSingle(a.Data, o);
                case "DoubleProperty": return BitConverter.ToDouble(a.Data, o);
                case "Int64Property": return BitConverter.ToInt64(a.Data, o);
                case "UInt64Property": return BitConverter.ToUInt64(a.Data, o);
                case "BoolProperty": return a.Data[o] != 0;
                case "ByteProperty": case "Int8Property": return a.Data[o];
            }
            byte[] b = new byte[es]; Buffer.BlockCopy(a.Data, o, b, 0, es); return new RawStruct(b);
        }
        static byte[] ToBytes(TypeName t, object json, int size)
        {
            switch (t.Name)
            {
                case "IntProperty": return BitConverter.GetBytes((int)Math.Round(Req.D2(json)));
                case "UInt32Property": return BitConverter.GetBytes((uint)Math.Round(Req.D2(json)));
                case "FloatProperty": return BitConverter.GetBytes((float)Req.D2(json));
                case "DoubleProperty": return BitConverter.GetBytes(Req.D2(json));
                case "Int64Property": return BitConverter.GetBytes((long)Math.Round(Req.D2(json)));
                case "UInt64Property": return BitConverter.GetBytes((ulong)Math.Round(Req.D2(json)));
                case "BoolProperty": return new byte[] { Convert.ToBoolean(json, CI) ? (byte)1 : (byte)0 };
                case "ByteProperty": case "Int8Property": return new byte[] { (byte)Math.Round(Req.D2(json)) };
                case "StructProperty": return StructBytes(t.StructName, json, size);
            }
            throw new UserError("cannot edit values of type " + t.Short());
        }
        static object[] JArr(object json) { object[] a = json as object[]; if (a != null) return a; System.Collections.ArrayList al = json as System.Collections.ArrayList; if (al != null) return al.ToArray(); throw new UserError("expected an array value"); }
        static byte[] StructBytes(string sn, object json, int size)
        {
            byte[] b = new byte[size];
            switch (sn)
            {
                case "Vector": case "Rotator": case "Vector2D": case "Quat": { object[] a = JArr(json); if (a.Length * 8 != size) throw new UserError("wrong number of components"); for (int i = 0; i < a.Length; i++) Buffer.BlockCopy(BitConverter.GetBytes(Req.D2(a[i])), 0, b, i * 8, 8); return b; }
                case "LinearColor": { object[] a = JArr(json); if (a.Length != 4) throw new UserError("expected 4 components"); for (int i = 0; i < 4; i++) Buffer.BlockCopy(BitConverter.GetBytes((float)Req.D2(a[i])), 0, b, i * 4, 4); return b; }
                case "Color": { object[] a = JArr(json); if (a.Length != 4) throw new UserError("expected 4 components"); for (int i = 0; i < 4; i++) b[i] = (byte)Math.Max(0, Math.Min(255, Math.Round(Req.D2(a[i])))); return b; }
                case "DateTime": { DateTime dt = DateTime.Parse(Convert.ToString(json, CI), CI); return BitConverter.GetBytes(dt.Ticks); }
                case "Guid": return new Guid(Convert.ToString(json, CI)).ToByteArray();
            }
            throw new UserError("this structure is shown read-only");
        }
        static object ConvertScalar(TypeName t, object current, object json)
        {
            switch (t.Name)
            {
                case "IntProperty": return (int)Math.Round(Req.D2(json));
                case "UInt32Property": return (uint)Math.Round(Req.D2(json));
                case "Int64Property": return (long)Math.Round(Req.D2(json));
                case "UInt64Property": return (ulong)Math.Round(Req.D2(json));
                case "Int8Property": return (sbyte)Math.Round(Req.D2(json));
                case "Int16Property": return (short)Math.Round(Req.D2(json));
                case "UInt16Property": return (ushort)Math.Round(Req.D2(json));
                case "FloatProperty": return (float)Req.D2(json);
                case "DoubleProperty": return Req.D2(json);
                case "BoolProperty": return Convert.ToBoolean(json, CI);
                case "ByteProperty": if (current is byte) return (byte)Math.Round(Req.D2(json)); return Convert.ToString(json, CI);
                case "EnumProperty": case "StrProperty": case "NameProperty": case "ObjectProperty": return json == null ? null : Convert.ToString(json, CI);
                case "StructProperty": { RawStruct rs = current as RawStruct; if (rs == null) throw new UserError("not a simple value"); return new RawStruct(StructBytes(t.StructName, json, rs.Data.Length)); }
            }
            throw new UserError("cannot edit values of type " + t.Short());
        }

        // ---------------- generic set / array ops ----------------
        public void SetPath(string path, object json)
        {
            Target t = Resolve(path); if (t.P == null) throw new UserError("not a value");
            object v = t.P.Value;
            if (t.Index < 0)
            {
                if (v is List<Prop> || v is StructArray || v is StringArray || v is RawArray || v is MapVal || v is Opaque) throw new UserError("pick a value inside this container");
                if (v is RawStruct) { RawStruct ns = (RawStruct)ConvertScalar(t.P.Type, v, json); SetBytes(((RawStruct)v).Data, 0, ns.Data); return; }
                SetVal(t.P, ConvertScalar(t.P.Type, v, json)); return;
            }
            if (t.Part == "elem")
            {
                if (v is StringArray) { ListSet(((StringArray)v).Items, t.Index, json == null ? null : Convert.ToString(json, CI)); return; }
                if (v is RawArray) { RawArray a = (RawArray)v; int es = a.ElemSize; SetBytes(a.Data, t.Index * es, ToBytes(t.P.Type.Inner[0], json, es)); return; }
                throw new UserError("pick a value inside this element");
            }
            MapVal m = (MapVal)v;
            if (t.Part == "k" || t.Part == "v")
            {
                List<object> l = t.Part == "k" ? m.Keys : m.Values; TypeName tt = t.P.Type.Inner[t.Part == "k" ? 0 : 1]; object cv = l[t.Index];
                if (cv is List<Prop>) throw new UserError("pick a value inside this entry");
                if (cv is RawStruct) { RawStruct ns = (RawStruct)ConvertScalar(tt, cv, json); SetBytes(((RawStruct)cv).Data, 0, ns.Data); return; }
                ListSet(l, t.Index, ConvertScalar(tt, cv, json)); return;
            }
            throw new UserError("not a value");
        }

        // op: dup | remove | up | down | add (string arrays / numeric arrays, value given)
        public void ArrayOp(string path, string op, int index, object value)
        {
            Target t = Resolve(path); if (t.P == null || t.Index >= 0) throw new UserError("not an array");
            object v = t.P.Value;
            if (v is StructArray)
            {
                List<List<Prop>> l = ((StructArray)v).Items;
                if (op == "dup") { ListInsert(l, index + 1, Gvas.CloneProps(l[index])); return; }
                if (op == "remove") { ListRemove(l, index); return; }
                if (op == "up" && index > 0) { List<Prop> it = l[index]; ListRemove(l, index); ListInsert(l, index - 1, it); return; }
                if (op == "down" && index < l.Count - 1) { List<Prop> it = l[index]; ListRemove(l, index); ListInsert(l, index + 1, it); return; }
            }
            else if (v is StringArray)
            {
                List<string> l = ((StringArray)v).Items;
                if (op == "dup") { ListInsert(l, index + 1, l[index]); return; }
                if (op == "remove") { ListRemove(l, index); return; }
                if (op == "add") { ListInsert(l, l.Count, value == null ? "" : Convert.ToString(value, CI)); return; }
            }
            else if (v is RawArray)
            {
                RawArray a = (RawArray)v; TypeName et = t.P.Type.Inner[0]; int es = a.Count > 0 ? a.ElemSize : DefaultSize(et);
                if (es <= 0) throw new UserError("cannot resize this array");
                RawArray n = new RawArray();
                if (op == "remove") { n.Count = a.Count - 1; n.Data = new byte[n.Count * es]; Buffer.BlockCopy(a.Data, 0, n.Data, 0, index * es); Buffer.BlockCopy(a.Data, (index + 1) * es, n.Data, index * es, (a.Count - index - 1) * es); SetVal(t.P, n); return; }
                if (op == "dup" || op == "add")
                {
                    byte[] item = new byte[es]; if (op == "dup") Buffer.BlockCopy(a.Data, index * es, item, 0, es); else if (value != null) item = ToBytes(et, value, es);
                    int at = op == "dup" ? index + 1 : a.Count; n.Count = a.Count + 1; n.Data = new byte[n.Count * es];
                    Buffer.BlockCopy(a.Data, 0, n.Data, 0, at * es); Buffer.BlockCopy(item, 0, n.Data, at * es, es); Buffer.BlockCopy(a.Data, at * es, n.Data, (at + 1) * es, (a.Count - at) * es); SetVal(t.P, n); return;
                }
            }
            else if (v is MapVal)
            {
                MapVal m = (MapVal)v;
                if (op == "remove") { ListRemove(m.Keys, index); if (!m.IsSet) ListRemove(m.Values, index); return; }
                if (op == "dup") { ListInsert(m.Keys, index + 1, Gvas.CloneValue(m.Keys[index])); if (!m.IsSet) ListInsert(m.Values, index + 1, Gvas.CloneValue(m.Values[index])); return; }
            }
            throw new UserError("operation '" + op + "' is not available here");
        }
        static int DefaultSize(TypeName et)
        {
            switch (et.Name) { case "IntProperty": case "UInt32Property": case "FloatProperty": return 4; case "Int64Property": case "UInt64Property": case "DoubleProperty": return 8; case "ByteProperty": case "BoolProperty": case "Int8Property": return 1; }
            if (et.Name == "StructProperty") { switch (et.StructName) { case "Vector": case "Rotator": return 24; case "Vector2D": return 16; case "Color": return 4; case "Quat": return 32; case "LinearColor": return 16; } }
            return 0;
        }

        // ---------------- tree listing ----------------
        static readonly string[] LabelKeys = { "CustomName", "Name", "regionName", "nodeType", "DisplayName", "resType", "unitType", "Tag", "factorName", "CategoryName", "currentUnitRole", "squadType", "objectiveType", "bType", "Type", "ItemType", "ID" };
        static string Label(List<Prop> l)
        {
            StringBuilder sb = new StringBuilder(); int n = 0;
            foreach (string k in LabelKeys)
            {
                Prop p = Gvas.Find(l, k); if (p == null) continue; object v = p.Value; if (v == null || v is List<Prop> || v is StructArray || v is RawArray || v is MapVal || v is StringArray || v is RawStruct || v is Opaque) continue;
                string s = Gvas.Clean(Convert.ToString(v, CI)); if (s.Length == 0 || s == "None") continue; int c = s.IndexOf("::"); if (c >= 0) s = s.Substring(c + 2);
                if (n++ > 0) sb.Append(" · "); sb.Append(k == "bType" || k == "Type" || k == "ID" || k == "ItemType" ? k + " " + s : s); if (n >= 2) break;
            }
            return sb.ToString();
        }
        static string Kind(object v)
        {
            if (v is List<Prop>) return "struct"; if (v is StructArray || v is StringArray || v is RawArray) return "array"; if (v is MapVal) return "map"; if (v is Opaque) return "opaque"; return "value";
        }
        static int CountOf(object v)
        {
            if (v is List<Prop>) return ((List<Prop>)v).Count; if (v is StructArray) return ((StructArray)v).Items.Count; if (v is StringArray) return ((StringArray)v).Items.Count; if (v is RawArray) return ((RawArray)v).Count; if (v is MapVal) return ((MapVal)v).Keys.Count; return -1;
        }
        void PropItem(JW w, Prop p, string seg)
        {
            object v = p.Value; w.Obj().P("seg", seg).P("name", p.Name).P("type", p.Type.Short()).P("kind", Kind(v));
            int n = CountOf(v); if (n >= 0) w.P("n", n);
            if (v is List<Prop>) { string lb = Label((List<Prop>)v); if (lb.Length > 0) w.P("label", lb); }
            if (Kind(v) == "value") { w.P("vt", EditorType(p.Type, v)); w.Key("v"); WriteScalar(w, p.Type, v); }
            if (v is Opaque) w.P("label", ((Opaque)v).Data.Length + " bytes kept as-is");
            w.End();
        }
        void PropList(JW w, List<Prop> l)
        {
            Dictionary<string, int> seen = new Dictionary<string, int>();
            foreach (Prop p in l) { int k; seen.TryGetValue(p.Name, out k); seen[p.Name] = k + 1; PropItem(w, p, k == 0 ? p.Name : p.Name + "~" + k); }
        }
        void InnerItem(JW w, string seg, string name, TypeName tt, object v)
        {
            w.Obj().P("seg", seg).P("name", name).P("type", tt.Short());
            if (v is List<Prop>) { w.P("kind", "struct").P("n", ((List<Prop>)v).Count); string lb = Label((List<Prop>)v); if (lb.Length > 0) w.P("label", lb); }
            else { w.P("kind", "value").P("vt", EditorType(tt, v)); w.Key("v"); WriteScalar(w, tt, v); }
            w.End();
        }
        public string TreeJson(string path, int offset, int limit)
        {
            Target t = Resolve(path); JW w = new JW(); w.Obj().P("path", path ?? "");
            object v = Current(t);
            if (t.P != null && t.Index < 0) w.P("type", t.P.Type.Short());
            w.Key("items").Arr(); int total = -1;
            if (v is List<Prop>) PropList(w, (List<Prop>)v);
            else if (t.P != null && t.Index < 0)
            {
                TypeName et = t.P.Type.Inner.Count > 0 ? t.P.Type.Inner[0] : null;
                if (v is StructArray) { List<List<Prop>> l = ((StructArray)v).Items; total = l.Count; for (int i = offset; i < l.Count && i < offset + limit; i++) { w.Obj().P("seg", i.ToString()).P("name", "[" + i + "]").P("type", et.Short()).P("kind", "struct").P("n", l[i].Count); string lb = Label(l[i]); if (lb.Length > 0) w.P("label", lb); w.End(); } }
                else if (v is StringArray) { List<string> l = ((StringArray)v).Items; total = l.Count; for (int i = offset; i < l.Count && i < offset + limit; i++) { w.Obj().P("seg", i.ToString()).P("name", "[" + i + "]").P("type", et.Short()).P("kind", "value").P("vt", "str").P("v", Gvas.Clean(l[i])).End(); } }
                else if (v is RawArray) { RawArray a = (RawArray)v; total = a.Count; for (int i = offset; i < a.Count && i < offset + limit; i++) { object e = RawElem(et, a, i); w.Obj().P("seg", i.ToString()).P("name", "[" + i + "]").P("type", et.Short()).P("kind", "value").P("vt", EditorType(et, e)); w.Key("v"); WriteScalar(w, et, e); w.End(); } }
                else if (v is MapVal)
                {
                    MapVal m = (MapVal)v; total = m.Keys.Count; TypeName kt = t.P.Type.Inner[0];
                    for (int i = offset; i < m.Keys.Count && i < offset + limit; i++)
                    {
                        object k = m.Keys[i]; JW kw = new JW(); if (k is List<Prop>) kw.Val(Label((List<Prop>)k)); else WriteScalar(kw, kt, k);
                        w.Obj().P("seg", i.ToString()).P("name", "{" + i + "}").P("type", "entry").P("kind", "entry").P("n", m.IsSet ? 1 : 2).Key("key").Raw(kw.ToString()).End();
                    }
                }
            }
            else if (t.Part == "entry")
            {
                MapVal m = (MapVal)t.P.Value; InnerItem(w, "k", "key", t.P.Type.Inner[0], m.Keys[t.Index]); if (!m.IsSet) InnerItem(w, "v", "value", t.P.Type.Inner[1], m.Values[t.Index]);
            }
            w.EndArr(); if (total >= 0) w.P("total", total).P("offset", offset);
            w.End(); return w.ToString();
        }

        // ---------------- search (names and string values) ----------------
        public string SearchJson(string q, int max)
        {
            q = (q ?? "").ToLowerInvariant(); JW w = new JW(); w.Obj().Key("hits").Arr(); int n = 0;
            if (q.Length >= 2) SearchList(w, Doc.Root, "", q, ref n, max, new HashSet<string>());
            w.EndArr().P("truncated", n >= max).End(); return w.ToString();
        }
        void SearchList(JW w, List<Prop> l, string prefix, string q, ref int n, int max, HashSet<string> shapes)
        {
            Dictionary<string, int> seen = new Dictionary<string, int>();
            foreach (Prop p in l)
            {
                if (n >= max) return;
                int k; seen.TryGetValue(p.Name, out k); seen[p.Name] = k + 1; string seg = k == 0 ? p.Name : p.Name + "~" + k; string path = prefix + seg; object v = p.Value;
                bool nameHit = p.Name.ToLowerInvariant().Contains(q);
                string sv = v is string ? Gvas.Clean((string)v) : null; bool valHit = sv != null && sv.ToLowerInvariant().Contains(q);
                if (nameHit || valHit)
                {
                    // collapse repeated array elements: report one hit per (generalised path) unless the value itself matched
                    string shape = System.Text.RegularExpressions.Regex.Replace(path, "/\\d+/", "/#/");
                    if (valHit || shapes.Add(shape)) { w.Obj().P("path", path).P("name", p.Name).P("type", p.Type.Short()); if (Kind(v) == "value") { w.Key("v"); WriteScalar(w, p.Type, v); } else { int c = CountOf(v); if (c >= 0) w.P("n", c); } w.End(); n++; }
                }
                if (v is List<Prop>) SearchList(w, (List<Prop>)v, path + "/", q, ref n, max, shapes);
                else if (v is StructArray) { List<List<Prop>> items = ((StructArray)v).Items; for (int i = 0; i < items.Count && n < max; i++) SearchList(w, items[i], path + "/" + i + "/", q, ref n, max, shapes); }
                else if (v is StringArray) { List<string> items = ((StringArray)v).Items; for (int i = 0; i < items.Count && n < max; i++) { string s = Gvas.Clean(items[i]); if (s.ToLowerInvariant().Contains(q)) { w.Obj().P("path", path + "/" + i).P("name", p.Name + "[" + i + "]").P("type", "Name").P("v", s).End(); n++; } } }
                else if (v is MapVal) { MapVal m = (MapVal)v; for (int i = 0; i < m.Keys.Count && n < max; i++) { if (m.Keys[i] is List<Prop>) SearchList(w, (List<Prop>)m.Keys[i], path + "/" + i + "/k/", q, ref n, max, shapes); if (!m.IsSet && m.Values[i] is List<Prop>) SearchList(w, (List<Prop>)m.Values[i], path + "/" + i + "/v/", q, ref n, max, shapes); } }
            }
        }

        public string JournalJson()
        {
            JW w = new JW(); w.Obj().Key("done").Arr(); foreach (Txn t in Done) w.Obj().P("desc", t.Desc).P("kind", t.Kind ?? "").P("when", t.When.ToString("HH:mm:ss")).End();
            w.EndArr().Key("undone").Arr(); foreach (Txn t in Undone) w.Obj().P("desc", t.Desc).P("kind", t.Kind ?? "").End(); w.EndArr().End(); return w.ToString();
        }
    }
}
