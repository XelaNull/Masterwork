// Domesday - local HTTP server (loopback only). Serves the web app and the JSON/binary API.
using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Net;
using System.Text;
using System.Web.Script.Serialization;

namespace Domesday
{
    // refused because the open save has unsaved edits: answered with 409, so the page can ask and send "discard": true
    public class UnsavedError : UserError { public UnsavedError(string m) : base(m) { } }

    public static class Server
    {
        static Session S; static string AppDir; static readonly CultureInfo CI = CultureInfo.InvariantCulture;
        static readonly Dictionary<string, string> Mime = new Dictionary<string, string> { { ".html", "text/html; charset=utf-8" }, { ".js", "text/javascript; charset=utf-8" }, { ".css", "text/css; charset=utf-8" }, { ".json", "application/json" }, { ".png", "image/png" }, { ".svg", "image/svg+xml" }, { ".txt", "text/plain; charset=utf-8" }, { ".md", "text/plain; charset=utf-8" }, { ".ico", "image/x-icon" } };

        public static int Run(string[] args)
        {
            AppDir = Program.AppDir; int port = 8765; bool browser = true;
            string saves = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "ManorLords", "Saved", "SaveGames");
            for (int i = 0; i < args.Length; i++) { if (args[i] == "--port" && i + 1 < args.Length) port = int.Parse(args[++i]); else if (args[i] == "--saves" && i + 1 < args.Length) saves = args[++i]; else if (args[i] == "--no-browser") browser = false; }
            Library.Dir = saves; Library.AppDir = AppDir; GameLink.AppDir = AppDir; RetinueXp.AppDir = AppDir; MapData.AppDir = AppDir;
            bool oodle = Oodle.Init(AppDir);
            HttpListener l = new HttpListener(); string url = "http://localhost:" + port + "/"; l.Prefixes.Add(url); l.Prefixes.Add("http://127.0.0.1:" + port + "/");
            try { l.Start(); } catch (Exception ex) { Console.Error.WriteLine("Could not listen on " + url + " : " + ex.Message); return 3; }
            Console.WriteLine("Domesday is running at " + url); Console.WriteLine("Saves: " + saves); Console.WriteLine(oodle ? "Oodle: " + Oodle.LoadedFrom : "Oodle: NOT FOUND - " + Oodle.Error); Console.WriteLine("Close this window to stop.");
            if (browser) { try { System.Diagnostics.Process.Start(url); } catch { } }
            // One request at a time on this thread: the open save (S) is not shared between threads. Only the calls that wait
            // on the game (/api/game/run and the /api/v1 calls built on it) go to worker threads; they touch no save state,
            // and GameLink queues them itself, so a slow game no longer holds up the map, the undo or the page itself.
            while (true)
            {
                HttpListenerContext ctx; try { ctx = l.GetContext(); } catch { break; }
                Guarded(ctx, delegate { Handle(ctx); });
            }
            return 0;
        }

        delegate void Act();
        static void Guarded(HttpListenerContext ctx, Act a)
        {
            try { a(); }
            catch (UnsavedError ue) { Send(ctx, 409, "application/json", Enc("{\"error\":" + Q(ue.Message) + ",\"unsaved\":true}")); }
            catch (UserError ue) { Send(ctx, 400, "application/json", Enc("{\"error\":" + Q(ue.Message) + "}")); }
            catch (Exception ex) { Console.Error.WriteLine(ex); try { Send(ctx, 500, "application/json", Enc("{\"error\":" + Q(ex.GetType().Name + ": " + ex.Message) + "}")); } catch { } }
        }
        static void OnWorker(HttpListenerContext ctx, Act a) { System.Threading.ThreadPool.QueueUserWorkItem(delegate { Guarded(ctx, a); }); }

        // the server-side half of the unsaved-edits guard (the page asks first, then sends "discard": true)
        static void GuardUnsaved(Req r, string doing)
        {
            if (S != null && S.Dirty && !r.Bool("discard", false))
                throw new UnsavedError("the save that is open (" + S.Slot + ") has changes that were not saved to the game; save them first, or confirm that they may be dropped before " + doing);
        }

        // HttpListener decodes %xx in the query with the system's ANSI code page; the page sends UTF-8
        static System.Collections.Specialized.NameValueCollection Query(string rawUrl)
        {
            System.Collections.Specialized.NameValueCollection q = new System.Collections.Specialized.NameValueCollection();
            int k = rawUrl == null ? -1 : rawUrl.IndexOf('?'); if (k < 0) return q;
            string s = rawUrl.Substring(k + 1); int hash = s.IndexOf('#'); if (hash >= 0) s = s.Substring(0, hash);
            foreach (string part in s.Split('&'))
            {
                if (part.Length == 0) continue; int e = part.IndexOf('=');
                if (e < 0) q.Add(null, WebUtility.UrlDecode(part)); else q.Add(WebUtility.UrlDecode(part.Substring(0, e)), WebUtility.UrlDecode(part.Substring(e + 1)));
            }
            return q;
        }

        static string Q(string s) { JW w = new JW(); w.Val(s); return w.ToString(); }
        static byte[] Enc(string s) { return Encoding.UTF8.GetBytes(s); }
        static void Send(HttpListenerContext c, int code, string type, byte[] body)
        {
            c.Response.StatusCode = code; c.Response.ContentType = type; c.Response.Headers["Cache-Control"] = "no-store"; c.Response.ContentLength64 = body.Length;
            try { c.Response.OutputStream.Write(body, 0, body.Length); c.Response.OutputStream.Close(); } catch { }
        }
        static void Json(HttpListenerContext c, string json) { Send(c, 200, "application/json", Enc(json)); }
        static void SendCached(HttpListenerContext c, string type, byte[] body)
        {
            c.Response.StatusCode = 200; c.Response.ContentType = type; c.Response.Headers["Cache-Control"] = "private, max-age=86400"; c.Response.ContentLength64 = body.Length;
            try { c.Response.OutputStream.Write(body, 0, body.Length); c.Response.OutputStream.Close(); } catch { }
        }
        static double ParseNum(string s) { double v; return double.TryParse(s, NumberStyles.Float, CI, out v) ? v : 0; }
        static string LevelArg(string level) { if (!string.IsNullOrEmpty(level)) return level; if (S != null) return Session.S(S.Doc.Root, "LevelName"); throw new UserError("no map name given"); }
        static void NeedPost(string method) { if (method != "POST") throw new UserError("this endpoint needs a POST request"); }
        static byte[] Body(HttpListenerContext c) { using (MemoryStream m = new MemoryStream()) { c.Request.InputStream.CopyTo(m); return m.ToArray(); } }
        static Req JsonBody(HttpListenerContext c)
        {
            byte[] b = Body(c); if (b.Length == 0) return new Req(null);
            JavaScriptSerializer js = new JavaScriptSerializer(); js.MaxJsonLength = int.MaxValue; return new Req(js.DeserializeObject(Encoding.UTF8.GetString(b)) as Dictionary<string, object>);
        }
        static Session Need() { if (S == null) throw new UserError("no save is open"); return S; }
        static string Meta() { JW w = new JW(); w.Obj().P("dirty", S.Dirty).P("rev", S.Rev).P("undo", S.Done.Count).P("redo", S.Undone.Count).P("slot", S.Slot).P("lastUndo", S.Done.Count > 0 ? S.Done[S.Done.Count - 1].Desc : null).P("lastRedo", S.Undone.Count > 0 ? S.Undone[S.Undone.Count - 1].Desc : null).End(); return w.ToString(); }
        static void Ok(HttpListenerContext c, string msg) { Json(c, "{\"ok\":true,\"msg\":" + Q(msg ?? "") + ",\"meta\":" + Meta() + "}"); }

        delegate string Work();
        static void Txn(HttpListenerContext c, string desc, string kind, Work work)
        {
            Session s = Need(); s.Begin(desc, kind); string msg;
            try { msg = work(); } catch { s.Abort(); throw; }
            bool changed = s.Commit(); Ok(c, changed ? s.WithReserveNote(msg ?? desc) : "Nothing changed");
        }

        // ---- the public local API, v1 (PLATFORM.md phase 3; game\PLUGINS.md "The HTTP API") ----
        // For tools outside the editor (scripts, spreadsheets, other programs on this computer). Loopback only, and
        // pages from other websites are refused above. Reads are GET; the one thing that changes anything, running a
        // plugin's own command, is a POST, and only a command a running plugin registered can be run this way.
        static readonly string[,] V1Index = {
            { "GET",  "/api/v1",                          "this list" },
            { "GET",  "/api/v1/game",                     "is the game running with the mod, and where" },
            { "GET",  "/api/v1/plugins",                  "the plugins: state, what they listen to, their commands, their log" },
            { "POST", "/api/v1/plugins/run",              "run a plugin's command: { plugin, command, args }" },
            { "GET",  "/api/v1/plugins/settings",         "the plugins' settings and what they are set to: ?plugin=popwatch (all if left out)" },
            { "POST", "/api/v1/plugins/setting",          "change a plugin's setting: { plugin, key, value } or { plugin, key, reset: true }" },
            { "GET",  "/api/v1/warehouse/timelines",      "the warehouse's timelines and which save stands where" },
            { "GET",  "/api/v1/warehouse/days",           "one snapshot a game day: ?timeline=t2 (the current one if left out)" },
            { "GET",  "/api/v1/warehouse/events",         "every event on the bus: ?timeline=" },
            { "GET",  "/api/v1/warehouse/days.csv",       "the days as CSV: ?timeline=" },
            { "GET",  "/api/v1/saves",                    "the saves on this computer" },
            { "GET",  "/api/v1/history",                  "a save's year of history: ?slot=autosave&join=1" },
            { "GET",  "/api/v1/people",                   "a save's people and the mod's journal of them: ?slot=" },
            { "GET",  "/api/v1/buildings",                "a save's buildings, their output and stock: ?slot=" },
        };
        static void V1(HttpListenerContext c, string path, string method, System.Collections.Specialized.NameValueCollection qs)
        {
            string p = path.TrimEnd('/');
            if (p != "/api/v1/plugins/run" && p != "/api/v1/plugins/setting" && method != "GET") throw new UserError("this address takes GET");
            switch (p)
            {
                case "/api/v1":
                    {
                        JW w = new JW(); w.Obj().P("ok", true).P("api", "1").P("app", "Domesday").Key("endpoints").Arr();
                        for (int i = 0; i < V1Index.GetLength(0); i++) w.Obj().P("method", V1Index[i, 0]).P("path", V1Index[i, 1]).P("what", V1Index[i, 2]).End();
                        w.EndArr().End(); Json(c, w.ToString()); return;
                    }
                case "/api/v1/game": Json(c, GameLink.StatusJson()); return;
                case "/api/v1/plugins": OnWorker(c, delegate { Json(c, GameLink.Run("plugins_status", null, 8000)); }); return;
                case "/api/v1/plugins/run":
                    NeedPost(method);
                    OnWorker(c, delegate
                    {
                        Req r = JsonBody(c); string plugin = r.Str("plugin", ""), command = r.Str("command", "");
                        if (!System.Text.RegularExpressions.Regex.IsMatch(plugin, "^[A-Za-z0-9_]+$") || !System.Text.RegularExpressions.Regex.IsMatch(command, "^[A-Za-z_][A-Za-z0-9_]*$")) throw new UserError("give plugin and command (letters, digits and _)");
                        string full = plugin + "_" + command;
                        // only a command that running plugin registered (asked of the game each time: plugins come and go)
                        string st = GameLink.Run("plugins_status", null, 8000);
                        if (!System.Text.RegularExpressions.Regex.IsMatch(st, "\"commands\":\\[[^\\]]*\"" + System.Text.RegularExpressions.Regex.Escape(full) + "\"")) throw new UserError("no running plugin " + plugin + " has a command " + command);
                        Json(c, GameLink.Run(full, r.Obj("args"), Math.Max(1000, Math.Min(30000, r.Int("timeoutMs", 15000)))));
                    });
                    return;
                case "/api/v1/plugins/settings":
                    {
                        string only = qs["plugin"];
                        if (only != null && !System.Text.RegularExpressions.Regex.IsMatch(only, "^[A-Za-z0-9_]+$")) throw new UserError("bad plugin name");
                        OnWorker(c, delegate
                        {
                            // the game lists every feature's settings; only the plugins' (module plugin_<name>) are passed on
                            string raw = GameLink.Run("settings_list", null, 8000);
                            JavaScriptSerializer js = new JavaScriptSerializer(); js.MaxJsonLength = int.MaxValue;
                            Dictionary<string, object> d = js.DeserializeObject(raw) as Dictionary<string, object>; object res, mods;
                            JW w = new JW(); w.Obj().P("ok", true).Key("plugins").Arr();
                            if (d != null && d.TryGetValue("result", out res) && res is Dictionary<string, object> && ((Dictionary<string, object>)res).TryGetValue("modules", out mods) && mods is object[])
                                foreach (object o in (object[])mods)
                                {
                                    Dictionary<string, object> m = o as Dictionary<string, object>; if (m == null) continue;
                                    string mod = Convert.ToString(m["module"], CI); if (!mod.StartsWith("plugin_")) continue;
                                    string name = mod.Substring(7); if (only != null && name != only) continue;
                                    w.Obj().P("plugin", name).Key("settings").Raw(js.Serialize(m.ContainsKey("settings") ? m["settings"] : new object[0])).End();
                                }
                            w.EndArr().End(); Json(c, w.ToString());
                        });
                        return;
                    }
                case "/api/v1/plugins/setting":
                    NeedPost(method);
                    OnWorker(c, delegate
                    {
                        Req r = JsonBody(c); string plugin = r.Str("plugin", ""), key = r.Str("key", "");
                        if (!System.Text.RegularExpressions.Regex.IsMatch(plugin, "^[A-Za-z0-9_]+$") || !System.Text.RegularExpressions.Regex.IsMatch(key, "^[A-Za-z_][A-Za-z0-9_]*$")) throw new UserError("give plugin and key");
                        Dictionary<string, object> a = new Dictionary<string, object>();
                        a["module"] = "plugin_" + plugin; a["key"] = key;          // only plugins' settings: the module is always plugin_<name>
                        if (r.Bool("reset", false)) a["reset"] = true; else a["value"] = r.Obj("value");
                        Json(c, GameLink.Run("settings_set", a, 10000));
                    });
                    return;
                case "/api/v1/warehouse/timelines": Json(c, Warehouse.TimelinesJson()); return;
                case "/api/v1/warehouse/days": Json(c, Warehouse.LinesJson("days", qs["timeline"])); return;
                case "/api/v1/warehouse/events": Json(c, Warehouse.LinesJson("events", qs["timeline"])); return;
                case "/api/v1/warehouse/days.csv": Send(c, 200, "text/csv; charset=utf-8", Enc(Warehouse.DaysCsv(qs["timeline"]))); return;
                case "/api/v1/saves": Json(c, SaveHistory.SavesJson()); return;
                case "/api/v1/history": Json(c, SaveHistory.Json(qs["slot"], qs["join"] == "1")); return;
                case "/api/v1/people": Json(c, SaveHistory.PeopleJson(qs["slot"])); return;
                case "/api/v1/buildings": Json(c, SaveHistory.BuildingsJson(qs["slot"])); return;
            }
            Send(c, 404, "application/json", Enc("{\"ok\":false,\"error\":\"no such address; GET /api/v1 lists them\"}"));
        }

        static void Handle(HttpListenerContext c)
        {
            string path = c.Request.Url.AbsolutePath; string method = c.Request.HttpMethod; System.Collections.Specialized.NameValueCollection qs = Query(c.Request.RawUrl);
            if (!path.StartsWith("/api/")) { Static(c, path); return; }
            // browsers on other origins must not be able to drive the editor
            string origin = c.Request.Headers["Origin"]; if (origin != null && !origin.StartsWith("http://localhost:") && !origin.StartsWith("http://127.0.0.1:")) { Send(c, 403, "text/plain", Enc("forbidden")); return; }
            if (path == "/api/v1" || path.StartsWith("/api/v1/")) { V1(c, path, method, qs); return; }
            switch (path)
            {
                case "/api/status": { JW w = new JW(); w.Obj().P("app", "Domesday").P("saves", Library.Dir).P("oodle", Oodle.LoadedFrom != null).P("oodleFrom", Oodle.LoadedFrom).P("oodleError", Oodle.Error).P("open", S != null); if (S != null) w.Key("meta").Raw(Meta()); w.End(); Json(c, w.ToString()); return; }
                case "/api/library": Json(c, Library.LibraryJson()); return;
                case "/api/maps": Json(c, Library.MapsJson()); return;
                case "/api/thumb": { string slot = Safe(qs["slot"]); string f = Path.Combine(Library.Dir, slot + (qs["coat"] != null ? "_coat_0.png" : ".png")); if (!File.Exists(f)) { Send(c, 404, "text/plain", Enc("none")); return; } Send(c, 200, "image/png", File.ReadAllBytes(f)); return; }
                case "/api/open": { Req r = JsonBody(c); string slot = Safe(r.Str("slot", "")); GuardUnsaved(r, "opening " + slot); S = Session.Open(Library.Dir, slot); Ok(c, "Opened " + S.Slot); return; }
                case "/api/close": { Req r = JsonBody(c); GuardUnsaved(r, "closing it"); S = null; Json(c, "{\"ok\":true}"); return; }
                case "/api/world": Json(c, Need().WorldJson()); return;
                case "/api/analysis": Json(c, Need().AnalysisJson()); return;
                case "/api/grid": { RawArray g = qs["which"] == "limits" ? Need().Limits : Need().Grid; if (g == null) { Send(c, 404, "text/plain", Enc("no grid")); return; } Send(c, 200, "application/octet-stream", g.Data); return; }
                case "/api/terrain": Send(c, 200, "application/octet-stream", Need().TerrainBytes()); return;
                case "/api/tree": Json(c, Need().TreeJson(qs["path"] ?? "", ParseInt(qs["offset"], 0), ParseInt(qs["limit"], 200))); return;
                case "/api/search": Json(c, Need().SearchJson(qs["q"], 300)); return;
                case "/api/journal": Json(c, Need().JournalJson()); return;
                // read only: each region's hunting and fishing reserve against the game's own default for the present herds and ponds
                case "/api/reserves": Json(c, Need().ReserveJson()); return;
                case "/api/schema": { string f = Path.Combine(AppDir, "data", "schema_main.txt"); Send(c, 200, "text/plain; charset=utf-8", File.Exists(f) ? File.ReadAllBytes(f) : Enc("")); return; }
                case "/api/labels":
                    {
                        string f = Path.Combine(AppDir, "data", "labels.json");
                        if (method == "POST") { byte[] b = Body(c); new JavaScriptSerializer().DeserializeObject(Encoding.UTF8.GetString(b)); File.WriteAllBytes(f, b); Json(c, "{\"ok\":true}"); return; }
                        Send(c, 200, "application/json", File.Exists(f) ? File.ReadAllBytes(f) : Enc("{}")); return;
                    }
                case "/api/mapnotes":
                    {
                        string f = Library.NotesPath(qs["level"] ?? "map");
                        if (method == "POST") { byte[] b = Body(c); JavaScriptSerializer js = new JavaScriptSerializer(); js.MaxJsonLength = int.MaxValue; js.DeserializeObject(Encoding.UTF8.GetString(b)); File.WriteAllBytes(f, b); Json(c, "{\"ok\":true}"); return; }
                        Send(c, 200, "application/json", File.Exists(f) ? File.ReadAllBytes(f) : Enc("{}")); return;
                    }
                case "/api/underlay":
                    {
                        string f = Library.NotesPath(qs["level"] ?? "map") + ".img";
                        if (method == "POST") { byte[] b = Body(c); if (b.Length == 0) { if (File.Exists(f)) File.Delete(f); } else { File.WriteAllBytes(f, b); File.WriteAllText(f + ".type", c.Request.ContentType ?? "image/png"); } Json(c, "{\"ok\":true}"); return; }
                        if (!File.Exists(f)) { Send(c, 404, "text/plain", Enc("none")); return; }
                        Send(c, 200, File.Exists(f + ".type") ? File.ReadAllText(f + ".type") : "image/png", File.ReadAllBytes(f)); return;
                    }
                case "/api/undo": { Session s = Need(); string d = s.Done.Count > 0 ? s.Done[s.Done.Count - 1].Desc : null; s.UndoOne(); Ok(c, d == null ? "Nothing to undo" : "Undid: " + d); return; }
                case "/api/redo": { Session s = Need(); string d = s.Undone.Count > 0 ? s.Undone[s.Undone.Count - 1].Desc : null; s.RedoOne(); Ok(c, d == null ? "Nothing to redo" : "Redid: " + d); return; }
                case "/api/set": { Req r = JsonBody(c); string p = r.Str("path", ""); Txn(c, r.Str("desc", "Set " + p), "edit", delegate { Need().SetPath(p, r.Obj("value")); return null; }); return; }
                case "/api/array": { Req r = JsonBody(c); string p = r.Str("path", ""); string op = r.Str("op", ""); Txn(c, r.Str("desc", op + " in " + p), "edit", delegate { Need().ArrayOp(p, op, r.Int("index", 0), r.Obj("value")); return null; }); return; }
                case "/api/paint":
                    {
                        byte[] b = Body(c); int x = ParseInt(qs["x"], 0), y = ParseInt(qs["y"], 0), w = ParseInt(qs["w"], 0), h = ParseInt(qs["h"], 0);
                        Txn(c, qs["desc"] ?? "Paint soil", "soil", delegate { Need().PaintRect(x, y, w, h, b, qs["limits"] != "0"); return null; }); return;
                    }
                case "/api/op": Op(c, JsonBody(c)); return;
                case "/api/compose": { Req r = JsonBody(c); Session s = Need(); List<double[]> atlas = Library.SitesFor(Session.S(s.Doc.Root, "LevelName")); Txn(c, "Compose home region", "compose", delegate { return s.Compose(r, atlas); }); return; }
                case "/api/foundry":
                    {
                        Req r = JsonBody(c); string tpl = Safe(r.Str("template", "")); GuardUnsaved(r, "making a new start"); S = Session.Open(Library.Dir, tpl); S.Slot = Library.NextFreeSlot();
                        List<double[]> atlas = Library.SitesFor(Session.S(S.Doc.Root, "LevelName")); StringBuilder msg = new StringBuilder();
                        if (r.Bool("reshuffle", false)) { S.Begin("Re-roll resource sites (seed " + r.Int("seed", 1) + ")", "foundry"); try { msg.Append(S.Reshuffle(atlas, r.Int("seed", 1), r.Bool("crowns", false))).Append(". "); } catch { S.Abort(); throw; } S.Commit(); if (S.ReserveNote.Length > 0) msg.Append(S.ReserveNote).Append(' '); }
                        // soil first, so that composing sees the land as it will be
                        string soil = r.Str("soil", "none");
                        if (soil != "none" && S.HomeRegion() >= 0)
                        {
                            Dictionary<string, object> d = new Dictionary<string, object>(); double[] camp = S.Camp(); d["mode"] = soil == "rich" ? "rich" : "amplify"; d["region"] = S.HomeRegion();
                            if (soil == "amplify") { d["x"] = camp[0]; d["y"] = camp[1]; d["radius"] = 52000.0; }
                            S.Begin(soil == "rich" ? "Make home region fertile" : "Sharpen soil contrast around camp", "soil"); try { msg.Append("Soil: " + S.SoilOp(new Req(d)) + ". "); } catch { S.Abort(); throw; } S.Commit();
                        }
                        if (r.Has("compose"))
                        {
                            Req cq = r.Sub("compose"); S.Begin("Compose home region", "compose"); bool failed = false;
                            try { msg.Append(S.Compose(cq, atlas)).Append(' '); } catch (UserError ue) { S.Abort(); failed = true; msg.Append("Compose skipped: " + ue.Message + " "); } catch { S.Abort(); throw; }
                            if (!failed) { S.Commit(); if (S.ReserveNote.Length > 0) msg.Append(S.ReserveNote).Append(' '); }
                        }
                        S.Unwritten = true; S.Dirty = true; Ok(c, "New charter from " + tpl + " → " + S.Slot + ". " + msg.ToString().Trim()); return;
                    }
                case "/api/export":
                    {
                        Req r = JsonBody(c); Session s = Need(); byte[] png = null; string du = r.Str("png", null);
                        if (du != null) { int k = du.IndexOf("base64,"); if (k >= 0) png = Convert.FromBase64String(du.Substring(k + 7)); }
                        Json(c, s.Export(Safe(r.Str("slot", s.Slot)), r.Str("name", Session.S(s.Doc.Root, "saveName")), r.Bool("overwrite", false), png, r.Bool("touchDate", true), AppDir)); return;
                    }
                case "/api/reveal": { try { System.Diagnostics.Process.Start("explorer.exe", "\"" + Library.Dir + "\""); } catch { } Json(c, "{\"ok\":true}"); return; }
                case "/api/selfcheck": Json(c, Need().SelfCheckJson()); return;
                case "/api/placecheck": Json(c, Need().PlaceCheckJson(ParseNum(qs["x"]), ParseNum(qs["y"]))); return;
                // ---- map data surveyed from the running game ----
                case "/api/mapdata": Json(c, MapData.MapDataJson(LevelArg(qs["level"]))); return;
                case "/api/mapheight": { byte[] hb = MapData.HeightBytes(LevelArg(qs["level"])); if (hb == null) { Send(c, 404, "text/plain", Enc("no heights")); return; } Send(c, 200, "application/octet-stream", hb); return; }
                case "/api/maptile": { string f = MapData.TilePath(LevelArg(qs["level"]), ParseInt(qs["z"], 0), ParseInt(qs["x"], 0), ParseInt(qs["y"], 0)); if (!File.Exists(f)) { Send(c, 404, "text/plain", Enc("no tile")); return; } SendCached(c, "image/jpeg", File.ReadAllBytes(f)); return; }
                // ---- the mod's warehouse (PLATFORM.md phase 2): read only ----
                case "/api/warehouse/timelines": Json(c, Warehouse.TimelinesJson()); return;
                case "/api/warehouse/days": Json(c, Warehouse.LinesJson("days", qs["timeline"])); return;
                case "/api/warehouse/events": Json(c, Warehouse.LinesJson("events", qs["timeline"])); return;
                case "/api/history/saves": Json(c, SaveHistory.SavesJson()); return;
                case "/api/buildings": Json(c, SaveHistory.BuildingsJson(qs["slot"])); return;
                case "/api/people":Json(c, SaveHistory.PeopleJson(qs["slot"])); return;
                case "/api/history":Json(c, SaveHistory.Json(qs["slot"], qs["join"] == "1")); return;
                case "/api/warehouse/days.csv":
                    {
                        byte[] csv = Enc(Warehouse.DaysCsv(qs["timeline"]));
                        c.Response.Headers["Content-Disposition"] = "attachment; filename=\"domesday-annals-" + (qs["timeline"] ?? "current") + ".csv\"";
                        Send(c, 200, "text/csv; charset=utf-8", csv); return;
                    }
                // ---- the game itself ----
                case "/api/game/status": Json(c, GameLink.StatusJson()); return;
                // "Start with the game": writes or removes editor_location.txt in the mod's folder and nothing else. The editor
                // does not install the mod (there was an /api/game/install until 2026-12-13): the mod has its own Install.cmd.
                case "/api/game/startwithgame": { NeedPost(method); Req r = JsonBody(c); if (!r.Has("on")) throw new UserError("say \"on\": true or false"); Json(c, GameLink.SetWithGame(r.Bool("on", false))); return; }
                case "/api/game/run": NeedPost(method); OnWorker(c, delegate { Req r = JsonBody(c); Json(c, GameLink.Run(r.Str("cmd", null), r.Obj("args"), r.Int("timeoutMs", 15000))); }); return;
                case "/api/game/job": Json(c, GameLink.Job(qs["name"])); return;
                case "/api/game/import":
                    {
                        NeedPost(method); Req r = JsonBody(c); string lv = r.Str("level", null);
                        if (string.IsNullOrEmpty(lv)) lv = GameLink.LiveLevel() ?? (S != null ? Session.S(S.Doc.Root, "LevelName") : null);
                        Json(c, MapData.Import(lv)); return;
                    }
            }
            Send(c, 404, "application/json", Enc("{\"error\":\"unknown endpoint\"}"));
        }

        static void Op(HttpListenerContext c, Req r)
        {
            Session s = Need(); string t = r.Str("type", "");
            switch (t)
            {
                case "moveNode": Txn(c, "Move " + NodeName(s, r.Int("i", -1)), "node", delegate { s.MoveNode(r.Int("i", -1), r.Num("x", 0), r.Num("y", 0)); return null; }); return;
                case "swapNodes": Txn(c, "Swap " + NodeName(s, r.Int("a", -1)) + " and " + NodeName(s, r.Int("b", -1)), "node", delegate { s.SwapNodes(r.Int("a", -1), r.Int("b", -1)); return null; }); return;
                case "setRich": Txn(c, (r.Bool("rich", true) ? "Crown " : "Uncrown ") + NodeName(s, r.Int("i", -1)), "node", delegate { s.SetNodeRich(r.Int("i", -1), r.Bool("rich", true), r.Bool("syncTag", true)); return null; }); return;
                case "setAmount": Txn(c, "Set stock of " + NodeName(s, r.Int("i", -1)) + " to " + r.Int("amount", 0), "node", delegate { s.SetNodeAmount(r.Int("i", -1), r.Int("amount", 0)); return null; }); return;
                case "cloneNode": Txn(c, "Copy " + NodeName(s, r.Int("i", -1)), "node", delegate { int n = s.CloneNode(r.Int("i", -1), r.Num("x", 0), r.Num("y", 0)); return "Copied as node " + n; }); return;
                case "deleteNode": Txn(c, "Delete " + NodeName(s, r.Int("i", -1)), "node", delegate { s.DeleteNode(r.Int("i", -1)); return null; }); return;
                case "moveBuilding": Txn(c, "Move building " + r.Int("i", -1), "building", delegate { s.MoveBuilding(r.Int("i", -1), r.Num("x", 0), r.Num("y", 0)); return null; }); return;
                case "deleteBuilding": Txn(c, "Delete building " + r.Int("i", -1), "building", delegate { s.DeleteBuilding(r.Int("i", -1)); return null; }); return;
                case "setGood": Txn(c, "Set good #" + r.Int("good", 0) + " to " + r.Int("amt", 0) + " in building " + r.Int("building", -1), "goods", delegate { s.SetGood(r.Int("building", -1), r.Int("good", 0), r.Int("amt", 0)); return null; }); return;
                case "regionTags": { List<string> tags = new List<string>(); foreach (object o in r.Arr("tags")) tags.Add(Convert.ToString(o, CI)); Txn(c, "Set strengths of region " + r.Int("i", -1), "region", delegate { s.SetRegionTags(r.Int("i", -1), tags); return null; }); return; }
                case "renameRegion": Txn(c, "Rename region to " + r.Str("name", ""), "region", delegate { s.RenameRegion(r.Int("i", -1), r.Str("name", "")); return null; }); return;
                case "setDate": Txn(c, "Set date to day " + r.Int("day", 1) + ", year " + r.Int("year", 1), "calendar", delegate { s.SetDate(r.Int("day", 1), r.Int("year", 1), r.Str("mode", "calendar")); return null; }); return;
                case "soil": Txn(c, "Soil: " + r.Str("mode", ""), "soil", delegate { return "Soil changed on " + s.SoilOp(r); }); return;
                case "reshuffle": { List<double[]> atlas = Library.SitesFor(Session.S(s.Doc.Root, "LevelName")); Txn(c, "Re-roll resource sites (seed " + r.Int("seed", 1) + ")", "foundry", delegate { return s.Reshuffle(atlas, r.Int("seed", 1), r.Bool("crowns", false)); }); return; }
                case "addNode":
                    {
                        // "type" already names the operation, so the kind of node travels as "kind" (aliases: nodeType, resource)
                        string kind = r.Str("kind", r.Str("nodeType", r.Str("resource", "")));
                        Txn(c, "Add " + (r.Bool("rich", false) ? "rich " : "") + kind, "node", delegate { return s.AddNode(kind, r.Num("x", 0), r.Num("y", 0), r.Bool("rich", false), r.Bool("force", false)); }); return;
                    }
                case "addBandits": Txn(c, "Add bandit camp", "army", delegate { return s.AddBandits(r.Num("x", 0), r.Num("y", 0), r.Int("size", 0), r.Bool("force", false)); }); return;
                case "moveSquad": Txn(c, "Move " + s.SquadLabel(r.Int("i", -1)), "army", delegate { s.MoveSquad(r.Int("i", -1), r.Num("x", 0), r.Num("y", 0)); return null; }); return;
                case "deleteSquad": Txn(c, "Delete " + s.SquadLabel(r.Int("i", -1)), "army", delegate { s.DeleteSquad(r.Int("i", -1)); return null; }); return;
                case "setSquadSize": Txn(c, "Resize " + s.SquadLabel(r.Int("i", -1)) + " to " + r.Int("size", 1), "army", delegate { return s.SetSquadSize(r.Int("i", -1), r.Int("size", 1)); }); return;
                case "resizePond": Txn(c, "Resize pond of " + NodeName(s, r.Int("i", -1)), "node", delegate { return s.ResizePond(r.Int("i", -1), r.Num("radius", 3000)); }); return;
                case "setUnit": Txn(c, "Edit unit " + r.Int("i", -1), "army", delegate { return s.SetUnit(r.Int("i", -1), r); }); return;
                case "setReserveDefault": Txn(c, "Set the " + s.ReserveLabel(r.Int("region", -1), r.Int("product", 0), r.Int("key", 0)) + " to the game's default", "region", delegate { return s.SetReserveDefault(r.Int("region", -1), r.Int("product", 0), r.Int("key", 0)); }); return;
                case "setRetinueXp": Ok(c, s.SetRetinueXp(r)); return;   // kept beside the save, not in it: no undo entry
            }
            throw new UserError("unknown operation '" + t + "'");
        }
        static string NodeName(Session s, int i) { List<List<Prop>> n = s.Nodes; if (i < 0 || i >= n.Count) return "node " + i; string t = Session.S(n[i], "nodeType"); int k = t.IndexOf("::"); if (k >= 0) t = t.Substring(k + 2); int r = s.NodeRegion(n[i]); return t + (r >= 0 ? " in " + Session.S(s.Regions[r], "CustomName") : ""); }
        static int ParseInt(string s, int def) { int v; return int.TryParse(s, NumberStyles.Integer, CI, out v) ? v : def; }
        static string Safe(string slot) { if (string.IsNullOrEmpty(slot)) throw new UserError("no slot given"); foreach (char ch in slot) if (!(char.IsLetterOrDigit(ch) || ch == '_' || ch == '-')) throw new UserError("bad slot name"); return slot; }

        static void Static(HttpListenerContext c, string path)
        {
            if (path == "/") path = "/index.html"; string root = Path.GetFullPath(Path.Combine(AppDir, "web")); string f = Path.GetFullPath(Path.Combine(root, path.TrimStart('/').Replace('/', Path.DirectorySeparatorChar)));
            if (!f.StartsWith(root, StringComparison.OrdinalIgnoreCase) || !File.Exists(f)) { Send(c, 404, "text/plain", Enc("not found")); return; }
            string mt; if (!Mime.TryGetValue(Path.GetExtension(f).ToLowerInvariant(), out mt)) mt = "application/octet-stream"; Send(c, 200, mt, File.ReadAllBytes(f));
        }
    }
}
