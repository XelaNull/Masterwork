// Domesday - lossless reader/writer for Unreal Engine 5.4+ GVAS save files (tagged properties with full type names).
// Everything that is not understood is kept as opaque bytes, so parse -> serialize is byte-identical.
using System;
using System.Collections.Generic;
using System.IO;
using System.Text;

namespace Domesday
{
    public class Reader
    {
        public byte[] B; public int P;
        public Reader(byte[] b, int p) { B = b; P = p; }
        public int I32() { int v = BitConverter.ToInt32(B, P); P += 4; return v; }
        public uint U32() { uint v = BitConverter.ToUInt32(B, P); P += 4; return v; }
        public long I64() { long v = BitConverter.ToInt64(B, P); P += 8; return v; }
        public ulong U64() { ulong v = BitConverter.ToUInt64(B, P); P += 8; return v; }
        public float F32() { float v = BitConverter.ToSingle(B, P); P += 4; return v; }
        public double F64() { double v = BitConverter.ToDouble(B, P); P += 8; return v; }
        public byte U8() { return B[P++]; }
        public byte[] Bytes(int n) { if (n < 0 || P + n > B.Length) throw new InvalidDataException("bytes out of range"); byte[] r = new byte[n]; Buffer.BlockCopy(B, P, r, 0, n); P += n; return r; }
        // FString: null = length 0; ANSI when pure ASCII; UTF-16 otherwise. A UTF-16 string that is pure ASCII is tagged with U+E000 so it re-encodes the same way.
        public string FStr()
        {
            int n = I32();
            if (n == 0) return null;
            if (n > 0)
            {
                if (n > 1 << 24 || P + n > B.Length) throw new InvalidDataException("bad string length " + n + " at " + (P - 4));
                string s = Gvas.Latin1.GetString(B, P, n - 1); P += n; return s;
            }
            n = -n; if (n > 1 << 24 || P + n * 2 > B.Length) throw new InvalidDataException("bad wide string length");
            string w = Encoding.Unicode.GetString(B, P, (n - 1) * 2); P += n * 2;
            bool ascii = true; foreach (char c in w) if (c > 0x7F) { ascii = false; break; }
            return ascii ? "" + w : w;
        }
    }

    public class Writer
    {
        public MemoryStream M = new MemoryStream(1 << 20);
        byte[] t = new byte[8];
        public int Pos { get { return (int)M.Position; } }
        public void I32(int v) { M.Write(BitConverter.GetBytes(v), 0, 4); }
        public void U32(uint v) { M.Write(BitConverter.GetBytes(v), 0, 4); }
        public void I64(long v) { M.Write(BitConverter.GetBytes(v), 0, 8); }
        public void U64(ulong v) { M.Write(BitConverter.GetBytes(v), 0, 8); }
        public void F32(float v) { M.Write(BitConverter.GetBytes(v), 0, 4); }
        public void F64(double v) { M.Write(BitConverter.GetBytes(v), 0, 8); }
        public void U8(byte v) { M.WriteByte(v); }
        public void Bytes(byte[] b) { M.Write(b, 0, b.Length); }
        public void PatchI32(int at, int v) { long p = M.Position; M.Position = at; I32(v); M.Position = p; }
        public void FStr(string s)
        {
            if (s == null) { I32(0); return; }
            bool wide = false;
            if (s.Length > 0 && s[0] == '') { wide = true; s = s.Substring(1); }
            else foreach (char c in s) if (c > 0x7F) { wide = true; break; }
            if (!wide) { I32(s.Length + 1); byte[] b = Gvas.Latin1.GetBytes(s); M.Write(b, 0, b.Length); M.WriteByte(0); }
            else { I32(-(s.Length + 1)); byte[] b = Encoding.Unicode.GetBytes(s); M.Write(b, 0, b.Length); M.WriteByte(0); M.WriteByte(0); }
        }
    }

    public class TypeName
    {
        public string Name; public List<TypeName> Inner = new List<TypeName>();
        public static TypeName Read(Reader r) { TypeName t = new TypeName(); t.Name = r.FStr(); int n = r.I32(); if (n < 0 || n > 8) throw new InvalidDataException("bad type arity"); for (int i = 0; i < n; i++) t.Inner.Add(Read(r)); return t; }
        public void Write(Writer w) { w.FStr(Name); w.I32(Inner.Count); foreach (TypeName i in Inner) i.Write(w); }
        public TypeName Clone() { TypeName t = new TypeName(); t.Name = Name; foreach (TypeName i in Inner) t.Inner.Add(i.Clone()); return t; }
        // short human form: StructProperty<Vector>, ArrayProperty<IntProperty>, EnumProperty<ENodeType>
        public string Short()
        {
            string n = Name ?? "";
            if (n == "StructProperty" || n == "EnumProperty") return (n == "StructProperty" ? "Struct<" : "Enum<") + (Inner.Count > 0 ? Inner[0].Name : "?") + ">";
            if (n == "ArrayProperty" || n == "SetProperty") return (n == "ArrayProperty" ? "Array<" : "Set<") + (Inner.Count > 0 ? Inner[0].Short() : "?") + ">";
            if (n == "MapProperty") return "Map<" + (Inner.Count > 0 ? Inner[0].Short() : "?") + "," + (Inner.Count > 1 ? Inner[1].Short() : "?") + ">";
            if (n == "ByteProperty" && Inner.Count > 0) return "Byte<" + Inner[0].Name + ">";
            return n.EndsWith("Property") ? n.Substring(0, n.Length - 8) : n;
        }
        public string StructName { get { return Inner.Count > 0 ? Inner[0].Name : null; } }
    }

    public class RawStruct { public byte[] Data; public RawStruct(byte[] d) { Data = d; } public RawStruct Clone() { return new RawStruct((byte[])Data.Clone()); } }
    public class Opaque { public byte[] Data; public Opaque(byte[] d) { Data = d; } }
    public class RawArray { public int Count; public byte[] Data; public int ElemSize { get { return Count == 0 ? 0 : Data.Length / Count; } } }
    public class StructArray { public List<List<Prop>> Items = new List<List<Prop>>(); }
    public class StringArray { public List<string> Items = new List<string>(); }
    public class MapVal { public int Removed; public List<object> Keys = new List<object>(); public List<object> Values = new List<object>(); public bool IsSet; }

    public class Prop
    {
        public string Name; public TypeName Type; public byte Flags; public int ArrayIndex; public byte[] Guid; public byte[] Ext; public object Value;
        public string T { get { return Type.Name; } }
    }

    public class Document
    {
        public byte[] Header; public List<Prop> Root; public byte[] Trailer;
        public string ClassName; public string EngineBranch;
    }

    public static class Gvas
    {
        public static readonly Encoding Latin1 = Encoding.GetEncoding(28591);
        static readonly Dictionary<string, int> NativeSize = new Dictionary<string, int> {
            {"Vector",24},{"Vector2D",16},{"Vector4",32},{"Rotator",24},{"Quat",32},{"Color",4},{"LinearColor",16},{"DateTime",8},{"Timespan",8},{"Guid",16},{"IntPoint",8},{"IntVector",12},{"Vector2f",8},{"Vector3f",12} };
        static readonly Dictionary<string, int> PrimSize = new Dictionary<string, int> {
            {"IntProperty",4},{"UInt32Property",4},{"FloatProperty",4},{"Int64Property",8},{"UInt64Property",8},{"DoubleProperty",8},{"Int8Property",1},{"Int16Property",2},{"UInt16Property",2},{"BoolProperty",1} };

        public static Document Parse(byte[] b)
        {
            if (b.Length < 32 || b[0] != 'G' || b[1] != 'V' || b[2] != 'A' || b[3] != 'S') throw new InvalidDataException("not a GVAS file");
            Reader r = new Reader(b, 4);
            Document d = new Document();
            int saveVer = r.I32(); r.I32(); if (saveVer >= 3) r.I32();
            r.P += 2 + 2 + 2 + 4; d.EngineBranch = r.FStr();
            int cvFormat = r.I32(); int ncv = r.I32(); if (ncv < 0 || ncv > 4096) throw new InvalidDataException("bad custom version count");
            r.P += ncv * 20;
            d.ClassName = r.FStr();
            // some engine versions put one extra byte before the first property
            if (!LooksLikeName(b, r.P) && LooksLikeName(b, r.P + 1)) r.P += 1;
            d.Header = new byte[r.P]; Buffer.BlockCopy(b, 0, d.Header, 0, r.P);
            d.Root = ReadProps(r);
            d.Trailer = r.Bytes(b.Length - r.P);
            return d;
        }
        static bool LooksLikeName(byte[] b, int p)
        {
            if (p + 5 > b.Length) return false; int n = BitConverter.ToInt32(b, p); if (n < 2 || n > 200 || p + 4 + n > b.Length) return false;
            for (int i = 0; i < n - 1; i++) { byte c = b[p + 4 + i]; if (c < 32 || c > 126) return false; }
            return b[p + 4 + n - 1] == 0;
        }

        public static byte[] Serialize(Document d)
        {
            Writer w = new Writer(); w.Bytes(d.Header); WriteProps(w, d.Root); w.Bytes(d.Trailer); return w.M.ToArray();
        }

        public static List<Prop> ReadProps(Reader r)
        {
            List<Prop> l = new List<Prop>();
            while (true)
            {
                string name = r.FStr();
                if (name == null) throw new InvalidDataException("null property name at " + r.P);
                if (name == "None") break;
                Prop p = new Prop(); p.Name = name; p.Type = TypeName.Read(r);
                int size = r.I32(); p.Flags = r.U8();
                if ((p.Flags & 0x01) != 0) p.ArrayIndex = r.I32();
                if ((p.Flags & 0x02) != 0) p.Guid = r.Bytes(16);
                if ((p.Flags & 0x04) != 0) { byte ef = r.U8(); if ((ef & 0x02) != 0) { byte[] e = r.Bytes(5); p.Ext = new byte[6]; p.Ext[0] = ef; Buffer.BlockCopy(e, 0, p.Ext, 1, 5); } else p.Ext = new byte[] { ef }; }
                if (size < 0 || r.P + size > r.B.Length) throw new InvalidDataException("bad size for " + name + " at " + r.P);
                int start = r.P;
                try { p.Value = ReadValue(r, p, size); if (r.P != start + size) throw new InvalidDataException("size mismatch"); }
                catch (Exception) { r.P = start; p.Value = new Opaque(r.Bytes(size)); }
                l.Add(p);
            }
            return l;
        }

        static object ReadValue(Reader r, Prop p, int size)
        {
            string t = p.Type.Name; bool native = (p.Flags & 0x08) != 0;
            switch (t)
            {
                case "IntProperty": return r.I32();
                case "UInt32Property": return r.U32();
                case "Int64Property": return r.I64();
                case "UInt64Property": return r.U64();
                case "FloatProperty": return r.F32();
                case "DoubleProperty": return r.F64();
                case "Int8Property": return (sbyte)r.U8();
                case "Int16Property": { short v = BitConverter.ToInt16(r.B, r.P); r.P += 2; return v; }
                case "UInt16Property": { ushort v = BitConverter.ToUInt16(r.B, r.P); r.P += 2; return v; }
                case "BoolProperty": return (p.Flags & 0x10) != 0;
                case "ByteProperty": if (size == 1) return r.U8(); return r.FStr();
                case "EnumProperty": case "StrProperty": case "NameProperty": case "ObjectProperty": return r.FStr();
                case "StructProperty": if (native) return new RawStruct(r.Bytes(size)); return ReadProps(r);
                case "ArrayProperty": return ReadArray(r, p.Type.Inner[0], size, native);
                case "MapProperty": return ReadMap(r, p.Type.Inner[0], p.Type.Inner[1], false);
                case "SetProperty": return ReadMap(r, p.Type.Inner[0], null, true);
            }
            throw new InvalidDataException("unknown type " + t);
        }

        static object ReadArray(Reader r, TypeName el, int size, bool native)
        {
            int count = r.I32(); int body = size - 4; if (count < 0) throw new InvalidDataException("neg count");
            string et = el.Name; int ps;
            if (et == "StructProperty")
            {
                if (native) { if (count > 0 && body % count != 0) throw new InvalidDataException("uneven struct array"); RawArray ra = new RawArray(); ra.Count = count; ra.Data = r.Bytes(body); return ra; }
                StructArray sa = new StructArray(); for (int i = 0; i < count; i++) sa.Items.Add(ReadProps(r)); return sa;
            }
            if (PrimSize.TryGetValue(et, out ps)) { if (body != count * ps) throw new InvalidDataException("prim array size"); RawArray ra = new RawArray(); ra.Count = count; ra.Data = r.Bytes(body); return ra; }
            if (et == "ByteProperty" && body == count) { RawArray ra = new RawArray(); ra.Count = count; ra.Data = r.Bytes(body); return ra; }
            if (et == "StrProperty" || et == "NameProperty" || et == "EnumProperty" || et == "ObjectProperty" || et == "ByteProperty")
            { StringArray s = new StringArray(); for (int i = 0; i < count; i++) s.Items.Add(r.FStr()); return s; }
            throw new InvalidDataException("unsupported array of " + et);
        }

        static object ReadInner(Reader r, TypeName t)
        {
            switch (t.Name)
            {
                case "IntProperty": return r.I32();
                case "UInt32Property": return r.U32();
                case "Int64Property": return r.I64();
                case "UInt64Property": return r.U64();
                case "FloatProperty": return r.F32();
                case "DoubleProperty": return r.F64();
                case "BoolProperty": return r.U8() != 0;
                case "ByteProperty": if (t.Inner.Count == 0) return r.U8(); return r.FStr();
                case "EnumProperty": case "StrProperty": case "NameProperty": case "ObjectProperty": return r.FStr();
                case "StructProperty": { int ns; string sn = t.StructName; if (sn != null && NativeSize.TryGetValue(sn, out ns)) return new RawStruct(r.Bytes(ns)); return ReadProps(r); }
            }
            throw new InvalidDataException("unsupported map inner " + t.Name);
        }
        static void WriteInner(Writer w, TypeName t, object v)
        {
            if (v is List<Prop>) { WriteProps(w, (List<Prop>)v); return; }
            if (v is RawStruct) { w.Bytes(((RawStruct)v).Data); return; }
            switch (t.Name)
            {
                case "IntProperty": w.I32((int)v); return;
                case "UInt32Property": w.U32((uint)v); return;
                case "Int64Property": w.I64((long)v); return;
                case "UInt64Property": w.U64((ulong)v); return;
                case "FloatProperty": w.F32((float)v); return;
                case "DoubleProperty": w.F64((double)v); return;
                case "BoolProperty": w.U8((bool)v ? (byte)1 : (byte)0); return;
                case "ByteProperty": if (v is byte) w.U8((byte)v); else w.FStr((string)v); return;
                default: w.FStr((string)v); return;
            }
        }
        static object ReadMap(Reader r, TypeName kt, TypeName vt, bool isSet)
        {
            MapVal m = new MapVal(); m.IsSet = isSet; m.Removed = r.I32(); if (m.Removed != 0) throw new InvalidDataException("map with removed keys");
            int n = r.I32(); if (n < 0 || n > 10000000) throw new InvalidDataException("map count");
            for (int i = 0; i < n; i++) { m.Keys.Add(ReadInner(r, kt)); if (!isSet) m.Values.Add(ReadInner(r, vt)); }
            return m;
        }

        public static void WriteProps(Writer w, List<Prop> l)
        {
            foreach (Prop p in l)
            {
                w.FStr(p.Name); p.Type.Write(w);
                int sizeAt = w.Pos; w.I32(0);
                byte f = p.Flags; if (p.Type.Name == "BoolProperty" && p.Value is bool) f = (byte)((f & ~0x10) | ((bool)p.Value ? 0x10 : 0));
                w.U8(f);
                if ((f & 0x01) != 0) w.I32(p.ArrayIndex);
                if ((f & 0x02) != 0) w.Bytes(p.Guid);
                if ((f & 0x04) != 0) w.Bytes(p.Ext);
                int start = w.Pos; WriteValue(w, p); w.PatchI32(sizeAt, w.Pos - start);
            }
            w.FStr("None");
        }

        static void WriteValue(Writer w, Prop p)
        {
            object v = p.Value;
            if (v is Opaque) { w.Bytes(((Opaque)v).Data); return; }
            if (v is RawStruct) { w.Bytes(((RawStruct)v).Data); return; }
            if (v is List<Prop>) { WriteProps(w, (List<Prop>)v); return; }
            if (v is RawArray) { RawArray a = (RawArray)v; w.I32(a.Count); w.Bytes(a.Data); return; }
            if (v is StructArray) { StructArray a = (StructArray)v; w.I32(a.Items.Count); foreach (List<Prop> it in a.Items) WriteProps(w, it); return; }
            if (v is StringArray) { StringArray a = (StringArray)v; w.I32(a.Items.Count); foreach (string s in a.Items) w.FStr(s); return; }
            if (v is MapVal) { MapVal m = (MapVal)v; w.I32(m.Removed); w.I32(m.Keys.Count); for (int i = 0; i < m.Keys.Count; i++) { WriteInner(w, p.Type.Inner[0], m.Keys[i]); if (!m.IsSet) WriteInner(w, p.Type.Inner[1], m.Values[i]); } return; }
            switch (p.Type.Name)
            {
                case "IntProperty": w.I32((int)v); return;
                case "UInt32Property": w.U32((uint)v); return;
                case "Int64Property": w.I64((long)v); return;
                case "UInt64Property": w.U64((ulong)v); return;
                case "FloatProperty": w.F32((float)v); return;
                case "DoubleProperty": w.F64((double)v); return;
                case "Int8Property": w.U8((byte)(sbyte)v); return;
                case "Int16Property": w.Bytes(BitConverter.GetBytes((short)v)); return;
                case "UInt16Property": w.Bytes(BitConverter.GetBytes((ushort)v)); return;
                case "BoolProperty": return;
                case "ByteProperty": if (v is byte) w.U8((byte)v); else w.FStr((string)v); return;
                default: w.FStr((string)v); return;
            }
        }

        // ---------- deep copy (for cloning nodes, buildings...) ----------
        public static List<Prop> CloneProps(List<Prop> l) { List<Prop> r = new List<Prop>(l.Count); foreach (Prop p in l) r.Add(CloneProp(p)); return r; }
        public static Prop CloneProp(Prop p)
        {
            Prop q = new Prop(); q.Name = p.Name; q.Type = p.Type.Clone(); q.Flags = p.Flags; q.ArrayIndex = p.ArrayIndex; q.Guid = p.Guid; q.Ext = p.Ext; q.Value = CloneValue(p.Value); return q;
        }
        public static object CloneValue(object v)
        {
            if (v is List<Prop>) return CloneProps((List<Prop>)v);
            if (v is RawStruct) return ((RawStruct)v).Clone();
            if (v is Opaque) return new Opaque((byte[])((Opaque)v).Data.Clone());
            if (v is RawArray) { RawArray a = (RawArray)v, b = new RawArray(); b.Count = a.Count; b.Data = (byte[])a.Data.Clone(); return b; }
            if (v is StructArray) { StructArray a = (StructArray)v, b = new StructArray(); foreach (List<Prop> it in a.Items) b.Items.Add(CloneProps(it)); return b; }
            if (v is StringArray) { StringArray a = (StringArray)v, b = new StringArray(); b.Items.AddRange(a.Items); return b; }
            if (v is MapVal) { MapVal a = (MapVal)v, b = new MapVal(); b.IsSet = a.IsSet; b.Removed = a.Removed; foreach (object k in a.Keys) b.Keys.Add(CloneValue(k)); foreach (object x in a.Values) b.Values.Add(CloneValue(x)); return b; }
            return v; // immutable primitives and strings
        }

        // ---------- helpers ----------
        public static Prop Find(List<Prop> l, string name) { if (l == null) return null; foreach (Prop p in l) if (p.Name == name) return p; return null; }
        public static object Val(List<Prop> l, string name) { Prop p = Find(l, name); return p == null ? null : p.Value; }
        public static double[] Vec(object v) { RawStruct s = v as RawStruct; if (s == null || s.Data.Length < 24) return null; return new double[] { BitConverter.ToDouble(s.Data, 0), BitConverter.ToDouble(s.Data, 8), BitConverter.ToDouble(s.Data, 16) }; }
        public static void SetVec(object v, double x, double y, double z) { RawStruct s = (RawStruct)v; Buffer.BlockCopy(BitConverter.GetBytes(x), 0, s.Data, 0, 8); Buffer.BlockCopy(BitConverter.GetBytes(y), 0, s.Data, 8, 8); Buffer.BlockCopy(BitConverter.GetBytes(z), 0, s.Data, 16, 8); }
        public static string Clean(string s) { if (s == null) return ""; return s.Length > 0 && s[0] == '' ? s.Substring(1) : s; }
    }
}
