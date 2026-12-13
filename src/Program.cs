// Domesday - entry point. No arguments: start the editor server. Otherwise: command-line tools.
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;

namespace Domesday
{
    public static class Program
    {
        public static string AppDir;

        [STAThread]
        public static int Main(string[] args)
        {
            // run as an exe: the folder it sits in. Run inside PowerShell (run.ps1, for when Smart App Control blocks a
            // fresh exe): the code lives in a temporary assembly, so the folder comes from DOMESDAY_HOME.
            string home = Environment.GetEnvironmentVariable("DOMESDAY_HOME");
            string loc = System.Reflection.Assembly.GetExecutingAssembly().Location;
            if (!string.IsNullOrEmpty(home) && File.Exists(Path.Combine(home, "web", "index.html"))) AppDir = home;
            else
            {
                AppDir = string.IsNullOrEmpty(loc) ? Environment.CurrentDirectory : Path.GetDirectoryName(loc);
                if (!File.Exists(Path.Combine(AppDir, "web", "index.html")) && File.Exists(Path.Combine(Path.GetDirectoryName(AppDir), "web", "index.html"))) AppDir = Path.GetDirectoryName(AppDir);
            }
            try
            {
                if (args.Length > 0 && args[0] == "roundtrip") return RoundTrip(args);
                if (args.Length > 0 && args[0] == "schema") return SchemaCmd(args);
                return Server.Run(args);
            }
            catch (Exception ex) { Console.Error.WriteLine("FATAL: " + ex); return 1; }
        }

        static int RoundTrip(string[] args)
        {
            if (!Oodle.Init(AppDir)) { Console.Error.WriteLine(Oodle.Error); return 2; }
            int bad = 0;
            for (int i = 1; i < args.Length; i++)
            {
                Stopwatch sw = Stopwatch.StartNew();
                try
                {
                    byte[] raw = SaveIO.ReadRaw(args[i]); long t1 = sw.ElapsedMilliseconds;
                    Document d = Gvas.Parse(raw); long t2 = sw.ElapsedMilliseconds;
                    byte[] back = Gvas.Serialize(d); long t3 = sw.ElapsedMilliseconds;
                    bool same = raw.Length == back.Length; int diff = -1;
                    if (same) for (int k = 0; k < raw.Length; k++) if (raw[k] != back[k]) { same = false; diff = k; break; }
                    int opaque = CountOpaque(d.Root);
                    Console.WriteLine((same ? "OK   " : "DIFF ") + Path.GetFileName(args[i]) + "  " + raw.Length + " bytes, class " + d.ClassName + ", root props " + d.Root.Count + ", opaque " + opaque + ", trailer " + d.Trailer.Length + "  [load " + t1 + " ms, parse " + (t2 - t1) + " ms, write " + (t3 - t2) + " ms]" + (same ? "" : "  first diff @" + diff + " len " + back.Length));
                    if (!same) bad++;
                }
                catch (Exception ex) { Console.WriteLine("FAIL " + Path.GetFileName(args[i]) + "  " + ex.Message); bad++; }
            }
            return bad;
        }

        static int CountOpaque(List<Prop> l)
        {
            int n = 0;
            foreach (Prop p in l)
            {
                if (p.Value is Opaque) n++;
                else if (p.Value is List<Prop>) n += CountOpaque((List<Prop>)p.Value);
                else if (p.Value is StructArray) foreach (List<Prop> it in ((StructArray)p.Value).Items) n += CountOpaque(it);
                else if (p.Value is MapVal) { MapVal m = (MapVal)p.Value; foreach (object k in m.Keys) if (k is List<Prop>) n += CountOpaque((List<Prop>)k); foreach (object v in m.Values) if (v is List<Prop>) n += CountOpaque((List<Prop>)v); }
            }
            return n;
        }

        static int SchemaCmd(string[] args)
        {
            if (!Oodle.Init(AppDir)) { Console.Error.WriteLine(Oodle.Error); return 2; }
            Schema s = new Schema(); int n = 0;
            for (int i = 2; i < args.Length; i++) { Document d = Gvas.Parse(SaveIO.ReadRaw(args[i])); s.Add(Path.GetFileName(args[i]), d); n++; }
            File.WriteAllText(args[1], s.Report(n));
            Console.WriteLine("schema: " + s.Ordered.Count + " distinct property paths from " + n + " files -> " + args[1]);
            return 0;
        }
    }
}
