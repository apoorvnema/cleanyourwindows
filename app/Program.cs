// cleanyourwindows.exe - single-file launcher.
// The PowerShell scripts are embedded in this exe. On start they are written to
// %LOCALAPPDATA%\cleanyourwindows\<version>\ and the PC-Tools menu is opened in this console.
// Analysis reports are saved to Documents\cleanyourwindows\reports\<X>-drive\.
//
//   cleanyourwindows.exe        open the menu
//   cleanyourwindows.exe 5      run one menu option directly (e.g. 5 = max performance)
using System;
using System.Diagnostics;
using System.IO;
using System.Reflection;
using System.Text;

internal static class Program
{
    private static readonly string[] Scripts = { "PC-Tools.ps1", "Analyze-PC.ps1" };

    private static int Main(string[] args)
    {
        try
        {
            Console.Title = "cleanyourwindows";
            var asm = Assembly.GetExecutingAssembly();
            var version = asm.GetCustomAttribute<AssemblyInformationalVersionAttribute>()?.InformationalVersion ?? "dev";
            var plus = version.IndexOf('+');
            if (plus > 0) version = version.Substring(0, plus);

            var dir = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "cleanyourwindows", version);
            Directory.CreateDirectory(dir);
            foreach (var name in Scripts)
            {
                using (var s = asm.GetManifestResourceStream(name))
                {
                    if (s == null) throw new InvalidOperationException("Missing embedded script " + name);
                    using (var f = File.Create(Path.Combine(dir, name))) s.CopyTo(f);
                }
            }

            var reports = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.MyDocuments), "cleanyourwindows", "reports");
            var ps = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.System), @"WindowsPowerShell\v1.0\powershell.exe");
            if (!File.Exists(ps)) ps = "powershell.exe";

            var arguments = new StringBuilder();
            arguments.Append("-NoProfile -ExecutionPolicy Bypass -File \"").Append(Path.Combine(dir, "PC-Tools.ps1")).Append('"');
            if (args.Length > 0) arguments.Append(' ').Append(args[0].Replace("\"", ""));

            var psi = new ProcessStartInfo(ps, arguments.ToString()) { UseShellExecute = false };
            psi.EnvironmentVariables["CYW_REPORTS"] = reports;
            psi.EnvironmentVariables["CYW_OPEN_REPORT"] = "1";

            Console.WriteLine("cleanyourwindows " + version + "  -  reports: " + reports);
            using (var p = Process.Start(psi))
            {
                p.WaitForExit();
                return p.ExitCode;
            }
        }
        catch (Exception ex)
        {
            Console.ForegroundColor = ConsoleColor.Red;
            Console.WriteLine("cleanyourwindows failed: " + ex.Message);
            Console.ResetColor();
            Console.WriteLine("Press Enter to close.");
            Console.ReadLine();
            return 1;
        }
    }
}
