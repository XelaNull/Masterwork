// Domesday - the link to the running game: finds the game and the mod in it (the DomesdayBridge UE4SS mod), talks to the mod
// through files, and keeps the retinue's experience (which the game does not save) beside each save. The editor never
// installs the mod: the mod has its own Install.cmd. Everything the two say to each other is in game\BRIDGE_PROTOCOL.md.
using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;
using System.Web.Script.Serialization;

namespace Domesday
{
    public static class GameLink
    {
        public static string AppDir; static readonly CultureInfo CI = CultureInfo.InvariantCulture;
        static readonly DateTime Epoch = new DateTime(1970, 1, 1, 0, 0, 0, DateTimeKind.Utc);
        static string cached; static DateTime cachedAt; static int seq;

        static double UnixNow() { return (DateTime.UtcNow - Epoch).TotalSeconds; }
        static JavaScriptSerializer Js() { JavaScriptSerializer js = new JavaScriptSerializer(); js.MaxJsonLength = int.MaxValue; return js; }

        public static string GameDir()
        {
            if (cached != null && (DateTime.UtcNow - cachedAt).TotalSeconds < 20) return cached.Length == 0 ? null : cached;
            List<string> tries = new List<string>();
            try
            {
                string sf = Path.Combine(AppDir, "data", "settings.json");
                if (File.Exists(sf)) { Dictionary<string, object> d = Js().DeserializeObject(File.ReadAllText(sf)) as Dictionary<string, object>; if (d != null && d.ContainsKey("gameDir") && d["gameDir"] != null) tries.Add(Convert.ToString(d["gameDir"], CI)); }
            }
            catch { }
            tries.Add("C:\\Program Files (x86)\\Steam\\steamapps\\common\\Manor Lords");
            foreach (string lib in Oodle.SteamLibraries()) tries.Add(Path.Combine(lib, "steamapps", "common", "Manor Lords"));
            string found = null;
            foreach (string t in tries) { try { if (!string.IsNullOrEmpty(t) && Directory.Exists(Path.Combine(t, "ManorLords", "Binaries", "Win64"))) { found = t; break; } } catch { } }
            cached = found ?? ""; cachedAt = DateTime.UtcNow; return found;
        }
        public static string Ue4ssDir() { string g = GameDir(); return g == null ? null : Path.Combine(g, "ManorLords", "Binaries", "Win64", "ue4ss"); }
        public static string ModsDir() { string u = Ue4ssDir(); return u == null ? null : Path.Combine(u, "Mods"); }
        public static string BridgeDir() { string m = ModsDir(); return m == null ? null : Path.Combine(m, "DomesdayBridge"); }

        // the bridge replaces its files by rename, so a read can collide with a write: share everything and retry
        static string ReadShared(string path)
        {
            for (int k = 0; k < 6; k++)
            {
                try { using (FileStream fs = new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete)) using (StreamReader sr = new StreamReader(fs, Encoding.UTF8)) return sr.ReadToEnd(); }
                catch (FileNotFoundException) { return null; }
                catch (DirectoryNotFoundException) { return null; }
                catch (IOException) { Thread.Sleep(25); }
                catch (UnauthorizedAccessException) { Thread.Sleep(25); }
            }
            return null;
        }

        class Beat { public bool Alive; public double Age = -1; public string Level, Raw; public List<string> Jobs = new List<string>(); }
        static Beat ReadBeat()
        {
            Beat b = new Beat(); string dir = BridgeDir(); if (dir == null) return b;
            string raw = ReadShared(Path.Combine(dir, "io", "heartbeat.txt")); if (raw == null) return b; b.Raw = raw;
            string[] lines = raw.Replace("\r", "").Split('\n'); double t;
            if (lines.Length > 0 && double.TryParse(lines[0].Trim(), NumberStyles.Float, CI, out t)) { b.Age = Math.Max(0, UnixNow() - t); b.Alive = UnixNow() - t < 10; }
            foreach (string l in lines)
            {
                if (l.StartsWith("level ")) { string full = l.Substring(6).Trim(); int dot = full.LastIndexOf('.'); string name = dot >= 0 ? full.Substring(dot + 1) : full; if (name.Length > 0 && name != "?") b.Level = name; }
                else if (l.StartsWith("jobs ")) foreach (string j in l.Substring(5).Split(',')) if (j.Trim().Length > 0) b.Jobs.Add(j.Trim());
            }
            return b;
        }
        public static string LiveLevel() { Beat b = ReadBeat(); return b.Alive ? b.Level : null; }

        // the mod is there when its main script is; the editor works without it (saves open and are written all the same)
        public static bool ModInstalled() { string br = BridgeDir(); return br != null && File.Exists(Path.Combine(br, "Scripts", "main.lua")); }
        // said wherever something needs the mod and it is not there
        public const string NoModHelp = "the mod is not installed in the game. To install it, double-click Install.cmd in the Masterwork folder you downloaded";

        public static string StatusJson()
        {
            string g = GameDir(), u = Ue4ssDir(), br = BridgeDir(); Beat b = ReadBeat(); WithGame wg = ReadWithGame();
            JW w = new JW(); w.Obj().P("found", g != null).P("dir", g).P("ue4ss", u != null && (File.Exists(Path.Combine(u, "UE4SS.dll")) || Directory.Exists(Path.Combine(u, "Mods"))))
                .P("modInstalled", ModInstalled()).P("modDir", br).P("alive", b.Alive);
            if (b.Age >= 0) w.PN("ageSec", b.Age, 1); else w.Key("ageSec").Null();
            w.P("level", b.Alive ? b.Level : null).Key("jobs").Arr(); foreach (string j in b.Jobs) w.Val(j); w.EndArr().P("raw", b.Raw);
            // "Start with the game": on = the mod's folder holds a location file that names an editor; here = it names this one
            w.Key("withGame").Obj().P("on", wg.On).P("here", wg.Here).P("exe", wg.Exe).P("exeFound", wg.ExeFound).P("can", wg.Can).P("why", wg.Why).End();
            w.End();
            return w.ToString();
        }

        // ---- "Start with the game" (game\BRIDGE_PROTOCOL.md, section 8: the location file) ----
        // The mod's part "Editor at start-up" starts this editor as the game starts, when the mod's folder holds
        // editor_location.txt. The switch on the Game link panel writes that file or removes it. Nothing else of the mod is
        // touched from here, and the mod itself is never installed from here: that is the job of the mod's own Install.cmd.
        // (Until 2026-12-13 the editor had an "Install the mod" button; its fallback copied Scripts\*.lua and modules.txt
        // only, which since every feature became a plugin would have left a mod with no parts.)
        // The two scripts the game runs are looked for in with-game\ first, then where they were before the editor had a
        // folder of its own (tools\, game\tools\); the start-up window's script is taken from beside the watcher.
        const string LocationName = "editor_location.txt";
        static readonly string[] ScriptDirs = { "with-game", "tools", "game\\tools" };
        class WithGame { public bool On, Here, ExeFound, Can; public string Exe, Why, MyExe, Watcher, Launcher; }
        // the game can only start a program through cmd.exe, which expands %NAME% even inside quotes; a quote would end the argument
        static bool Passable(string p) { return p.IndexOf('%') < 0 && p.IndexOf('"') < 0; }
        static bool SamePath(string a, string b) { try { return string.Equals(Path.GetFullPath(a), Path.GetFullPath(b), StringComparison.OrdinalIgnoreCase); } catch { return false; } }
        static WithGame ReadWithGame()
        {
            WithGame g = new WithGame(); string br = BridgeDir();
            // what the file says now, read as the mod reads it: "key = value" lines, and # starts a comment
            string text = br == null ? null : ReadShared(Path.Combine(br, LocationName));
            if (text != null) foreach (string raw in text.Replace("\r", "").Split('\n'))
            {
                string l = raw.Trim(); int eq = l.IndexOf('='); if (l.StartsWith("#") || eq <= 0) continue;
                string v = l.Substring(eq + 1).Trim(); if (v.Length > 0 && l.Substring(0, eq).Trim().ToLowerInvariant() == "exe") g.Exe = v.Replace('/', '\\');
            }
            g.On = g.Exe != null;
            // this editor: its program file (none when it runs inside PowerShell from run.ps1 and was never built) and the scripts
            string exe = Path.Combine(AppDir, "Domesday.exe");
            if (!File.Exists(exe))
            {
                exe = null;
                try { string loc = System.Reflection.Assembly.GetExecutingAssembly().Location; if (!string.IsNullOrEmpty(loc) && loc.EndsWith(".exe", StringComparison.OrdinalIgnoreCase) && File.Exists(loc)) exe = loc; } catch { }
            }
            g.MyExe = exe;
            foreach (string d in ScriptDirs)
            {
                string wf = Path.Combine(AppDir, d, "editor-with-game.ps1"); if (!File.Exists(wf)) continue;
                g.Watcher = wf; string lf = Path.Combine(AppDir, d, "editor-launcher.ps1"); if (File.Exists(lf)) g.Launcher = lf;
                break;
            }
            if (g.MyExe == null) g.Why = "The game starts the editor from Domesday.exe, and there is none in " + AppDir + ". Run build.cmd in that folder, then come back.";
            else if (g.Watcher == null) g.Why = "The start-up scripts (editor-with-game.ps1) are missing from the editor's folder. Download the editor again.";
            else if (!Passable(g.MyExe) || !Passable(g.Watcher)) g.Why = "The editor's folder has a % or a quote mark in its name, and the game cannot start a program from such a folder. Move the folder, then come back.";
            g.Can = g.Why == null; g.ExeFound = g.On && File.Exists(g.Exe); g.Here = g.On && g.MyExe != null && SamePath(g.Exe, g.MyExe);
            return g;
        }

        // on: write the location file (this editor, the watcher, the start-up window); off: remove it
        public static string SetWithGame(bool on)
        {
            string br = BridgeDir(); if (br == null) throw new UserError("Manor Lords was not found on this computer");
            if (!ModInstalled()) throw new UserError(NoModHelp);
            string file = Path.Combine(br, LocationName), msg;
            try
            {
                if (on)
                {
                    WithGame g = ReadWithGame(); if (!g.Can) throw new UserError(g.Why);
                    string content = "# Written by the Domesday editor (Game link, \"Start with the game\"): where the editor is. When the game starts,\r\n" +
                        "# the mod's part \"Editor at start-up\" shows a small window and starts the editor in the background.\r\n" +
                        "# To stop that, switch it off in the editor, or delete this file.\r\n" +
                        "exe = " + g.MyExe + "\r\nwatcher = " + g.Watcher + "\r\n" + (g.Launcher != null ? "launcher = " + g.Launcher + "\r\n" : "");
                    File.WriteAllText(file, content, new UTF8Encoding(false));
                    msg = "Domesday will start with the game";
                }
                else { File.Delete(file); msg = "Domesday will no longer start with the game"; }
            }
            catch (UnauthorizedAccessException) { throw new UserError("Windows did not let Domesday change " + file); }
            catch (IOException ex) { throw new UserError("Domesday could not change " + file + ": " + ex.Message); }
            JW w = new JW(); w.Obj().P("ok", true).P("on", on).P("msg", msg).Key("status").Raw(StatusJson()).End();
            return w.ToString();
        }
        static string FirstLine(string s) { int nl = s.IndexOf('\n'); return (nl < 0 ? s : s.Substring(0, nl)).Trim(); }

        // ---- JSON value -> Lua literal ----
        public static string LuaString(string s)
        {
            StringBuilder sb = new StringBuilder("\"");
            foreach (byte b in Encoding.UTF8.GetBytes(s ?? ""))
            {
                if (b == (byte)'"') sb.Append("\\\""); else if (b == (byte)'\\') sb.Append("\\\\"); else if (b == 10) sb.Append("\\n"); else if (b == 13) sb.Append("\\r");
                else if (b < 32 || b >= 127) sb.Append('\\').Append(((int)b).ToString("000", CI)); else sb.Append((char)b);
            }
            return sb.Append('"').ToString();
        }
        public static string LuaLiteral(object o)
        {
            if (o == null) return "nil";
            if (o is bool) return (bool)o ? "true" : "false";
            if (o is string) return LuaString((string)o);
            if (o is int || o is long || o is short || o is byte) return Convert.ToInt64(o, CI).ToString(CI);
            if (o is double || o is float || o is decimal) { double d = Convert.ToDouble(o, CI); if (double.IsNaN(d) || double.IsInfinity(d)) return "nil"; if (d == Math.Floor(d) && Math.Abs(d) < 9e15) return ((long)d).ToString(CI); return d.ToString("R", CI); }
            Dictionary<string, object> dict = o as Dictionary<string, object>;
            if (dict != null) { List<string> parts = new List<string>(); foreach (KeyValuePair<string, object> kv in dict) parts.Add("[" + LuaString(kv.Key) + "] = " + LuaLiteral(kv.Value)); return "{ " + string.Join(", ", parts.ToArray()) + " }"; }
            System.Collections.IEnumerable list = o as System.Collections.IEnumerable;
            if (list != null) { List<string> parts = new List<string>(); foreach (object it in list) parts.Add(LuaLiteral(it)); return "{ " + string.Join(", ", parts.ToArray()) + " }"; }
            return LuaString(Convert.ToString(o, CI));
        }

        // Requests go through io\inbox.lua, which the game takes and deletes about four times a second. Every client
        // (this editor, game\tools\game.ps1 and any second editor) holds the named mutex below while its request is out,
        // as game.ps1 does; inside this program a lock also queues the editor's own calls (the server answers game calls
        // on worker threads). A request another client left in the inbox is never deleted: when the game has not taken it
        // within 4 s, this call gives up and sends nothing.
        public const string InboxMutexName = "DomesdayBridgeInbox";
        public const int MaxRunMs = 60000, MaxQueueMs = 10000;
        static readonly object RunLock = new object();

        public static string Run(string cmd, object args, int timeoutMs)
        {
            if (cmd == null || !Regex.IsMatch(cmd, "^[A-Za-z_][A-Za-z0-9_]*$")) throw new UserError("bad command name");
            string dir = BridgeDir(); if (dir == null || !ModInstalled()) throw new UserError(dir == null ? "Manor Lords was not found on this computer" : NoModHelp);
            if (!ReadBeat().Alive) throw new UserError("the game is not running with the mod (no heartbeat); start Manor Lords and load a save");
            timeoutMs = Math.Max(500, Math.Min(MaxRunMs, timeoutMs <= 0 ? 15000 : timeoutMs));
            int queue = Math.Min(timeoutMs, MaxQueueMs);
            if (!Monitor.TryEnter(RunLock, queue)) throw new UserError("the editor is still waiting for an earlier answer from the game; nothing was sent, try again in a moment");
            try
            {
                using (Mutex mx = new Mutex(false, InboxMutexName))
                {
                    bool own;
                    try { own = mx.WaitOne(queue); } catch (AbandonedMutexException) { own = true; }   // its holder ended without letting go: it is ours now
                    if (!own) throw new UserError("the game link is busy with another program's request (for example game.ps1); nothing was sent, try again in a moment");
                    try { return RunOwned(dir, cmd, args, timeoutMs); }
                    finally { mx.ReleaseMutex(); }
                }
            }
            finally { Monitor.Exit(RunLock); }
        }

        static string RunOwned(string dir, string cmd, object args, int timeoutMs)
        {
            string io = Path.Combine(dir, "io"); Directory.CreateDirectory(io); string inbox = Path.Combine(io, "inbox.lua");
            string id = "d" + DateTime.UtcNow.Ticks.ToString("x", CI) + "_" + Interlocked.Increment(ref seq); string outFile = Path.Combine(io, "out_" + id + ".txt");
            // this editor's answers nobody collected (their request timed out before the game got to it) are cleared away
            try { foreach (string f in Directory.GetFiles(io, "out_d*.txt")) if (File.GetLastWriteTimeUtc(f) < DateTime.UtcNow.AddMinutes(-10)) File.Delete(f); } catch { }
            for (int k = 0; k < 80 && File.Exists(inbox); k++) Thread.Sleep(50);   // let a pending request be picked up first
            if (File.Exists(inbox)) throw new UserError("another request is still waiting for the game to take it; nothing was sent, try again in a moment");
            string code = "--id:" + id + "\nreturn Bridge.json(Bridge.commands[" + LuaString(cmd) + "](" + (args == null ? "{}" : LuaLiteral(args)) + "))\n";
            string tmp = Path.Combine(io, "inbox_" + id + ".tmp"); File.WriteAllText(tmp, code, new UTF8Encoding(false));
            // File.Move never overwrites: if a client that ignores the mutex got there first, its request stays and this one is dropped
            try { File.Move(tmp, inbox); }
            catch (IOException) { try { File.Delete(tmp); } catch { } throw new UserError("another request reached the game first; nothing was sent, try again in a moment"); }
            DateTime until = DateTime.UtcNow.AddMilliseconds(timeoutMs); string text = null;
            while (DateTime.UtcNow < until) { if (File.Exists(outFile)) { text = ReadShared(outFile); if (text != null) break; } Thread.Sleep(40); }
            if (text == null)
            {
                // take the request back if the game never picked it up (only this one: the first line names it), so it cannot run later
                try { string waiting = ReadShared(inbox); if (waiting != null && FirstLine(waiting.Replace("\r", "")) == "--id:" + id) File.Delete(inbox); } catch { }
                throw new UserError("the game did not answer within " + (timeoutMs / 1000) + " s");
            }
            try { File.Delete(outFile); } catch { }
            text = text.Replace("\r", ""); int nl = text.IndexOf('\n'); string head = nl < 0 ? text : text.Substring(0, nl), rest = nl < 0 ? "" : text.Substring(nl + 1); bool ok = head.Trim() == "OK";
            string output = rest, result = null; int m = ok ? rest.LastIndexOf("\n=> ") : rest.IndexOf("\n=> ");
            if (rest.StartsWith("=> ")) { output = ""; result = rest.Substring(3); } else if (m >= 0) { output = rest.Substring(0, m); result = rest.Substring(m + 4); }
            JW w = new JW(); w.Obj().P("ok", ok).P("output", output).Key("result");
            if (result == null) w.Null();
            else { bool json = false; try { Js().DeserializeObject(result); json = result.Trim().Length > 0; } catch { } if (json) w.Raw(result.Trim()); else w.Val(result); }
            w.End(); return w.ToString();
        }

        public static string Job(string name)
        {
            if (name == null || !Regex.IsMatch(name, "^[A-Za-z0-9_\\-]+$")) throw new UserError("bad job name");
            string dir = BridgeDir(); string raw = dir == null ? null : ReadShared(Path.Combine(dir, "io", "job_" + name + ".txt"));
            JW w = new JW(); w.Obj();
            if (raw == null) { w.P("state", "none").P("text", "").Key("ageSec").Null().End(); return w.ToString(); }
            raw = raw.Replace("\r", ""); int nl = raw.IndexOf('\n'); string first = nl < 0 ? raw : raw.Substring(0, nl), text = nl < 0 ? "" : raw.Substring(nl + 1); double t; bool has = double.TryParse(first.Trim(), NumberStyles.Float, CI, out t);
            string state = text.StartsWith("DONE") ? "done" : (text.StartsWith("ERR") ? "error" : "running");
            w.P("state", state).P("text", text); if (has) w.PN("ageSec", Math.Max(0, UnixNow() - t), 1); else w.Key("ageSec").Null();
            w.End(); return w.ToString();
        }
    }

    // Combat experience lives only in the running game, so Domesday keeps it per save slot and hands it to the bridge as a Lua file.
    public static class RetinueXp
    {
        public static string AppDir; static readonly CultureInfo CI = CultureInfo.InvariantCulture;
        static string FileFor(string slot) { string safe = ""; foreach (char c in slot ?? "") if (char.IsLetterOrDigit(c) || c == '_' || c == '-') safe += c; if (safe.Length == 0) safe = "unnamed"; return Path.Combine(AppDir, "data", "retinue", safe + ".json"); }

        public static Dictionary<string, double> Load(string slot)
        {
            Dictionary<string, double> r = new Dictionary<string, double>(); string f = FileFor(slot); if (!File.Exists(f)) return r;
            try
            {
                JavaScriptSerializer js = new JavaScriptSerializer(); Dictionary<string, object> d = js.DeserializeObject(File.ReadAllText(f)) as Dictionary<string, object>;
                Dictionary<string, object> by = d != null && d.ContainsKey("byName") ? d["byName"] as Dictionary<string, object> : null;
                if (by != null) foreach (KeyValuePair<string, object> kv in by) if (kv.Value != null) r[kv.Key] = Convert.ToDouble(kv.Value, CI);
            }
            catch { }
            return r;
        }

        // returns true when the Lua copy for the game bridge could be written as well
        public static bool Save(string slot, string saveName, Dictionary<string, double> byName)
        {
            string f = FileFor(slot); Directory.CreateDirectory(Path.GetDirectoryName(f));
            JW w = new JW(); w.Obj().P("slot", slot).P("save", saveName).Key("byName").Obj(); foreach (KeyValuePair<string, double> kv in byName) w.PN(kv.Key, kv.Value, 3); w.End().End();
            File.WriteAllText(f, w.ToString(), new UTF8Encoding(false));
            return WriteLua(slot, saveName, byName);
        }
        static bool WriteLua(string slot, string saveName, Dictionary<string, double> byName)
        {
            try
            {
                string dir = GameLink.BridgeDir(); if (dir == null || !Directory.Exists(dir)) return false; string data = Path.Combine(dir, "data"); Directory.CreateDirectory(data);
                List<string> parts = new List<string>(); foreach (KeyValuePair<string, double> kv in byName) parts.Add("[" + GameLink.LuaString(kv.Key) + "] = " + Math.Round(kv.Value, 3).ToString("R", CI));
                string lua = "return { slot = " + GameLink.LuaString(slot) + ", save = " + GameLink.LuaString(saveName) + ", byName = { " + string.Join(", ", parts.ToArray()) + " } }\n";
                string target = Path.Combine(data, "retinue_xp.lua"), tmp = target + ".new"; File.WriteAllText(tmp, lua, new UTF8Encoding(false));
                try { if (File.Exists(target)) File.Delete(target); File.Move(tmp, target); } catch { File.WriteAllText(target, lua, new UTF8Encoding(false)); try { File.Delete(tmp); } catch { } }
                return true;
            }
            catch { return false; }
        }
        // a save written to a new slot keeps its retinue's experience
        public static void CopySlot(string from, string to, string saveName)
        {
            try
            {
                if (from == to) { Dictionary<string, double> same = Load(to); if (same.Count > 0) WriteLua(to, saveName, same); return; }
                Dictionary<string, double> xp = Load(from); if (xp.Count == 0) return; Save(to, saveName, xp);
            }
            catch { }
        }
    }
}
