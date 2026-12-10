// cleanyourwindows.exe
// Double-click: opens the GUI.  With an argument (e.g. "cleanyourwindows.exe 5"): runs that PC-Tools
// option without the GUI (handy for desktop shortcuts) and prints the result if started from a console.
//
// The PowerShell scripts and PROMPT.md are embedded in this exe. On start they are written to
// %LOCALAPPDATA%\cleanyourwindows\<version>\ (internal); analysis reports go to Documents\cleanyourwindows\reports\.
using System;
using System.Diagnostics;
using System.IO;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Text;
using System.Windows.Forms;

namespace CleanYourWindows
{
    internal static class Program
    {
        internal static readonly string[] Embedded = { "PC-Tools.ps1", "Analyze-PC.ps1", "PROMPT.md" };
        internal static string WorkDir, ScriptsDir, ReportsDir, Version;

        [DllImport("kernel32.dll")] private static extern bool AttachConsole(int pid);
        [DllImport("user32.dll")] private static extern bool SetProcessDPIAware();

        [STAThread]
        private static int Main(string[] args)
        {
            try { Prepare(); }
            catch (Exception ex) { MessageBox.Show("Could not prepare files: " + ex.Message, "cleanyourwindows", MessageBoxButtons.OK, MessageBoxIcon.Error); return 1; }

            if (args.Length > 0) return RunHeadless(args[0]);

            Updater.CleanupAfterUpdate();
            if (Environment.OSVersion.Version.Major >= 6) SetProcessDPIAware();
            Application.EnableVisualStyles();
            Application.SetCompatibleTextRenderingDefault(false);
            Application.Run(new MainForm());
            return 0;
        }

        private static void Prepare()
        {
            var asm = Assembly.GetExecutingAssembly();
            Version = asm.GetCustomAttribute<AssemblyInformationalVersionAttribute>()?.InformationalVersion ?? "dev";
            var plus = Version.IndexOf('+');
            if (plus > 0) Version = Version.Substring(0, plus);

            // Scripts are internal to the app (LocalAppData, per version); only reports go to Documents.
            WorkDir = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "cleanyourwindows", Version);
            ScriptsDir = WorkDir;
            ReportsDir = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.MyDocuments), "cleanyourwindows", "reports");
            Directory.CreateDirectory(ScriptsDir);
            Directory.CreateDirectory(ReportsDir);
            foreach (var name in Embedded)
            {
                var target = Path.Combine(ScriptsDir, name);
                using (var s = asm.GetManifestResourceStream(name))
                {
                    if (s == null) throw new InvalidOperationException("Missing embedded file " + name);
                    using (var f = File.Create(target)) s.CopyTo(f);
                }
            }
        }

        internal static string ReadEmbedded(string name)
        {
            using (var s = Assembly.GetExecutingAssembly().GetManifestResourceStream(name))
            using (var r = new StreamReader(s, Encoding.UTF8)) return r.ReadToEnd();
        }

        internal static ProcessStartInfo PowerShell(string script, string arguments)
        {
            var ps = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.System), @"WindowsPowerShell\v1.0\powershell.exe");
            if (!File.Exists(ps)) ps = "powershell.exe";
            var path = Path.Combine(ScriptsDir, script).Replace("'", "''");
            var cmd = "[Console]::OutputEncoding=[Text.Encoding]::UTF8; $ProgressPreference='SilentlyContinue'; & '" + path + "' " + arguments;
            var psi = new ProcessStartInfo(ps, "-NoProfile -NonInteractive -ExecutionPolicy Bypass -Command \"" + cmd.Replace("\"", "\\\"") + "\"")
            {
                UseShellExecute = false, CreateNoWindow = true,
                RedirectStandardOutput = true, RedirectStandardError = true,
                StandardOutputEncoding = Encoding.UTF8, StandardErrorEncoding = Encoding.UTF8,
                WorkingDirectory = WorkDir
            };
            psi.EnvironmentVariables["CYW_REPORTS"] = ReportsDir;
            return psi;
        }

        private static int RunHeadless(string action)
        {
            var attached = AttachConsole(-1);
            var safe = new StringBuilder();
            foreach (var c in action) if (char.IsLetterOrDigit(c)) safe.Append(c);
            using (var p = Process.Start(PowerShell("PC-Tools.ps1", safe.ToString())))
            {
                var output = p.StandardOutput.ReadToEnd() + p.StandardError.ReadToEnd();
                p.WaitForExit();
                if (attached) Console.WriteLine(Environment.NewLine + output);
                return p.ExitCode;
            }
        }
    }
}
