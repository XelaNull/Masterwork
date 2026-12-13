// Domesday - Oodle (Kraken) bridge and save-file IO. Manor Lords .sav = raw Oodle stream of a GVAS document;
// the uncompressed size lives in the sibling <slot>_descr.sav (a plain GVAS).
// Reading uses the Oodle DLL when one is found, else the built-in decoder (Kraken.cs); writing uses the DLL when found,
// else stored blocks (Kraken.CompressStored). See Oodle.Mode for the switch.
using System;
using System.Collections.Generic;
using System.IO;
using System.Runtime.InteropServices;

namespace Domesday
{
    public static class Oodle
    {
        [DllImport("kernel32", SetLastError = true, CharSet = CharSet.Unicode)] static extern IntPtr LoadLibrary(string path);
        [DllImport("kernel32", CharSet = CharSet.Ansi)] static extern IntPtr GetProcAddress(IntPtr h, string name);
        [UnmanagedFunctionPointer(CallingConvention.Cdecl)] delegate long DecompressFn(byte[] comp, long compLen, byte[] raw, long rawLen, int fuzzSafe, int checkCRC, int verbosity, IntPtr decBufBase, long decBufSize, IntPtr cb, IntPtr cbUser, IntPtr decMem, long decMemSize, int threadPhase);
        [UnmanagedFunctionPointer(CallingConvention.Cdecl)] delegate long CompressFn(int compressor, byte[] raw, long rawLen, byte[] comp, int level, IntPtr opts, IntPtr dict, IntPtr lrm, IntPtr scratch, long scratchSize);
        static DecompressFn dec; static CompressFn cmp;
        public static string LoadedFrom;
        public static string Error;
        // Which decoder reads saves: "auto" (default) = the Oodle DLL when one is found, else the built-in Kraken decoder;
        // "managed" = always the built-in decoder (a DLL, if found, is still used to write compact files);
        // "dll" = the DLL only (the old behaviour: Init fails without one); "nodll" = never load a DLL (built-in decoder,
        // stored writing). Set with the command-line switch --decoder <mode> or the environment variable DOMESDAY_DECODER.
        public static string Mode = "auto";
        static bool inited;
        public static bool HasDll { get { return dec != null; } }
        public static bool ManagedRead { get { return dec == null || Mode == "managed" || Mode == "nodll"; } }

        static void ReadMode()
        {
            string m = Environment.GetEnvironmentVariable("DOMESDAY_DECODER");
            string[] a = Environment.GetCommandLineArgs();
            for (int i = 0; i + 1 < a.Length; i++) if (a[i] == "--decoder") m = a[i + 1];
            if (m == null) return;
            m = m.Trim().ToLowerInvariant();
            if (m == "auto" || m == "managed" || m == "dll" || m == "nodll") Mode = m;
            else Console.Error.WriteLine("ignoring unknown decoder mode '" + m + "' (auto, managed, dll or nodll)");
        }

        public static bool Init(string appDir)
        {
            if (dec != null) return true;
            if (inited) return Mode != "dll";
            inited = true;
            ReadMode();
            if (Mode != "nodll" && FindDll(appDir)) return true;
            if (Mode == "dll") return false;
            // No DLL (or not wanted): the built-in decoder reads every Kraken save; saves are written as stored blocks,
            // which the game reads and recompresses on its next save.
            LoadedFrom = "built-in Kraken decoder (no Oodle DLL" + (Mode == "nodll" ? " by choice" : " found") + "; saves are written uncompressed until the game saves them again)";
            Error = null;
            return true;
        }

        static bool FindDll(string appDir)
        {
            List<string> cands = new List<string>();
            string lib = Path.Combine(appDir, "lib");
            if (Directory.Exists(lib)) cands.AddRange(Directory.GetFiles(lib, "oo2core_*_win64.dll"));
            if (cands.Count == 0)
            {
                // look through Steam libraries for any game that ships the Oodle runtime, then keep a private copy
                foreach (string root in SteamLibraries())
                {
                    try
                    {
                        foreach (string sub in new string[] { "steamapps\\common", "steamapps\\downloading" })
                        {
                            string d = Path.Combine(root, sub); if (!Directory.Exists(d)) continue;
                            foreach (string f in SafeFind(d, "oo2core_*_win64.dll", 5)) cands.Add(f);
                        }
                    }
                    catch { }
                }
                if (cands.Count > 0)
                {
                    try { Directory.CreateDirectory(lib); string dst = Path.Combine(lib, Path.GetFileName(cands[0])); File.Copy(cands[0], dst, true); cands.Insert(0, dst); } catch { }
                }
            }
            foreach (string c in cands)
            {
                IntPtr h = LoadLibrary(c); if (h == IntPtr.Zero) continue;
                IntPtr a = GetProcAddress(h, "OodleLZ_Decompress"), b = GetProcAddress(h, "OodleLZ_Compress");
                if (a == IntPtr.Zero || b == IntPtr.Zero) continue;
                dec = (DecompressFn)Marshal.GetDelegateForFunctionPointer(a, typeof(DecompressFn));
                cmp = (CompressFn)Marshal.GetDelegateForFunctionPointer(b, typeof(CompressFn));
                LoadedFrom = c + (Mode == "managed" ? " (writing only; saves are read with the built-in Kraken decoder)" : ""); return true;
            }
            Error = "No Oodle runtime (oo2core_*_win64.dll) found. Copy one from any Steam game into the 'lib' folder.";
            return false;
        }

        static IEnumerable<string> SafeFind(string dir, string pattern, int depth)
        {
            List<string> res = new List<string>();
            try { res.AddRange(Directory.GetFiles(dir, pattern)); } catch { }
            if (depth > 0) { string[] subs = new string[0]; try { subs = Directory.GetDirectories(dir); } catch { } foreach (string s in subs) res.AddRange(SafeFind(s, pattern, depth - 1)); }
            return res;
        }

        public static List<string> SteamLibraries()
        {
            List<string> r = new List<string>();
            try
            {
                object sp = Microsoft.Win32.Registry.GetValue("HKEY_CURRENT_USER\\Software\\Valve\\Steam", "SteamPath", null);
                if (sp != null)
                {
                    string steam = sp.ToString().Replace('/', '\\'); r.Add(steam);
                    string vdf = Path.Combine(steam, "steamapps\\libraryfolders.vdf");
                    if (File.Exists(vdf)) foreach (System.Text.RegularExpressions.Match m in System.Text.RegularExpressions.Regex.Matches(File.ReadAllText(vdf), "\"path\"\\s+\"([^\"]+)\""))
                        { string p = m.Groups[1].Value.Replace("\\\\", "\\"); if (!r.Contains(p)) r.Add(p); }
                }
            }
            catch { }
            return r;
        }

        public static byte[] Decompress(byte[] comp, int rawLen)
        {
            if (ManagedRead) return Kraken.Decompress(comp, rawLen);
            byte[] raw = new byte[rawLen + 64];
            long n = dec(comp, comp.Length, raw, rawLen, 1, 0, 0, IntPtr.Zero, 0, IntPtr.Zero, IntPtr.Zero, IntPtr.Zero, 0, 3);
            if (n != rawLen) throw new InvalidDataException("Oodle decompress returned " + n + ", expected " + rawLen);
            byte[] r = new byte[rawLen]; Buffer.BlockCopy(raw, 0, r, 0, rawLen); return r;
        }
        public static byte[] Compress(byte[] raw)
        {
            if (cmp == null || Mode == "nodll") return Kraken.CompressStored(raw);
            byte[] comp = new byte[raw.Length + raw.Length / 8 + (1 << 20)];
            long n = cmp(8 /*Kraken*/, raw, raw.Length, comp, 4 /*Normal*/, IntPtr.Zero, IntPtr.Zero, IntPtr.Zero, IntPtr.Zero, 0);
            if (n <= 0) throw new InvalidDataException("Oodle compress failed");
            byte[] r = new byte[n]; Buffer.BlockCopy(comp, 0, r, 0, (int)n); return r;
        }
    }

    public class SaveSlot
    {
        public string Dir, Slot; public Document Descr; public Document Doc; public byte[] Raw;
        public string MainPath { get { return Path.Combine(Dir, Slot + ".sav"); } }
        public string DescrPath { get { return Path.Combine(Dir, Slot + "_descr.sav"); } }
    }

    public static class SaveIO
    {
        public static bool IsGvas(byte[] b) { return b.Length > 4 && b[0] == 'G' && b[1] == 'V' && b[2] == 'A' && b[3] == 'S'; }

        // Reads any of: plain GVAS file, compressed slot (.sav with _descr.sav next to it), or a raw decompressed dump.
        public static byte[] ReadRaw(string path)
        {
            byte[] b = File.ReadAllBytes(path);
            if (IsGvas(b)) return b;
            string descr = Path.Combine(Path.GetDirectoryName(path), Path.GetFileNameWithoutExtension(path) + "_descr.sav");
            if (!File.Exists(descr)) throw new InvalidDataException("compressed save without a _descr.sav next to it: " + path);
            Document d = Gvas.Parse(File.ReadAllBytes(descr));
            object sz = Gvas.Val(d.Root, "UncompressedSize"); if (!(sz is int)) throw new InvalidDataException("descr has no UncompressedSize");
            return Oodle.Decompress(b, (int)sz);
        }

        public static SaveSlot Load(string dir, string slot)
        {
            SaveSlot s = new SaveSlot(); s.Dir = dir; s.Slot = slot;
            s.Descr = Gvas.Parse(File.ReadAllBytes(s.DescrPath));
            s.Raw = ReadRaw(s.MainPath);
            s.Doc = Gvas.Parse(s.Raw);
            return s;
        }
    }
}
