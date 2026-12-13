// Domesday native companion: the outside form of the native service's helper.
//
// A small generic program that runs BESIDE Manor Lords, compiled in memory by companion.ps1 (no program file is
// made). It knows nothing about the game: no offsets, no bytes, no names of game things. All of that is data in
// the mod's Lua (Scripts\domesday_native.lua), which also makes every decision. This program only does what a
// request file asks, in the narrowest way:
//
//   info   where the game's program sits in memory, its time stamp and image size as loaded, what this helper can do
//   read   up to 64 bytes
//   swap   compare, then write, up to 8 bytes. Only when built with WRITE (companion.ps1 -Write). It refuses unless
//          the request carries the bytes expected there AND they are there. A line is written to the log on disk
//          before every write. The page's protection is put back, and the bytes are read back.
//   call   always answered "cannot be done from outside". Running a game routine from another process would mean
//          injecting code into the game. This program never does that.
//
// Rules it keeps:
//   * the only process it ever opens is ManorLords-Win64-Shipping.exe (found by that name, then confirmed by the
//     file name of the opened process's own program);
//   * the least access for each verb: reading and asking (VM_READ, QUERY_INFORMATION, SYNCHRONIZE) for info and
//     read; a second handle with VM_WRITE and VM_OPERATION only for the moment of a swap, closed straight after;
//   * no thread is started in the game, no thread of the game is paused, nothing is injected;
//   * nothing is written to any file of the game: every change is in memory and is gone when the game closes;
//   * it ends by itself when the game ends;
//   * the dead-man rule: if the mod stops asking for 30 seconds while the game still runs, everything this program
//     changed is put back.
//
// Requests and answers are two small text files in the mod's io folder (native_req.txt, native_ans.txt):
//   request:  domesday-native 1 / id=<id> / to=outside / time=<unix seconds> / then one line per verb:
//             op=info      op=read at=0x<offset> len=<n>      op=swap at=0x<offset> expect=<hex> write=<hex>
//   answer:   domesday-native 1 / id=<id> / helper=outside / then one line per verb, in the same order:
//             ok info proto=1 helper=outside pid= name= base= stamp= image= open= can= sha256= journal=
//             ok read at= bytes=<hex>        err read at= why=unreadable
//             ok swap at= was=<hex> now=<hex>        err swap at= why=mismatch found=<hex>
// An offset is counted from the program's start in memory and must lie inside the program's image.
//
// C# 5 only: it is compiled by the compiler that ships with Windows.

using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Diagnostics;
using System.Globalization;
using System.IO;
using System.Runtime.InteropServices;
using System.Security.Cryptography;
using System.Text;
using System.Threading;

namespace Domesday.Native
{
    public static class Companion
    {
        const string GameProcess = "ManorLords-Win64-Shipping";        // the one process this program may open
        const string GameFile = "ManorLords-Win64-Shipping.exe";
        const int Protocol = 1;
        const int DeadManSeconds = 30;
        const int MaxRead = 64, MaxSwap = 8;

        const uint PROCESS_VM_OPERATION = 0x0008, PROCESS_VM_READ = 0x0010, PROCESS_VM_WRITE = 0x0020;
        const uint PROCESS_QUERY_INFORMATION = 0x0400, SYNCHRONIZE = 0x00100000;
        const uint MEM_COMMIT = 0x1000;
        const uint PAGE_NOACCESS = 0x01, PAGE_READONLY = 0x02, PAGE_READWRITE = 0x04, PAGE_WRITECOPY = 0x08;
        const uint PAGE_EXECUTE = 0x10, PAGE_EXECUTE_READ = 0x20, PAGE_EXECUTE_READWRITE = 0x40, PAGE_EXECUTE_WRITECOPY = 0x80, PAGE_GUARD = 0x100;
        const uint LIST_MODULES_64BIT = 0x02;

        [StructLayout(LayoutKind.Sequential)]
        struct MEMORY_BASIC_INFORMATION
        {
            public IntPtr BaseAddress; public IntPtr AllocationBase; public uint AllocationProtect; public uint Pad1;
            public IntPtr RegionSize; public uint State; public uint Protect; public uint Type; public uint Pad2;
        }

        [DllImport("kernel32.dll", SetLastError = true)] static extern IntPtr OpenProcess(uint access, bool inherit, int pid);
        [DllImport("kernel32.dll", SetLastError = true)] static extern bool CloseHandle(IntPtr h);
        [DllImport("kernel32.dll", SetLastError = true)] static extern bool ReadProcessMemory(IntPtr h, IntPtr address, byte[] buffer, IntPtr size, out IntPtr read);
        [DllImport("kernel32.dll", SetLastError = true)] static extern IntPtr VirtualQueryEx(IntPtr h, IntPtr address, out MEMORY_BASIC_INFORMATION info, IntPtr length);
        [DllImport("kernel32.dll", SetLastError = true)] static extern uint WaitForSingleObject(IntPtr h, uint ms);
        [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode)] static extern bool QueryFullProcessImageName(IntPtr h, uint flags, StringBuilder name, ref int size);
        [DllImport("kernel32.dll", SetLastError = true, EntryPoint = "K32EnumProcessModulesEx")] static extern bool EnumProcessModulesEx(IntPtr h, [Out] IntPtr[] modules, int bytes, out int needed, uint filter);
#if WRITE
        [DllImport("kernel32.dll", SetLastError = true)] static extern bool WriteProcessMemory(IntPtr h, IntPtr address, byte[] buffer, IntPtr size, out IntPtr written);
        [DllImport("kernel32.dll", SetLastError = true)] static extern bool VirtualProtectEx(IntPtr h, IntPtr address, IntPtr size, uint protect, out uint old);
        [DllImport("kernel32.dll", SetLastError = true)] static extern bool FlushInstructionCache(IntPtr h, IntPtr address, IntPtr size);
#endif

        sealed class Change { public long At; public byte[] Old; public byte[] New; }

        static string ioDir, reqFile, ansFile, logFile, journalFile;
        static int pid;
        static long gameStarted;             // the game process's start time, to tell this run of the game from another
        static IntPtr readHandle = IntPtr.Zero;
        static long baseAddress, imageSize;
        static uint timeStamp;
        static string openState = "none", openError = "", fileHash = "";
        static string lastId = "";
        static DateTime lastAsked = DateTime.UtcNow;
        static readonly List<Change> journal = new List<Change>();

        public static int Main(string[] args)
        {
            int waitGame = 120;
            for (int i = 0; i + 1 < args.Length; i += 2)
            {
                if (args[i] == "--io") ioDir = args[i + 1];
                else if (args[i] == "--wait-game") int.TryParse(args[i + 1], NumberStyles.Integer, CultureInfo.InvariantCulture, out waitGame);
            }
            if (string.IsNullOrEmpty(ioDir) || !Directory.Exists(ioDir)) { Console.Error.WriteLine("--io <the mod's io folder> is needed, and the folder must exist"); return 2; }
            if (IntPtr.Size != 8) { Console.Error.WriteLine("this must run as a 64-bit program (the 64-bit PowerShell)"); return 2; }
            reqFile = Path.Combine(ioDir, "native_req.txt");
            ansFile = Path.Combine(ioDir, "native_ans.txt");
            logFile = Path.Combine(ioDir, "native_log.txt");
            journalFile = Path.Combine(ioDir, "native_journal.txt");

            bool own;
            using (Mutex one = new Mutex(true, "Local\\DomesdayNativeCompanion", out own))
            {
                if (!own) { Console.WriteLine("another companion is already running; this one leaves"); return 0; }
                try { return Run(waitGame); }
                catch (Exception e) { Log("companion: stopped by an error: " + e.Message); Console.Error.WriteLine(e.ToString()); return 1; }
                finally { if (readHandle != IntPtr.Zero) CloseHandle(readHandle); one.ReleaseMutex(); }
            }
        }

        static int Run(int waitGame)
        {
            Process game = FindGame(waitGame);
            if (game == null) { Console.WriteLine("the game (" + GameFile + ") is not running; nothing was opened"); return 0; }
            pid = game.Id;
            try { gameStarted = game.StartTime.ToUniversalTime().Ticks; } catch (Exception) { gameStarted = 0; }
            OpenForReading();
            string mode =
#if WRITE
                "it can read and swap";
#else
                "read-only: no write verb is compiled in";
#endif
            string where = openState == "read"
                ? string.Format(CultureInfo.InvariantCulture, "process {0}, the program starts at 0x{1:X}, time stamp 0x{2:X8}, image size 0x{3:X}", pid, baseAddress, timeStamp, imageSize)
                : string.Format(CultureInfo.InvariantCulture, "process {0} could not be opened for reading ({1})", pid, openError);
            Console.WriteLine("Domesday native companion, protocol " + Protocol + "; " + mode);
            Console.WriteLine(where);
            Console.WriteLine("It ends by itself when the game closes. To stop it now, close this window.");
            Log("companion: started; " + mode + "; " + where + (fileHash != "" ? "; program file sha256 " + fileHash : ""));
            if (openState == "read") AdoptJournal();

            using (FileSystemWatcher watch = new FileSystemWatcher(ioDir, "native_req.txt*"))
            using (AutoResetEvent wake = new AutoResetEvent(true))
            {
                FileSystemEventHandler poke = delegate { wake.Set(); };
                watch.Created += poke; watch.Changed += poke;
                watch.Renamed += delegate { wake.Set(); };
                watch.EnableRaisingEvents = true;
                DateTime busyUntil = DateTime.UtcNow;
                while (true)
                {
                    if (GameGone(game))
                    {
                        Log("companion: the game has closed (every change went with it); ending");
                        TryDelete(journalFile);
                        return 0;
                    }
                    if (Serve()) busyUntil = DateTime.UtcNow.AddMilliseconds(500);
                    if (journal.Count > 0 && (DateTime.UtcNow - lastAsked).TotalSeconds > DeadManSeconds)
                    {
                        Log("companion: the mod has not asked for " + DeadManSeconds + " s while the game runs: everything is put back");
                        PutEverythingBack();
                        lastAsked = DateTime.UtcNow;
                    }
                    // right after a request the next one is looked for every millisecond (a group comes as a few
                    // requests in a row); otherwise the folder's own notice wakes this, or 15 ms pass (the mod
                    // waits 50 ms at most for an answer, so a missed notice must not cost more than that)
                    if (DateTime.UtcNow < busyUntil) Thread.Sleep(1); else wake.WaitOne(15);
                }
            }
        }

        // ---------------------------------------------------------------- the game process (and no other)
        static Process FindGame(int waitSeconds)
        {
            Stopwatch sw = Stopwatch.StartNew();
            while (true)
            {
                Process[] found = Process.GetProcessesByName(GameProcess);
                if (found.Length == 1) return found[0];
                if (found.Length > 1) { Console.Error.WriteLine("more than one " + GameFile + " is running; none is opened"); return null; }
                if (sw.Elapsed.TotalSeconds > waitSeconds) return null;
                Thread.Sleep(2000);
            }
        }

        static bool GameGone(Process game)
        {
            if (readHandle != IntPtr.Zero) return WaitForSingleObject(readHandle, 0) == 0;
            try { game.Refresh(); return game.HasExited; } catch (Exception) { return true; }
        }

        // reading and asking only. A refusal by Windows is kept as a state the mod can read; it is not tried again.
        static void OpenForReading()
        {
            readHandle = OpenProcess(PROCESS_VM_READ | PROCESS_QUERY_INFORMATION | SYNCHRONIZE, false, pid);
            if (readHandle == IntPtr.Zero) { openState = "denied"; openError = "Windows error " + Marshal.GetLastWin32Error(); return; }
            StringBuilder name = new StringBuilder(1024);
            int size = name.Capacity;
            if (!QueryFullProcessImageName(readHandle, 0, name, ref size) || !string.Equals(Path.GetFileName(name.ToString()), GameFile, StringComparison.OrdinalIgnoreCase))
            {
                // not the game after all: let go at once
                CloseHandle(readHandle); readHandle = IntPtr.Zero;
                openState = "denied"; openError = "the opened process is not " + GameFile;
                return;
            }
            IntPtr[] modules = new IntPtr[1];
            int needed;
            if (!EnumProcessModulesEx(readHandle, modules, IntPtr.Size, out needed, LIST_MODULES_64BIT) || modules[0] == IntPtr.Zero)
            {
                openState = "denied"; openError = "the program's place in memory could not be read (Windows error " + Marshal.GetLastWin32Error() + ")";
                return;
            }
            baseAddress = modules[0].ToInt64();          // the first module is the program itself
            byte[] dos = ReadAbsolute(baseAddress, 0x40);
            if (dos == null || dos[0] != 0x4D || dos[1] != 0x5A) { openState = "denied"; openError = "the program's header could not be read"; return; }
            int nt = BitConverter.ToInt32(dos, 0x3C);
            byte[] head = (nt > 0 && nt < 0x1000) ? ReadAbsolute(baseAddress + nt, 0x58) : null;
            if (head == null || head[0] != 0x50 || head[1] != 0x45) { openState = "denied"; openError = "the program's header could not be read"; return; }
            timeStamp = BitConverter.ToUInt32(head, 8);          // the header's time stamp
            imageSize = BitConverter.ToUInt32(head, 80);         // the size of the image in memory
            openState = "read";
            try
            {
                using (SHA256 sha = SHA256.Create())
                using (FileStream f = new FileStream(name.ToString(), FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete))
                    fileHash = Hex(sha.ComputeHash(f)).ToLowerInvariant();
            }
            catch (Exception) { fileHash = ""; }
        }

        // ---------------------------------------------------------------- memory
        static byte[] ReadAbsolute(long address, int length)
        {
            if (readHandle == IntPtr.Zero || length < 1) return null;
            MEMORY_BASIC_INFORMATION mbi;
            if (VirtualQueryEx(readHandle, new IntPtr(address), out mbi, new IntPtr(Marshal.SizeOf(typeof(MEMORY_BASIC_INFORMATION)))) == IntPtr.Zero) return null;
            if (mbi.State != MEM_COMMIT || (mbi.Protect & PAGE_GUARD) != 0 || (mbi.Protect & 0xFF) == PAGE_NOACCESS || (mbi.Protect & 0xFF) == 0) return null;
            byte[] buffer = new byte[length];
            IntPtr got;
            if (!ReadProcessMemory(readHandle, new IntPtr(address), buffer, new IntPtr(length), out got) || got.ToInt64() != length) return null;
            return buffer;
        }

        // an offset from the program's start that lies inside its image; -1 otherwise
        static long AddressOf(string at, int length)
        {
            long offset;
            if (!Number(at, out offset) || openState != "read") return -1;
            if (offset < 0 || length < 1 || offset + length > imageSize) return -1;
            return baseAddress + offset;
        }

#if WRITE
        // compare, log, write, put the page's protection back, read back. Returns null when done, or why not.
        static string Swap(long offset, long address, byte[] expect, byte[] write, out byte[] found)
        {
            found = ReadAbsolute(address, expect.Length);
            if (found == null) return "unreadable";
            if (!Same(found, expect)) return "mismatch";
            MEMORY_BASIC_INFORMATION mbi;
            if (VirtualQueryEx(readHandle, new IntPtr(address), out mbi, new IntPtr(Marshal.SizeOf(typeof(MEMORY_BASIC_INFORMATION)))) == IntPtr.Zero) return "unreadable";
            uint now = mbi.Protect & 0xFF, wanted = 0;
            if (now == PAGE_EXECUTE_READ || now == PAGE_EXECUTE) wanted = PAGE_EXECUTE_READWRITE;      // code that other threads may be running stays runnable
            else if (now == PAGE_READONLY) wanted = PAGE_READWRITE;
            else if (now != PAGE_READWRITE && now != PAGE_EXECUTE_READWRITE && now != PAGE_WRITECOPY && now != PAGE_EXECUTE_WRITECOPY) return "protect";

            // the line is on disk, and the file closed, before a byte changes
            if (!Log(string.Format(CultureInfo.InvariantCulture, "companion: write +0x{0:X} old {1} new {2}", offset, Hex(expect), Hex(write)))) return "nolog";

            IntPtr writeHandle = OpenProcess(PROCESS_VM_WRITE | PROCESS_VM_OPERATION, false, pid);
            if (writeHandle == IntPtr.Zero) return "denied";
            bool wrote = false, protectedBack = true;
            try
            {
                uint old = 0;
                if (wanted != 0 && !VirtualProtectEx(writeHandle, new IntPtr(address), new IntPtr(write.Length), wanted, out old)) return "protect";
                try
                {
                    IntPtr done;
                    wrote = WriteProcessMemory(writeHandle, new IntPtr(address), write, new IntPtr(write.Length), out done) && done.ToInt64() == write.Length;
                }
                finally
                {
                    // never left both writable and runnable: the old protection goes back whatever happened
                    uint ignored;
                    if (wanted != 0) protectedBack = VirtualProtectEx(writeHandle, new IntPtr(address), new IntPtr(write.Length), old, out ignored);
                    FlushInstructionCache(writeHandle, new IntPtr(address), new IntPtr(write.Length));
                }
            }
            finally { CloseHandle(writeHandle); }
            found = ReadAbsolute(address, write.Length);
            if (!protectedBack) Log(string.Format(CultureInfo.InvariantCulture, "companion: the protection of the page at +0x{0:X} could NOT be put back", offset));
            if (!wrote || found == null || !Same(found, write))
            {
                Log(string.Format(CultureInfo.InvariantCulture, "companion: write +0x{0:X} FAILED; the place reads {1}", offset, found == null ? "?" : Hex(found)));
                return "readback";
            }
            Journal(offset, expect, write);
            Log(string.Format(CultureInfo.InvariantCulture, "companion: done +0x{0:X} reads back {1}", offset, Hex(found)));
            return null;
        }

        static void PutEverythingBack()
        {
            foreach (Change c in journal.ToArray())
            {
                byte[] found;
                string why = Swap(c.At, baseAddress + c.At, c.New, c.Old, out found);
                if (why != null)
                {
                    // not ours any more: left alone, and forgotten
                    Log(string.Format(CultureInfo.InvariantCulture, "companion: +0x{0:X} was left alone ({1}; it reads {2})", c.At, why, found == null ? "?" : Hex(found)));
                    journal.RemoveAll(delegate(Change x) { return x.At == c.At; });
                    SaveJournal();
                }
            }
        }
#else
        static void PutEverythingBack() { }
#endif

        // ---------------------------------------------------------------- the journal: what is changed now
        // (kept in memory and in a small file, so that a companion started again for the same run of the game knows)
        static void Journal(long offset, byte[] old, byte[] now)
        {
            int at = journal.FindIndex(delegate(Change x) { return x.At == offset; });
            if (at >= 0 && Same(journal[at].Old, now)) journal.RemoveAt(at);        // put back: the entry goes
            else if (at >= 0) journal[at].New = now;                                 // changed again: the first old bytes stay
            else journal.Add(new Change { At = offset, Old = old, New = now });
            SaveJournal();
        }

        static void SaveJournal()
        {
            try
            {
                if (journal.Count == 0) { TryDelete(journalFile); return; }
                StringBuilder sb = new StringBuilder();
                sb.Append("pid=").Append(pid.ToString(CultureInfo.InvariantCulture)).Append(" started=").Append(gameStarted.ToString(CultureInfo.InvariantCulture)).Append('\n');
                foreach (Change c in journal) sb.Append(c.At.ToString("X", CultureInfo.InvariantCulture)).Append(' ').Append(Hex(c.Old)).Append(' ').Append(Hex(c.New)).Append('\n');
                File.WriteAllText(journalFile, sb.ToString(), new UTF8Encoding(false));
            }
            catch (Exception) { }
        }

        // entries of an earlier companion for this same run of the game are taken over, each only if the place still
        // holds the bytes the entry says we wrote
        static void AdoptJournal()
        {
            try
            {
                if (!File.Exists(journalFile)) return;
                string[] lines = File.ReadAllLines(journalFile);
                string head = "pid=" + pid.ToString(CultureInfo.InvariantCulture) + " started=" + gameStarted.ToString(CultureInfo.InvariantCulture);
                if (lines.Length == 0 || lines[0] != head || gameStarted == 0) { TryDelete(journalFile); return; }
                for (int i = 1; i < lines.Length; i++)
                {
                    string[] p = lines[i].Split(' ');
                    long at;
                    byte[] old = p.Length == 3 ? Bytes(p[1]) : null, now = p.Length == 3 ? Bytes(p[2]) : null;
                    if (old == null || now == null || old.Length != now.Length || !long.TryParse(p[0], NumberStyles.HexNumber, CultureInfo.InvariantCulture, out at)) continue;
                    if (at < 0 || at + now.Length > imageSize) continue;
                    byte[] there = ReadAbsolute(baseAddress + at, now.Length);
                    if (there != null && Same(there, now)) journal.Add(new Change { At = at, Old = old, New = now });
                    else Log(string.Format(CultureInfo.InvariantCulture, "companion: the journal's +0x{0:X} no longer holds our bytes; forgotten", at));
                }
                if (journal.Count > 0) Log("companion: took over " + journal.Count + " change(s) from the journal of this run of the game");
                SaveJournal();
            }
            catch (Exception) { }
        }

        // ---------------------------------------------------------------- requests and answers
        // true when a new request was answered
        static bool Serve()
        {
            string text = ReadShared(reqFile);
            if (text == null) return false;
            string[] lines = text.Replace("\r", "").Split(new char[] { '\n' }, StringSplitOptions.RemoveEmptyEntries);
            if (lines.Length < 4 || lines[0] != "domesday-native " + Protocol || !lines[1].StartsWith("id=", StringComparison.Ordinal)) return false;
            string id = lines[1].Substring(3);
            if (id == lastId || lines[2] != "to=outside") return false;
            lastId = id;
            lastAsked = DateTime.UtcNow;
            StringBuilder ans = new StringBuilder();
            ans.Append("domesday-native ").Append(Protocol).Append('\n').Append("id=").Append(id).Append('\n').Append("helper=outside\n");
            for (int i = 3; i < lines.Length; i++)
            {
                if (!lines[i].StartsWith("op=", StringComparison.Ordinal)) continue;
                Dictionary<string, string> kv = new Dictionary<string, string>();
                foreach (string token in lines[i].Split(new char[] { ' ' }, StringSplitOptions.RemoveEmptyEntries))
                {
                    int eq = token.IndexOf('=');
                    if (eq > 0) kv[token.Substring(0, eq)] = token.Substring(eq + 1);
                }
                string line;
                try { line = Answer(kv); }
                catch (Exception e) { line = "err " + Word(kv, "op") + " why=error:" + e.GetType().Name; }
                ans.Append(line).Append('\n');
            }
            WriteAnswer(ans.ToString());
            return true;
        }

        static string Answer(Dictionary<string, string> kv)
        {
            string op = Word(kv, "op");
            if (op == "info")
            {
                StringBuilder j = new StringBuilder();
                foreach (Change c in journal)
                {
                    if (j.Length > 0) j.Append(';');
                    j.Append(c.At.ToString("X", CultureInfo.InvariantCulture)).Append(':').Append(Hex(c.Old)).Append(':').Append(Hex(c.New));
                }
                string can =
#if WRITE
                    openState == "read" ? "info,read,swap" : "info";
#else
                    openState == "read" ? "info,read" : "info";
#endif
                return string.Format(CultureInfo.InvariantCulture,
                    "ok info proto={0} helper=outside pid={1} name={2} base=0x{3:X} stamp=0x{4:X} image=0x{5:X} open={6} can={7} sha256={8} journal={9}",
                    Protocol, pid, GameFile, baseAddress, timeStamp, imageSize, openState, can, fileHash, j);
            }
            if (op == "read")
            {
                string at = Word(kv, "at");
                int length;
                if (!int.TryParse(Word(kv, "len"), NumberStyles.Integer, CultureInfo.InvariantCulture, out length) || length < 1 || length > MaxRead) return "err read at=" + at + " why=length";
                long address = AddressOf(at, length);
                byte[] got = address < 0 ? null : ReadAbsolute(address, length);
                if (got == null) return "err read at=" + at + " why=unreadable";
                return "ok read at=" + at + " bytes=" + Hex(got);
            }
            if (op == "swap")
            {
                string at = Word(kv, "at");
#if WRITE
                // no write without the bytes expected there, of the same length as the bytes to write
                byte[] expect = Bytes(Word(kv, "expect")), write = Bytes(Word(kv, "write"));
                if (expect == null || write == null || expect.Length != write.Length || expect.Length < 1 || expect.Length > MaxSwap) return "err swap at=" + at + " why=request";
                long offset;
                long address = AddressOf(at, expect.Length);
                if (address < 0 || !Number(at, out offset)) return "err swap at=" + at + " why=unreadable";
                byte[] found;
                string why = Swap(offset, address, expect, write, out found);
                if (why == null) return "ok swap at=" + at + " was=" + Hex(expect) + " now=" + Hex(found);
                return "err swap at=" + at + " why=" + why + (found != null ? " found=" + Hex(found) : "");
#else
                return "err swap at=" + at + " why=readonly";
#endif
            }
            if (op == "call") return "err call why=outside";         // never from another process
            return "err " + (op == "" ? "none" : op) + " why=unknown";
        }

        // ---------------------------------------------------------------- small things
        static string Word(Dictionary<string, string> kv, string key) { string v; return kv.TryGetValue(key, out v) ? v : ""; }

        static bool Number(string text, out long value)
        {
            value = 0;
            if (string.IsNullOrEmpty(text)) return false;
            if (text.StartsWith("0x", StringComparison.OrdinalIgnoreCase)) return long.TryParse(text.Substring(2), NumberStyles.HexNumber, CultureInfo.InvariantCulture, out value);
            return long.TryParse(text, NumberStyles.Integer, CultureInfo.InvariantCulture, out value);
        }

        static string Hex(byte[] bytes)
        {
            StringBuilder sb = new StringBuilder(bytes.Length * 2);
            foreach (byte b in bytes) sb.Append(b.ToString("X2", CultureInfo.InvariantCulture));
            return sb.ToString();
        }

        static byte[] Bytes(string hex)
        {
            if (string.IsNullOrEmpty(hex) || hex.Length % 2 != 0) return null;
            byte[] bytes = new byte[hex.Length / 2];
            for (int i = 0; i < bytes.Length; i++)
                if (!byte.TryParse(hex.Substring(i * 2, 2), NumberStyles.HexNumber, CultureInfo.InvariantCulture, out bytes[i])) return null;
            return bytes;
        }

        static bool Same(byte[] a, byte[] b)
        {
            if (a == null || b == null || a.Length != b.Length) return false;
            for (int i = 0; i < a.Length; i++) if (a[i] != b[i]) return false;
            return true;
        }

        static string ReadShared(string path)
        {
            try
            {
                using (FileStream f = new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete))
                using (StreamReader r = new StreamReader(f, Encoding.UTF8))
                    return r.ReadToEnd();
            }
            catch (IOException) { return null; }
            catch (UnauthorizedAccessException) { return null; }
        }

        // written beside the answer file and moved over it, so the mod never reads half an answer
        static void WriteAnswer(string text)
        {
            string tmp = ansFile + ".tmp";
            for (int attempt = 0; attempt < 20; attempt++)
            {
                try
                {
                    File.WriteAllText(tmp, text, new UTF8Encoding(false));
                    if (File.Exists(ansFile)) File.Delete(ansFile);
                    File.Move(tmp, ansFile);
                    return;
                }
                catch (IOException) { Thread.Sleep(1); }
                catch (UnauthorizedAccessException) { Thread.Sleep(1); }
            }
        }

        // one line in the mod's native log, written and closed before this returns; false when it could not be written
        static bool Log(string text)
        {
            string line = DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss ", CultureInfo.InvariantCulture) + text + "\n";
            for (int attempt = 0; attempt < 20; attempt++)
            {
                try
                {
                    using (FileStream f = new FileStream(logFile, FileMode.Append, FileAccess.Write, FileShare.ReadWrite))
                    {
                        byte[] bytes = new UTF8Encoding(false).GetBytes(line);
                        f.Write(bytes, 0, bytes.Length);
                        f.Flush(true);
                    }
                    return true;
                }
                catch (IOException) { Thread.Sleep(2); }
                catch (UnauthorizedAccessException) { return false; }
            }
            return false;
        }

        static void TryDelete(string path) { try { if (File.Exists(path)) File.Delete(path); } catch (Exception) { } }
    }
}
