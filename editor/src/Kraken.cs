// Domesday - managed Kraken (Oodle) decoder and stored-block writer.
// Written only from research\kraken_format_spec.md and the test vectors in research\kraken_vectors (clean room: no other
// Kraken/Oodle decoder was consulted). Section numbers in the comments refer to that specification; the open questions
// and the decisions taken are in research\kraken_decoder_notes.md.
// Decompress reads any Kraken stream (all features of the spec); every read is bounds-checked and bad input throws
// InvalidDataException. CompressStored writes the uncompressed ("stored block") framing that Oodle and the game read.
using System;
using System.IO;

namespace Domesday
{
    public static class Kraken
    {
        public const int BlockLen = 0x40000, ChunkLen = 0x20000;
        const int MaxDepth = 12;   // nesting limit for recursive / RLE-prefix arrays (stops stack exhaustion on hostile input)

        // Feature counters (diagnostics for the test program; never reset by the decoder itself).
        internal static readonly string[] StatNames = { "stored blocks", "memset quanta", "raw quanta", "entropy-only chunks", "stored chunks", "LZ chunks raw-lit", "LZ chunks delta-lit", "scaled-offset chunks", "distances<8", "raw arrays", "tANS", "Huffman-3", "Huffman-6", "RLE", "recursive", "multi-array", "sparse tables", "Rice tables", "gamma tables", "tANS rice weights", "tANS explicit weights" };
        internal static readonly long[] Stats = new long[StatNames.Length];
        const int SStoredBlock = 0, SMemset = 1, SRawQuantum = 2, SEntropyChunk = 3, SStoredChunk = 4, SLzRaw = 5, SLzDelta = 6, SScaled = 7, SShortDist = 8,
            SRaw = 9, STans = 10, SHuff3 = 11, SHuff6 = 12, SRle = 13, SRecursive = 14, SMulti = 15, SSparse = 16, SRice = 17, SGamma = 18, STansRice = 19, STansExplicit = 20;

        static InvalidDataException Bad(string m) { return new InvalidDataException("Kraken: " + m); }

        // ---- public API ----

        /// <summary>Decodes a Kraken stream into exactly rawLength bytes; throws InvalidDataException on malformed input.</summary>
        public static byte[] Decompress(byte[] input, int rawLength)
        {
            if (input == null) throw new ArgumentNullException("input");
            if (rawLength < 0) throw Bad("negative output length " + rawLength);
            byte[] o = new byte[rawLength];
            try { new Dec(input, o).Run(); }
            catch (InvalidDataException) { throw; }
            catch (IndexOutOfRangeException) { throw Bad("malformed stream (a read fell outside the data)"); }
            catch (ArgumentException) { throw Bad("malformed stream (a copy fell outside the data)"); }
            catch (OverflowException) { throw Bad("malformed stream (arithmetic overflow)"); }
            return o;
        }

        /// <summary>A Kraken stream of stored 256 KiB blocks (spec 1.2): header CC 06 on the first block, 4C 06 on the rest.
        /// Byte-identical to OodleLZ_Compress(Kraken, level None); 2 bytes of overhead per block.</summary>
        public static byte[] CompressStored(byte[] raw)
        {
            if (raw == null) throw new ArgumentNullException("raw");
            int n = (raw.Length + BlockLen - 1) / BlockLen; byte[] o = new byte[(long)raw.Length + 2L * n]; int op = 0;
            for (int b = 0; b < n; b++)
            {
                int start = b * BlockLen, len = Math.Min(BlockLen, raw.Length - start);
                o[op++] = (byte)(b == 0 ? 0xCC : 0x4C);   // 0x0C | 0x40 stored | 0x80 restart (first block only, as Oodle does)
                o[op++] = 0x06;                            // codec 6 = Kraken, no checksums
                Buffer.BlockCopy(raw, start, o, op, len); op += len;
            }
            return o;
        }

        // ---- bit readers (spec 0) ----

        // M-forward / M-backward: most significant bit first. Past the region it reads zeros; Consumed tells the truth.
        sealed class MBits
        {
            readonly byte[] d; readonly int lo, hi; readonly bool back; int pos; ulong buf; int cnt;
            public MBits(byte[] d, int lo, int hi, bool back) { this.d = d; this.lo = lo; this.hi = hi; this.back = back; pos = back ? hi : lo; }
            void Fill()
            {
                while (cnt <= 56)
                {
                    int b;
                    if (back) { b = pos > lo ? d[pos - 1] : 0; pos--; } else { b = pos < hi ? d[pos] : 0; pos++; }
                    buf |= (ulong)b << (56 - cnt); cnt += 8;
                }
            }
            public int Bits(int n) { if (n == 0) return 0; if (cnt < n) Fill(); int v = (int)(buf >> (64 - n)); buf <<= n; cnt -= n; return v; }
            public int Peek(int n) { if (n == 0) return 0; if (cnt < n) Fill(); return (int)(buf >> (64 - n)); }
            public void Skip(int n) { if (n == 0) return; if (cnt < n) Fill(); buf <<= n; cnt -= n; }
            public long Consumed { get { long bytes = back ? (long)hi - pos : (long)pos - lo; return bytes * 8 - cnt; } }
            public long ConsumedBytes { get { return (Consumed + 7) >> 3; } }
            public bool Overrun { get { return Consumed > (long)(hi - lo) * 8; } }
            // number of 0 bits before the next 1 bit (the 1 is consumed); more than max zeros, or running off the region, is an error
            public int Unary(int max, string what)
            {
                int q = 0;
                while (true)
                {
                    if (cnt == 0) Fill();
                    if ((buf >> 63) != 0) { buf <<= 1; cnt--; return q; }
                    buf <<= 1; cnt--; q++;
                    if (q > max) throw Bad(what + ": unary count above " + max);
                    if (Overrun) throw Bad(what + ": bit stream runs past its bytes");
                }
            }
        }

        // L-forward / L-backward: least significant bit first.
        sealed class LBits
        {
            readonly byte[] d; readonly int lo, hi; readonly bool back; int pos; ulong buf; int cnt;
            public LBits(byte[] d, int lo, int hi, bool back) { this.d = d; this.lo = lo; this.hi = hi; this.back = back; pos = back ? hi : lo; }
            void Fill()
            {
                while (cnt <= 56)
                {
                    int b;
                    if (back) { b = pos > lo ? d[pos - 1] : 0; pos--; } else { b = pos < hi ? d[pos] : 0; pos++; }
                    buf |= (ulong)b << cnt; cnt += 8;
                }
            }
            public int Bits(int n) { if (cnt < n) Fill(); int v = (int)(buf & ((1UL << n) - 1)); buf >>= n; cnt -= n; return v; }
            // Huffman symbol through an 11-bit table indexed by the stream bits (first stream bit in bit 0); entry = len << 8 | sym
            public int Sym(int[] lut) { if (cnt < 11) Fill(); int e = lut[(int)(buf & 0x7FF)]; int n = e >> 8; buf >>= n; cnt -= n; return e & 0xFF; }
            public long Consumed { get { long bytes = back ? (long)hi - pos : (long)pos - lo; return bytes * 8 - cnt; } }
            public long ConsumedBytes { get { return (Consumed + 7) >> 3; } }
        }

        static int BE24(byte[] s, int p) { return s[p] << 16 | s[p + 1] << 8 | s[p + 2]; }
        static int LE16(byte[] s, int p) { return s[p] | s[p + 1] << 8; }
        static int LE24(byte[] s, int p) { return s[p] | s[p + 1] << 8 | s[p + 2] << 16; }
        static int ZZ(int u) { return (u & 1) == 0 ? u >> 1 : -((u + 1) >> 1); }
        static int BitLen(int x) { int n = 0; while (x > 0) { n++; x >>= 1; } return n; }
        static readonly int[] Rev11 = MakeRev11();
        static int[] MakeRev11() { int[] r = new int[2048]; for (int i = 0; i < 2048; i++) { int v = 0; for (int b = 0; b < 11; b++) if ((i >> b & 1) != 0) v |= 1 << (10 - b); r[i] = v; } return r; }

        // ---- the decoder ----

        sealed class Dec
        {
            readonly byte[] s, o;
            readonly byte[] lit = new byte[ChunkLen], cmd = new byte[ChunkLen], offc = new byte[ChunkLen], low = new byte[ChunkLen], lenb = new byte[ChunkLen / 4];
            readonly int[] dist = new int[ChunkLen], lens = new int[ChunkLen / 4], longs = new int[512];
            public Dec(byte[] s, byte[] o) { this.s = s; this.o = o; }

            // 1. blocks
            public void Run()
            {
                int p = 0, op = 0, n = o.Length, L = s.Length;
                while (op < n)
                {
                    if (L - p < 2) throw Bad("stream ends at byte " + p + " before the block header for output " + op + " of " + n);
                    int b0 = s[p], b1 = s[p + 1];
                    if ((b0 & 0x0F) != 0x0C || (b0 & 0x30) != 0) throw Bad("bad block header 0x" + b0.ToString("X2") + " at byte " + p);
                    if ((b1 & 0x7F) != 6) throw Bad("block at byte " + p + " uses codec " + (b1 & 0x7F) + ", not Kraken (6)");
                    bool stored = (b0 & 0x40) != 0, crc = (b1 & 0x80) != 0; int bp = p; p += 2;
                    int outLen = Math.Min(BlockLen, n - op);
                    if (stored)
                    {
                        if (L - p < outLen) throw Bad("stored block at byte " + bp + " is truncated");
                        Buffer.BlockCopy(s, p, o, op, outLen); p += outLen; op += outLen; Stats[SStoredBlock]++; continue;
                    }
                    if (L - p < 3) throw Bad("stream ends inside the quantum header at byte " + p);
                    int h = BE24(s, p);
                    if ((h & 0x3FFFF) == 0x3FFFF)
                    {
                        if ((h >> 18) != 1) throw Bad("bad special quantum header at byte " + p);
                        if (L - p < 4) throw Bad("memset quantum at byte " + p + " is truncated");
                        byte v = s[p + 3]; for (int i = 0; i < outLen; i++) o[op + i] = v;
                        p += 4; op += outLen; Stats[SMemset]++; continue;
                    }
                    int comp = (h & 0x3FFFF) + 1; p += 3;
                    if (crc) { if (L - p < 3) throw Bad("stream ends inside a quantum checksum at byte " + p); p += 3; }   // checksum not verified (spec 11.4)
                    if (comp > L - p) throw Bad("quantum at byte " + bp + " claims " + comp + " bytes, only " + (L - p) + " remain");
                    if (comp > outLen) throw Bad("quantum at byte " + bp + " is larger (" + comp + ") than its output (" + outLen + ")");
                    if (comp == outLen) { Buffer.BlockCopy(s, p, o, op, outLen); Stats[SRawQuantum]++; }
                    else Quantum(p, p + comp, op, outLen);
                    p += comp; op += outLen;
                }
                if (p != L) throw Bad((L - p) + " bytes left after the last block (the output length may be wrong)");
            }

            // 2. a quantum = chunks of 128 KiB
            void Quantum(int p, int end, int op, int outLen)
            {
                int stop = op + outLen;
                for (int cp = op; cp < stop; )
                {
                    int clen = Math.Min(ChunkLen, stop - cp);
                    if (end - p < 4) throw Bad("quantum ends early, before the chunk for output " + cp);
                    int c = BE24(s, p);
                    if ((c & 0x800000) == 0)
                    {
                        int got; p = Array(s, p, end, o, cp, clen, out got, 0);
                        if (got != clen) throw Bad("entropy-only chunk at output " + cp + " decodes to " + got + " bytes, expected " + clen);
                        Stats[SEntropyChunk]++;
                    }
                    else
                    {
                        int mode = (c >> 19) & 0xF; if (mode > 1) throw Bad("unknown literal mode " + mode + " in the chunk at output " + cp);
                        int comp = c & 0x7FFFF; p += 3;
                        if (comp > end - p) throw Bad("chunk at output " + cp + " claims " + comp + " bytes, only " + (end - p) + " remain");
                        if (comp < clen) { Lz(p, p + comp, cp, clen, mode); Stats[mode == 1 ? SLzRaw : SLzDelta]++; }
                        else if (comp == clen && mode == 0) { Buffer.BlockCopy(s, p, o, cp, clen); Stats[SStoredChunk]++; }
                        else throw Bad("chunk at output " + cp + " has a bad size " + comp + " for " + clen + " bytes");
                        p += comp;
                    }
                    cp += clen;
                }
                if (p != end) throw Bad("quantum has " + (end - p) + " unused bytes");
            }

            // 3. entropy array header. Returns the position after the array; got = decoded length (written at dst[off..]).
            struct Hdr { public int Method, HdrLen, PayLen, DecLen; }
            static Hdr Header(byte[] src, int p, int end)
            {
                Hdr h = new Hdr();
                if (end - p < 2) throw Bad("array header past the end of its container");
                int b0 = src[p]; h.Method = (b0 >> 4) & 7;
                if (h.Method == 0)
                {
                    if (b0 >= 0x80) { h.HdrLen = 2; h.PayLen = h.DecLen = ((b0 & 0x0F) << 8) | src[p + 1]; }
                    else
                    {
                        if (end - p < 3) throw Bad("raw array header past the end of its container");
                        int v = BE24(src, p); if ((v >> 18) != 0) throw Bad("bad raw array header");
                        h.HdrLen = 3; h.PayLen = h.DecLen = v;
                    }
                }
                else
                {
                    if (h.Method >= 6) throw Bad("unknown array method " + h.Method);
                    if (b0 >= 0x80)
                    {
                        if (end - p < 3) throw Bad("array header past the end of its container");
                        int v = BE24(src, p); h.HdrLen = 3; h.PayLen = v & 0x3FF; h.DecLen = h.PayLen + ((v >> 10) & 0x3FF) + 1;
                    }
                    else
                    {
                        if (end - p < 5) throw Bad("array header past the end of its container");
                        long w = (long)src[p] << 32 | (long)src[p + 1] << 24 | (long)src[p + 2] << 16 | (long)src[p + 3] << 8 | src[p + 4];
                        h.HdrLen = 5; h.PayLen = (int)(w & 0x3FFFF); h.DecLen = (int)((w >> 18) & 0x3FFFF) + 1;
                        if (h.PayLen >= h.DecLen) throw Bad("coded array is not smaller than its output");
                    }
                }
                if (h.PayLen > end - p - h.HdrLen) throw Bad("array payload (" + h.PayLen + " bytes) runs past its container");
                return h;
            }

            int Array(byte[] src, int p, int end, byte[] dst, int off, int cap, out int got, int depth)
            {
                if (depth > MaxDepth) throw Bad("arrays nested too deeply");
                Hdr h = Header(src, p, end);
                if (h.DecLen > cap) throw Bad("array decodes to " + h.DecLen + " bytes, more than the " + cap + " allowed here");
                int a = p + h.HdrLen, b = a + h.PayLen;                switch (h.Method)
                {
                    case 0: Buffer.BlockCopy(src, a, dst, off, h.DecLen); Stats[SRaw]++; break;
                    case 1: Tans(src, a, b, dst, off, h.DecLen); break;
                    case 2: Huff(src, a, b, dst, off, h.DecLen, false); break;
                    case 3: Rle(src, a, b, dst, off, h.DecLen, depth); break;
                    case 4: Huff(src, a, b, dst, off, h.DecLen, true); break;
                    case 5: Recursive(src, a, b, dst, off, h.DecLen, depth); break;
                }
                got = h.DecLen; return b;
            }

            // 4. Huffman
            void Huff(byte[] src, int a, int b, byte[] dst, int off, int n, bool six)
            {
                MBits m = new MBits(src, a, b, false);
                int[] lut = HuffTable(m);
                int S = a + (int)m.ConsumedBytes, T = b;
                if (!six)
                {
                    Stats[SHuff3]++;
                    if (T - S < 3) throw Bad("Huffman array too short for its streams");
                    int split = LE16(src, S); if (split > T - S - 2) throw Bad("Huffman stream split past the array end");
                    Streams3(src, S + 2, T, split, dst, off, n, lut);
                }
                else
                {
                    Stats[SHuff6]++;
                    if (T - S < 6) throw Bad("split Huffman array too short for its streams");
                    int half = LE24(src, S), P = S + 3; if (half > T - P) throw Bad("split Huffman half past the array end");
                    int mid = P + half;
                    if (mid - P < 2) throw Bad("split Huffman first half too short");
                    int splitL = LE16(src, P);
                    if (mid - (P + 2) < splitL + 2 || T - mid < 3) throw Bad("split Huffman stream sizes are inconsistent");
                    int n1 = (n + 1) / 2;
                    Streams3(src, P + 2, mid, splitL, dst, off, n1, lut);
                    int splitR = LE16(src, mid);
                    if (T - (mid + 2) < splitR + 2) throw Bad("split Huffman second-half stream sizes are inconsistent");
                    Streams3(src, mid + 2, T, splitR, dst, off + n1, n - n1, lut);
                }
            }

            static void Streams3(byte[] src, int lo, int hi, int split, byte[] dst, int off, int n, int[] lut)
            {
                int mid = lo + split;
                LBits A = new LBits(src, lo, mid, false), C = new LBits(src, mid, hi, false), B = new LBits(src, mid, hi, true);
                int q = off, e = off + n;
                while (q < e)
                {
                    dst[q++] = (byte)A.Sym(lut); if (q == e) break;
                    dst[q++] = (byte)B.Sym(lut); if (q == e) break;
                    dst[q++] = (byte)C.Sym(lut);
                }
                if (A.ConsumedBytes != split || C.ConsumedBytes + B.ConsumedBytes != hi - mid) throw Bad("Huffman streams do not end where they should (corrupt data)");
            }

            static int[] HuffTable(MBits m)
            {
                int[] syms = new int[256], lens = new int[256]; int count;
                if (m.Bits(1) == 0)
                {
                    if (m.Bits(1) == 1) { count = GammaTable(m, syms, lens); Stats[SGamma]++; }
                    else { count = SparseTable(m, syms, lens); Stats[SSparse]++; }
                }
                else
                {
                    if (m.Bits(1) == 1) throw Bad("unknown Huffman table form");
                    count = RiceTable(m, syms, lens); Stats[SRice]++;
                }
                if (m.Overrun) throw Bad("Huffman table runs past its array");
                return BuildLut(syms, lens, count);
            }

            // 4.2.1
            static int SparseTable(MBits m, int[] syms, int[] lens)
            {
                int c = m.Bits(8); if (c == 0) throw Bad("empty Huffman table");
                if (c == 1) throw Bad("single-symbol Huffman table (not supported, see the decoder notes)");
                int lb = m.Bits(3); if (lb > 4) throw Bad("bad Huffman length width");
                bool[] seen = new bool[256];
                for (int i = 0; i < c; i++)
                {
                    int sy = m.Bits(8); if (seen[sy]) throw Bad("Huffman table lists a symbol twice"); seen[sy] = true;
                    int ln = m.Bits(lb) + 1; if (ln > 11) throw Bad("Huffman code length above 11");
                    syms[i] = sy; lens[i] = ln;
                }
                return c;
            }

            // 4.2.2
            static int GammaTable(MBits m, int[] syms, int[] lens)
            {
                int K = m.Bits(2), limit = 20 >> K, avg = 32, sym = 0, used = 0, c = 0;
                bool usedRun = m.Bits(1) == 1;
                while (true)
                {
                    if (!usedRun) { sym += GammaRun(m); if (sym >= 256) break; }
                    usedRun = false;
                    int n = GammaRun(m); if (sym + n > 256) throw Bad("gamma Huffman table runs past symbol 255");
                    used += n;
                    for (int j = 0; j < n; j++)
                    {
                        int q = m.Unary(limit, "gamma Huffman table"), u = (q << K) + m.Bits(K);
                        int ln = ZZ(u) + ((avg + 2) >> 2); if (ln < 1 || ln > 11) throw Bad("Huffman code length out of range");
                        avg = ln + ((3 * avg + 2) >> 2);
                        syms[c] = sym; lens[c] = ln; c++; sym++;
                    }
                    if (sym == 256) break;
                }
                if (sym != 256 || used < 2) throw Bad("bad gamma Huffman table");
                return c;
            }
            static int GammaRun(MBits m) { int q = m.Unary(7, "gamma Huffman table"); return (1 << (q + 1)) - 1 + m.Bits(q + 1); }

            // 4.2.3
            static int RiceTable(MBits m, int[] syms, int[] lens)
            {
                int K = m.Bits(2), count = m.Bits(8) + 1, extra = TruncBin(m, count);
                int[] U = new int[count + extra];
                for (int i = 0; i < U.Length; i++) U[i] = m.Unary(int.MaxValue, "Huffman table");
                for (int i = 0; i < count; i++) U[i] = (U[i] << K) + m.Bits(K);
                int R = 30;
                for (int i = 0; i < count; i++)
                {
                    int d = ZZ(U[i]); long ln = (long)d + (R >> 2) + 1; R += d;
                    if (ln < 1 || ln > 11) throw Bad("Huffman code length out of range");
                    lens[i] = (int)ln;
                }
                int[] set = RangeSymbols(m, count, extra, U, count);
                for (int i = 0; i < count; i++) syms[i] = set[i];
                return count;
            }

            // 4.4.1
            static int TruncBin(MBits m, int count)
            {
                if (count == 256) return 0;
                int X = 2 * Math.Min(257 - count, count), B = BitLen(X - 1), Z = (1 << B) - X;
                int t = m.Peek(B - 1); if (t < Z) { m.Skip(B - 1); return t; }
                return m.Bits(B) - Z;
            }

            // 4.4.3 the symbols of the range list, in walk order
            static int[] RangeSymbols(MBits m, int count, int extra, int[] E, int ei)
            {
                int[] res = new int[count]; int k = 0, cursor = 0, used = 0;
                if ((extra & 1) != 0) { int v = E[ei++]; if (v >= 8) throw Bad("bad symbol-range gap"); cursor = m.Bits(v + 1) + (1 << (v + 1)) - 1; }
                for (int r = 0; r < extra / 2; r++)
                {
                    int v1 = E[ei++]; if (v1 >= 9) throw Bad("bad symbol-range length");
                    int ln = m.Bits(v1) + (1 << v1);
                    int v2 = E[ei++]; if (v2 >= 8) throw Bad("bad symbol-range gap");
                    int gap = m.Bits(v2 + 1) + (1 << (v2 + 1)) - 1;
                    if (cursor + ln > 256 || used + ln > count) throw Bad("symbol ranges run past the alphabet");
                    for (int j = 0; j < ln; j++) res[k++] = cursor + j;
                    used += ln; cursor += ln + gap;
                }
                if (cursor >= 256 || used >= count || cursor + (count - used) > 256) throw Bad("symbol ranges do not fit the alphabet");
                for (int j = 0; j < count - used; j++) res[k++] = cursor + j;
                return res;
            }

            // 4.3 canonical code -> 2048-entry table indexed by the next 11 stream bits (first bit in bit 0)
            static int[] BuildLut(int[] syms, int[] lens, int count)
            {
                if (count < 2) throw Bad("Huffman table with fewer than two symbols");
                int kraft = 0; int[] perLen = new int[12];
                for (int i = 0; i < count; i++) { int l = lens[i]; if (l < 1 || l > 11) throw Bad("Huffman code length out of range"); perLen[l]++; kraft += 1 << (11 - l); }
                if (kraft != 2048) throw Bad("Huffman code lengths do not form a complete code");
                int[] lut = new int[2048]; int idx = 0;
                for (int l = 1; l <= 11; l++)
                {
                    if (perLen[l] == 0) continue;
                    int span = 1 << (11 - l);
                    for (int i = 0; i < count; i++)
                    {
                        if (lens[i] != l) continue;
                        int e = l << 8 | syms[i];
                        for (int k = 0; k < span; k++) lut[Rev11[idx + k]] = e;
                        idx += span;
                    }
                }
                return lut;
            }

            // 5. tANS
            void Tans(byte[] src, int a, int b, byte[] dst, int off, int n)
            {
                Stats[STans]++;
                if (b - a < 8 || n < 5) throw Bad("tANS array too small");
                MBits m = new MBits(src, a, b, false);
                if (m.Bits(1) != 0) throw Bad("tANS reserved bit set");
                int lb = m.Bits(2) + 8, L = 1 << lb;
                int[] W = new int[256];
                if (m.Bits(1) == 1)
                {
                    Stats[STansRice]++;
                    int Q = m.Bits(3), count = m.Bits(8) + 1; if (count < 2) throw Bad("tANS table with one symbol");
                    int extra = TruncBin(m, count);
                    int[] U = new int[count + extra];
                    for (int i = 0; i < U.Length; i++) U[i] = m.Unary(int.MaxValue, "tANS table");
                    int[] set = RangeSymbols(m, count, extra, U, count);
                    int avg = 6, sum = 0;
                    for (int i = 0; i < count; i++)
                    {
                        int nb = Q + U[i]; if (nb > 15) throw Bad("tANS weight too wide");
                        int v = m.Bits(nb) + (1 << nb) - (1 << Q);
                        int av = avg >> 2, lim = 2 * av, w = v <= lim ? av + ZZ(v) : v;
                        if (w + 1 < 1) throw Bad("tANS weight below 1");
                        W[set[i]] = w + 1; avg += Math.Min(lim, w) - av; sum += w + 1;
                        if (sum > L) throw Bad("tANS weights exceed the state count");
                    }
                    if (sum != L) throw Bad("tANS weights do not sum to the state count");
                }
                else
                {
                    Stats[STansExplicit]++;
                    int count = m.Bits(3) + 1, db = m.Bits(BitLen(lb)); if (db < 1 || db > lb) throw Bad("bad tANS weight width");
                    int wt = 0, sum = 0;
                    for (int i = 0; i < count; i++)
                    {
                        int sy = m.Bits(8); if (W[sy] != 0) throw Bad("tANS table lists a symbol twice");
                        wt += m.Bits(db); if (wt <= 0) throw Bad("tANS weight of zero");
                        W[sy] = wt; sum += wt; if (sum > L) throw Bad("tANS weights exceed the state count");
                    }
                    int last = m.Bits(8); if (W[last] != 0) throw Bad("tANS table lists a symbol twice");
                    int lw = L - sum; if (lw < wt || lw <= 1) throw Bad("bad last tANS weight");
                    W[last] = lw;
                }
                if (m.Overrun) throw Bad("tANS header runs past its array");

                // 5.3 decoding table
                int ones = 0; for (int i = 0; i < 256; i++) if (W[i] == 1) ones++;
                int F = L - ones;
                int[] tSym = new int[L], tNb = new int[L], tBase = new int[L], fill = new int[4], lim4 = new int[4];
                int at = 0; for (int j = 0; j < 4; j++) { fill[j] = at; at += F / 4 + (j < F % 4 ? 1 : 0); lim4[j] = at; }
                int k = F; for (int sy = 0; sy < 256; sy++) if (W[sy] == 1) { tSym[k] = sy; tNb[k] = lb; tBase[k] = 0; k++; }
                int before = 0;
                for (int sy = 0; sy < 256; sy++)
                {
                    int w = W[sy]; if (w < 2) continue;
                    int x = w;
                    for (int j = 0; j < 4; j++)
                    {
                        int r = ((j - before) % 4 + 4) % 4, cj = r < w ? (w - 1 - r) / 4 + 1 : 0;
                        for (int c = 0; c < cj; c++)
                        {
                            int idx = fill[j]++; if (idx >= lim4[j]) throw Bad("tANS table overflow");
                            int nb = lb - (BitLen(x) - 1);
                            tSym[idx] = sy; tNb[idx] = nb; tBase[idx] = (x << nb) - L; x++;
                        }
                    }
                    before += w;
                }

                // 5.4 streams
                int S = a + (int)m.ConsumedBytes, T = b;
                if (S >= T) throw Bad("tANS array has no stream bytes");
                LBits Fs = new LBits(src, S, T, false), Bs = new LBits(src, S, T, true);
                int[] st = new int[5];
                st[0] = Fs.Bits(lb); st[1] = Bs.Bits(lb); st[2] = Fs.Bits(lb); st[3] = Bs.Bits(lb); st[4] = Fs.Bits(lb);
                int q = off, e = off + n - 5;
                while (q < e)
                {
                    for (int i = 0; i < 5 && q < e; i++) { int x = st[i]; dst[q++] = (byte)tSym[x]; st[i] = tBase[x] + Fs.Bits(tNb[x]); }
                    for (int i = 0; i < 5 && q < e; i++) { int x = st[i]; dst[q++] = (byte)tSym[x]; st[i] = tBase[x] + Bs.Bits(tNb[x]); }
                }
                for (int i = 0; i < 5; i++) { if (st[i] > 255) throw Bad("tANS final state above 255"); dst[q++] = (byte)st[i]; }
                if (Fs.ConsumedBytes + Bs.ConsumedBytes != T - S) throw Bad("tANS streams do not end where they should (corrupt data)");
            }

            // 7.1 RLE
            void Rle(byte[] src, int a, int b, byte[] dst, int off, int n, int depth)
            {
                Stats[SRle]++;
                if (b - a == 1) { byte v = src[a]; for (int i = 0; i < n; i++) dst[off + i] = v; return; }
                byte[] buf; int front, back;
                if (src[a] == 0) { buf = src; front = a + 1; back = b; }
                else
                {
                    Hdr h = Header(src, a, b);
                    int tail = b - (a + h.HdrLen + h.PayLen);
                    buf = new byte[h.DecLen + tail];
                    int got; int p = Array(src, a, b, buf, 0, h.DecLen, out got, depth + 1);
                    Buffer.BlockCopy(src, p, buf, got, tail); front = 0; back = got + tail;
                }
                int q = off, e = off + n, fillv = 0;
                while (front < back)
                {
                    int c = buf[back - 1], data, fills;
                    if (c == 0 || c >= 0x30) { back--; data = 15 - (c & 15); fills = c >> 4; }
                    else if (c == 1) { back--; if (front >= back) throw Bad("RLE command buffer exhausted"); fillv = buf[front++]; continue; }
                    else
                    {
                        if (back - 2 < front) throw Bad("RLE command buffer exhausted");
                        int v = buf[back - 2] | c << 8; back -= 2;
                        if (c >= 0x10) { int t = v - 0x1000; data = t & 63; fills = t >> 6; }
                        else if (c >= 9) { data = 0; fills = (v - 0x8FF) * 128; }
                        else { data = (v - 0x1FF) * 64; fills = 0; }
                    }
                    if (data > back - front || data > e - q) throw Bad("RLE copy runs past its data");
                    Buffer.BlockCopy(buf, front, dst, q, data); front += data; q += data;
                    if (fills > e - q) throw Bad("RLE fill runs past the output");
                    for (int i = 0; i < fills; i++) dst[q++] = (byte)fillv;
                }
                if (front != back || q != e) throw Bad("RLE array does not produce its declared length");
            }

            // 7.2 recursive arrays
            void Recursive(byte[] src, int a, int b, byte[] dst, int off, int n, int depth)
            {
                if (b - a < 6) throw Bad("recursive array too short");
                int g = src[a];
                if ((g & 0x80) == 0)
                {
                    Stats[SRecursive]++;
                    int parts = g & 0x7F; if (parts < 2) throw Bad("recursive array with fewer than two parts");
                    int p = a + 1, q = off, e = off + n;
                    for (int i = 0; i < parts; i++) { int got; p = Array(src, p, b, dst, q, e - q, out got, depth + 1); q += got; }
                    if (p != b || q != e) throw Bad("recursive array parts do not fill it exactly");
                    return;
                }
                Multi(src, a, b, dst, off, n, depth);
            }

            void Multi(byte[] src, int a, int b, byte[] dst, int off, int n, int depth)
            {
                Stats[SMulti]++;
                int nsrc = src[a] & 0x3F, p = a + 1;
                if (nsrc == 0)
                {
                    int got; p = Array(src, p, b, dst, off, n, out got, depth + 1);
                    if (got != n || p != b) throw Bad("multi-array with one part does not fill it exactly");
                    return;
                }
                byte[][] parts = new byte[nsrc][]; int[] plen = new int[nsrc], ppos = new int[nsrc]; int total = 0;
                for (int i = 0; i < nsrc; i++)
                {
                    Hdr h = Header(src, p, b); if (h.DecLen > n - total) throw Bad("multi-array sources exceed its length");
                    parts[i] = new byte[h.DecLen]; int got; p = Array(src, p, b, parts[i], 0, h.DecLen, out got, depth + 1); plen[i] = got; total += got;
                }
                if (total != n) throw Bad("multi-array sources do not add up to its length");
                if (b - p < 2) throw Bad("multi-array truncated");
                int Q = LE16(src, p); p += 2; bool packed = (Q & 0x8000) != 0;
                Hdr hi = Header(src, p, b); if (hi.DecLen > n + 1) throw Bad("multi-array index too long");
                int nIdx; byte[] ia = new byte[hi.DecLen]; p = Array(src, p, b, ia, 0, hi.DecLen, out nIdx, depth + 1);
                int[] sIdx = new int[nIdx], logs; int nLen;
                if (packed) { nLen = nIdx; logs = new int[nLen]; for (int i = 0; i < nIdx; i++) { sIdx[i] = ia[i] & 15; logs[i] = ia[i] >> 4; } }
                else
                {
                    for (int i = 0; i < nIdx; i++) sIdx[i] = ia[i];
                    nLen = nIdx - 1; if (nLen < 1) throw Bad("multi-array without lengths");
                    byte[] la = new byte[nLen]; int got; p = Array(src, p, b, la, 0, nLen, out got, depth + 1);
                    if (got != nLen) throw Bad("multi-array length-width array has the wrong size");
                    logs = new int[nLen]; for (int i = 0; i < nLen; i++) { if (la[i] > 16) throw Bad("multi-array length width above 16"); logs[i] = la[i]; }
                }
                if (nLen < 1) throw Bad("multi-array without lengths");
                int lbytes = Q & 0x3FFF; if (lbytes > b - p) throw Bad("multi-array length bits run past it");
                MBits fw = new MBits(src, p, p + lbytes, false), bw = new MBits(src, p, p + lbytes, true);
                int[] lens2 = new int[nLen];
                for (int i = 0; i < nLen; i++) { MBits m = (i & 1) == 0 ? fw : bw; lens2[i] = (1 << logs[i]) + m.Bits(logs[i]); }
                if (fw.ConsumedBytes + bw.ConsumedBytes > lbytes) throw Bad("multi-array length bits overrun");
                p += lbytes; if (p != b) throw Bad("multi-array has unused bytes");
                if (sIdx[nIdx - 1] != 0) throw Bad("multi-array index does not end with 0");
                int li = 0, q = off, e = off + n;
                for (int i = 0; i < nIdx; i++)
                {
                    int sv = sIdx[i];
                    if (sv == 0) { if (i != nIdx - 1) throw Bad("multi-array index ends early"); if (packed) li++; break; }
                    if (sv > nsrc) throw Bad("multi-array index names a missing source");
                    if (li >= nLen) throw Bad("multi-array runs out of lengths");
                    int ln = lens2[li++], si = sv - 1;
                    if (ln > plen[si] - ppos[si] || ln > e - q) throw Bad("multi-array copy runs past its source or output");
                    Buffer.BlockCopy(parts[si], ppos[si], dst, q, ln); ppos[si] += ln; q += ln;
                }
                if (li != nLen || q != e) throw Bad("multi-array lengths do not match");
                for (int i = 0; i < nsrc; i++) if (ppos[i] != plen[i]) throw Bad("multi-array source not used up");
            }

            // 6. LZ chunk
            void Lz(int p, int end, int cpos, int clen, int mode)
            {
                if (end - p < 13) throw Bad("LZ chunk at output " + cpos + " is too short");
                int dpos = cpos, dEnd = cpos + clen;
                if (cpos == 0) { if (clen < 8) throw Bad("first chunk too short"); Buffer.BlockCopy(s, p, o, 0, 8); p += 8; dpos = 8; }
                if ((s[p] & 0x80) != 0) throw Bad("LZ chunk at output " + cpos + " has an 'excess' flag byte (not supported, see the decoder notes)");
                int nLit, nCmd, nOff, nLow = 0, nLenB;
                p = Array(s, p, end, lit, 0, clen, out nLit, 0);
                p = Array(s, p, end, cmd, 0, clen, out nCmd, 0);
                if (end - p < 3) throw Bad("LZ chunk at output " + cpos + " ends before its offsets");
                int scale = 0;
                if ((s[p] & 0x80) != 0) { scale = s[p] - 127; p++; Stats[SScaled]++; }
                p = Array(s, p, end, offc, 0, nCmd, out nOff, 0);
                if (scale > 1) { p = Array(s, p, end, low, 0, nCmd, out nLow, 0); if (nLow != nOff) throw Bad("offset low-part array has the wrong size"); }
                p = Array(s, p, end, lenb, 0, clen / 4, out nLenB, 0);

                // 6.2 bit section
                MBits A = new MBits(s, p, end, false), K = new MBits(s, p, end, true);
                int qz = K.Unary(18, "long-length count"); int nLong = ((1 << qz) | K.Bits(qz)) - 1;
                if (nLong > 512) throw Bad("too many long lengths");
                for (int i = 0; i < nOff; i++)
                {
                    MBits m = (i & 1) == 0 ? A : K; int v = offc[i]; long d;
                    if (scale == 0)
                    {
                        if (v < 0xF0) { int nb = (v >> 4) + 4; d = (((1L << nb) + m.Bits(nb)) << 4) + (v & 15) - 248; }
                        // far: the spec says 0x7F0000 here; the game saves need 0x7EFF00 (256 less), see the decoder notes
                        else { int nb = v - 0xF0 + 4; long y = m.Bits(nb); long z = m.Bits(12); d = 0x7EFF00L + (((1L << nb) + y) << 12) + z; }
                    }
                    else
                    {
                        int kb = v >> 3; if (kb > 26) throw Bad("scaled offset code too large");
                        long raw = ((8L + (v & 7)) << kb) + m.Bits(kb) - 8;
                        d = scale == 1 ? raw : scale * raw + low[i];
                    }
                    dist[i] = d > int.MaxValue ? int.MaxValue : (int)d;
                }
                for (int i = 0; i < nLong; i++)
                {
                    MBits m = (i & 1) == 0 ? A : K;
                    int q = m.Unary(12, "long length"); longs[i] = ((1 << (q + 6)) | m.Bits(q + 6)) - 64;
                }
                if (A.ConsumedBytes + K.ConsumedBytes != end - p) throw Bad("LZ bit streams of the chunk at output " + cpos + " do not meet (corrupt data)");
                int li2 = 0;
                for (int i = 0; i < nLenB; i++)
                {
                    int e = lenb[i];
                    if (e < 255) lens[i] = e + 3;
                    else { if (li2 >= nLong) throw Bad("LZ chunk runs out of long lengths"); lens[i] = 258 + longs[li2++]; }
                }
                if (li2 != nLong) throw Bad("LZ chunk has unused long lengths");

                // 6.3 commands
                int r0 = 8, r1 = 8, r2 = 8, last = 8, lp = 0, oi = 0, vi = 0;
                byte[] O = o;
                for (int ci = 0; ci < nCmd; ci++)
                {
                    int f = cmd[ci], lc = f & 3, mc = (f >> 2) & 15, sel = f >> 6;
                    int ll;
                    if (lc < 3) ll = lc; else { if (vi >= nLenB) throw Bad("LZ chunk runs out of lengths"); ll = lens[vi++]; }
                    if (ll > nLit - lp || ll > dEnd - dpos) throw Bad("literal run past the literals or the chunk at output " + dpos);
                    if (mode == 1) { Buffer.BlockCopy(lit, lp, O, dpos, ll); dpos += ll; lp += ll; }
                    else { if (dpos - last < 0) throw Bad("delta literal before the start"); for (int i = 0; i < ll; i++) { O[dpos] = (byte)(lit[lp++] + O[dpos - last]); dpos++; } }
                    int D;
                    if (sel == 0) D = r0;
                    else if (sel == 1) { D = r1; r1 = r0; r0 = D; }
                    else if (sel == 2) { D = r2; r2 = r1; r1 = r0; r0 = D; }
                    else { if (oi >= nOff) throw Bad("LZ chunk runs out of offsets"); D = dist[oi++]; r2 = r1; r1 = r0; r0 = D; }
                    last = D;
                    if (D < 1 || D > dpos) throw Bad("match distance " + D + " reaches before the start of the output at " + dpos);
                    if (D < 8) Stats[SShortDist]++;                    int ml;
                    if (mc < 15) ml = mc + 2; else { if (vi >= nLenB) throw Bad("LZ chunk runs out of lengths"); ml = 14 + lens[vi++]; }
                    if (ml > dEnd - dpos) throw Bad("match runs past the chunk end at output " + dpos);
                    int from = dpos - D;
                    if (D >= ml) { Buffer.BlockCopy(O, from, O, dpos, ml); dpos += ml; }
                    else for (int i = 0; i < ml; i++) O[dpos++] = O[from++];
                }
                if (oi != nOff) throw Bad("LZ chunk has unused offsets");
                if (vi != nLenB) throw Bad("LZ chunk has unused lengths");
                int rest = nLit - lp;
                if (rest != dEnd - dpos) throw Bad("LZ chunk at output " + cpos + ": " + rest + " literals left for " + (dEnd - dpos) + " bytes");
                if (mode == 1) Buffer.BlockCopy(lit, lp, O, dpos, rest);
                else { if (dpos - last < 0) throw Bad("delta literal before the start"); for (int i = 0; i < rest; i++) { O[dpos] = (byte)(lit[lp++] + O[dpos - last]); dpos++; } }
            }
        }
    }
}
