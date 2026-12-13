// Domesday - the link to the running game: finds the install, installs the DomesdayBridge UE4SS mod, talks to it through files,
// and keeps the retinue's experience (which the game does not save) beside each save.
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

        public static string StatusJson()
        {
            string g = GameDir(), u = Ue4ssDir(), br = BridgeDir(); Beat b = ReadBeat();
            JW w = new JW(); w.Obj().P("found", g != null).P("dir", g).P("ue4ss", u != null && (File.Exists(Path.Combine(u, "UE4SS.dll")) || Directory.Exists(Path.Combine(u, "Mods"))))
                .P("modInstalled", br != null && File.Exists(Path.Combine(br, "Scripts", "main.lua"))).P("alive", b.Alive);
            if (b.Age >= 0) w.PN("ageSec", b.Age, 1); else w.Key("ageSec").Null();
            w.P("level", b.Alive ? b.Level : null).Key("jobs").Arr(); foreach (string j in b.Jobs) w.Val(j); w.EndArr().P("raw", b.Raw).End();
            return w.ToString();
        }

        // "Install the mod" runs the real installer, install.ps1 (hidden, -Yes, -GameDir set to the game found here), so the
        // editor and Install.cmd install exactly the same way: Scripts\*.lua and modules.txt, the player's data\ never touched,
        // mods.txt kept as mods.txt.before-domesday the first time, editor_location.txt written. UE4SS is never put in from
        // here: without ue4ss\UE4SS.dll the editor stops as before. When install.ps1 is missing or Windows will not run it,
        // the same essentials are done by InstallHere below.
        static readonly object InstallLock = new object();
        public static string Install()
        {
            if (!Monitor.TryEnter(InstallLock)) throw new UserError("an install is already running; wait for it to finish");
            try { return InstallOnce(); } finally { Monitor.Exit(InstallLock); }
        }
        static string InstallOnce()
        {
            string game = GameDir(), u = Ue4ssDir(), mods = ModsDir(); if (mods == null) throw new UserError("the Manor Lords folder was not found; set \"gameDir\" in data\\settings.json");
            if (!Directory.Exists(mods)) throw new UserError("UE4SS is not installed in the game folder (no ue4ss\\Mods folder). Run Install.cmd from the Domesday folder: it can put UE4SS in");
            string src = Path.Combine(AppDir, "game", "DomesdayBridge", "Scripts"); if (!File.Exists(Path.Combine(src, "main.lua"))) throw new UserError("the bridge scripts are missing from the Domesday folder (game\\DomesdayBridge\\Scripts)");
            string script = Path.Combine(AppDir, "install.ps1"), why;
            if (!File.Exists(script)) why = "install.ps1 is not in the Domesday folder";
            else if (!File.Exists(Path.Combine(u, "UE4SS.dll"))) why = "UE4SS is laid out differently here (no ue4ss\\UE4SS.dll), and the installer is not let near UE4SS from the editor";
            else
            {
                Proc r = RunProcess(Path.Combine(Environment.SystemDirectory, "WindowsPowerShell", "v1.0", "powershell.exe"),
                    "-NoProfile -NonInteractive -ExecutionPolicy Bypass -File \"" + script + "\" -GameDir \"" + game.TrimEnd('\\') + "\" -Yes", AppDir, 240000);
                string output = (r.Out + (r.Err.Trim().Length > 0 ? "\n" + r.Err : "")).Replace("\r", "").Trim();
                if (r.Started && output.Contains("Domesday for Manor Lords: install"))
                {
                    bool done = !r.TimedOut && r.Code == 0;
                    bool restart = Regex.IsMatch(output, "mods\\.txt:\\s+(add|switch)") || output.Contains("close it and start it again");
                    Match stop = Regex.Match(output, "STOPPED: (.*)");
                    string msg = done ? "Mod installed by install.ps1." + (restart ? " It was switched on in mods.txt; restart the game to load it." : " The scripts reload by themselves while the game runs.")
                        : r.TimedOut ? "The installer did not finish within four minutes and was stopped; see its output."
                        : "The installer stopped: " + (stop.Success ? stop.Groups[1].Value.Trim() : "exit code " + r.Code + "; see its output.");
                    JW w = new JW(); w.Obj().P("ok", done).P("msg", msg).P("via", "install.ps1").P("output", output).P("restartNeeded", restart).Key("status").Raw(StatusJson()).End();
                    return w.ToString();
                }
                why = "install.ps1 could not be run" + (r.Started ? (r.TimedOut ? " (no answer)" : " (exit code " + r.Code + ")") : " (" + r.Error + ")") + (output.Length > 0 ? ": " + FirstLine(output) : "");
            }
            return InstallHere(src, mods, why);
        }
        static string FirstLine(string s) { int nl = s.IndexOf('\n'); return (nl < 0 ? s : s.Substring(0, nl)).Trim(); }

        // the installer's essentials, for when install.ps1 cannot be used
        static string InstallHere(string src, string mods, string why)
        {
            StringBuilder log = new StringBuilder(); log.AppendLine("Installed by the editor itself: " + why + ".");
            string dst = BridgeDir(); Directory.CreateDirectory(Path.Combine(dst, "Scripts")); Directory.CreateDirectory(Path.Combine(dst, "io")); Directory.CreateDirectory(Path.Combine(dst, "data"));
            int copied = 0;
            foreach (string f in Directory.GetFiles(src))
            {
                string n = Path.GetFileName(f);
                if (!n.EndsWith(".lua", StringComparison.OrdinalIgnoreCase) && !n.Equals("modules.txt", StringComparison.OrdinalIgnoreCase)) continue;
                File.Copy(f, Path.Combine(dst, "Scripts", n), true); copied++;
            }
            log.AppendLine("Mod scripts:  " + copied + " files copied (Scripts\\*.lua and modules.txt); data\\ not touched");
            string mt = Path.Combine(mods, "mods.txt"); bool changed = false;
            string text = File.Exists(mt) ? File.ReadAllText(mt) : ""; string nlc = text.Contains("\r\n") || text.Length == 0 ? "\r\n" : "\n";
            List<string> lines = new List<string>(text.Length == 0 ? new string[0] : text.Replace("\r\n", "\n").Split('\n'));
            int at = -1; for (int i = 0; i < lines.Count; i++) if (Regex.IsMatch(lines[i], "^\\s*DomesdayBridge\\s*:")) { at = i; break; }
            if (at >= 0) { if (!Regex.IsMatch(lines[at], ":\\s*1\\s*$")) { lines[at] = "DomesdayBridge : 1"; changed = true; } }
            else
            {
                int before = -1; for (int i = 0; i < lines.Count; i++) if (lines[i].TrimStart().StartsWith("; Built-in keybinds")) { before = i; break; }
                if (before < 0) for (int i = 0; i < lines.Count; i++) if (Regex.IsMatch(lines[i], "^\\s*Keybinds\\s*:")) { before = i; break; }
                if (before < 0) { while (lines.Count > 0 && lines[lines.Count - 1].Trim().Length == 0) lines.RemoveAt(lines.Count - 1); lines.Add("DomesdayBridge : 1"); lines.Add(""); }
                else { int ins = before; while (ins > 0 && lines[ins - 1].Trim().Length == 0) ins--; lines.Insert(ins, "DomesdayBridge : 1"); }
                changed = true;
            }
            if (changed)
            {
                string bak = mt + ".before-domesday"; if (File.Exists(mt) && !File.Exists(bak)) File.Copy(mt, bak);
                File.WriteAllText(mt, string.Join(nlc, lines.ToArray()), new UTF8Encoding(false)); log.AppendLine("mods.txt:     DomesdayBridge switched on");
            }
            else log.AppendLine("mods.txt:     DomesdayBridge is already on");
            // where the editor is, so that the game starts it (the same file install.ps1 writes)
            string exe = Path.Combine(AppDir, "Domesday.exe"); if (!File.Exists(exe)) exe = System.Reflection.Assembly.GetExecutingAssembly().Location;
            string watcher = FirstExisting(Path.Combine(AppDir, "tools", "editor-with-game.ps1"), Path.Combine(AppDir, "game", "tools", "editor-with-game.ps1"));
            string launcher = FirstExisting(Path.Combine(AppDir, "tools", "editor-launcher.ps1"), Path.Combine(AppDir, "game", "tools", "editor-launcher.ps1"));
            if (watcher == null) log.AppendLine("Editor:       editor-with-game.ps1 is missing, so the game cannot start the editor (location not written)");
            else
            {
                string loc = Path.Combine(dst, "editor_location.txt");
                string content = "# Written by install.ps1: where the Domesday editor is. When the game starts, the mod shows the Domesday window\r\n" +
                    "# and starts the editor in the background. Delete this file, or switch the mod's editor feature off, to stop that.\r\n" +
                    "exe = " + exe + "\r\nwatcher = " + watcher + "\r\n" + (launcher != null ? "launcher = " + launcher + "\r\n" : "");
                if (!File.Exists(loc) || File.ReadAllText(loc) != content) { File.WriteAllText(loc, content, new UTF8Encoding(false)); log.AppendLine("Editor:       the game will start it from " + exe + " (location written)"); }
                else log.AppendLine("Editor:       location unchanged");
            }
            JW w = new JW(); w.Obj().P("ok", true).P("msg", "Bridge installed (" + copied + " script files)." + (changed ? " It was switched on in mods.txt; restart the game to load it." : " The scripts reload by themselves while the game runs."))
                .P("via", "editor").P("output", log.ToString().Trim()).P("restartNeeded", changed).Key("status").Raw(StatusJson()).End();
            return w.ToString();
        }
        static string FirstExisting(params string[] paths) { foreach (string p in paths) if (File.Exists(p)) return p; return null; }

        class Proc { public bool Started, TimedOut; public int Code = -1; public string Out = "", Err = "", Error = ""; }
        static Proc RunProcess(string file, string arguments, string dir, int timeoutMs)
        {
            Proc r = new Proc();
            System.Diagnostics.ProcessStartInfo psi = new System.Diagnostics.ProcessStartInfo(file, arguments);
            psi.UseShellExecute = false; psi.CreateNoWindow = true; psi.WorkingDirectory = dir;
            psi.RedirectStandardOutput = true; psi.RedirectStandardError = true; psi.RedirectStandardInput = true;
            try { Encoding oem = Encoding.GetEncoding(CultureInfo.CurrentCulture.TextInfo.OEMCodePage); psi.StandardOutputEncoding = oem; psi.StandardErrorEncoding = oem; } catch { }
            System.Diagnostics.Process p;
            try { p = System.Diagnostics.Process.Start(psi); } catch (Exception ex) { r.Error = ex.Message; return r; }
            using (p)
            {
                r.Started = true;
                try { p.StandardInput.Close(); } catch { }
                System.Threading.Tasks.Task<string> o = p.StandardOutput.ReadToEndAsync(), e = p.StandardError.ReadToEndAsync();
                if (!p.WaitForExit(timeoutMs)) { r.TimedOut = true; try { p.Kill(); } catch { } p.WaitForExit(5000); }
                try { r.Code = p.ExitCode; } catch { }
                if (o.Wait(5000)) r.Out = o.Result; if (e.Wait(5000)) r.Err = e.Result;
            }
            return r;
        }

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
            string dir = BridgeDir(); if (dir == null || !File.Exists(Path.Combine(dir, "Scripts", "main.lua"))) throw new UserError("the game bridge is not installed");
            if (!ReadBeat().Alive) throw new UserError("the game is not running with the bridge loaded (no heartbeat); start Manor Lords and load a save");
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
