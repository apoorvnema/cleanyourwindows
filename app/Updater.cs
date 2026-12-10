// Auto-update from GitHub Releases, for both the portable exe and the installed (setup) copy.
//   Installed copy (unins000.exe next to the exe): downloads cleanyourwindows-setup.exe and runs it silently;
//     the installer closes this app, upgrades in place and starts the new version.
//   Portable copy: downloads cleanyourwindows.exe next to the current one, renames the running exe to
//     *.old (Windows allows renaming a running exe), moves the new one into place and restarts.
// Every download is checked against SHA256SUMS.txt from the same release before it is used.
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Net;
using System.Security.Cryptography;
using System.Threading;
using System.Web.Script.Serialization;
using System.Windows.Forms;

namespace CleanYourWindows
{
    internal static class Updater
    {
        internal const string Repo = "apoorvnema/cleanyourwindows";
        private const string PortableAsset = "cleanyourwindows.exe";
        private const string SetupAsset = "cleanyourwindows-setup.exe";
        private const string SumsAsset = "SHA256SUMS.txt";

        internal sealed class Release
        {
            public Version Version;
            public string Tag, PageUrl;
            public Dictionary<string, string> Assets = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
        }

        static Updater()
        {
            // .NET Framework 4.8 may default to TLS 1.0/1.1 on older Windows 10 builds; GitHub needs TLS 1.2+.
            ServicePointManager.SecurityProtocol |= SecurityProtocolType.Tls12;
        }

        internal static string ExePath => Application.ExecutablePath;
        internal static string AppDir => Path.GetDirectoryName(ExePath);
        internal static bool IsInstalled => File.Exists(Path.Combine(AppDir, "unins000.exe"));
        private static string StateDir => Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "cleanyourwindows");
        private static string AskedFile => Path.Combine(StateDir, "update-asked.txt");

        /// <summary>The running version, or null for dev/pre-release builds (those don't auto-check).</summary>
        internal static Version Current => ParseVersion(Program.Version);

        internal static Version ParseVersion(string s)
        {
            if (string.IsNullOrEmpty(s)) return null;
            s = s.Trim().TrimStart('v', 'V');
            if (s.IndexOf('-') >= 0 || s.IndexOf('+') >= 0) return null;
            return Version.TryParse(s, out var v) ? v : null;
        }

        private static WebClient Client()
        {
            var wc = new WebClient();
            wc.Headers[HttpRequestHeader.UserAgent] = "cleanyourwindows-updater";
            return wc;
        }

        /// <summary>Latest published release, or null if it can't be read. Blocking: call off the UI thread.</summary>
        internal static Release GetLatest()
        {
            string json;
            using (var wc = Client())
            {
                wc.Headers[HttpRequestHeader.Accept] = "application/vnd.github+json";
                json = wc.DownloadString("https://api.github.com/repos/" + Repo + "/releases/latest");
            }
            var root = new JavaScriptSerializer().DeserializeObject(json) as Dictionary<string, object>;
            if (root == null || !root.TryGetValue("tag_name", out var tag)) return null;
            var r = new Release { Tag = tag as string, Version = ParseVersion(tag as string) };
            if (r.Version == null) return null;
            r.PageUrl = root.TryGetValue("html_url", out var url) ? url as string : "https://github.com/" + Repo + "/releases/latest";
            if (root.TryGetValue("assets", out var assets) && assets is object[] list)
                foreach (var o in list)
                    if (o is Dictionary<string, object> a && a.TryGetValue("name", out var n) && a.TryGetValue("browser_download_url", out var u))
                        r.Assets[(string)n] = (string)u;
            return r;
        }

        internal static bool IsNewer(Release r) => r != null && Current != null && r.Version > Current;

        /// <summary>Ask about each new version once at startup; the header button stays for later.</summary>
        internal static bool AlreadyAsked(Release r)
        {
            try { return File.Exists(AskedFile) && File.ReadAllText(AskedFile).Trim() == r.Tag; } catch { return false; }
        }

        internal static void MarkAsked(Release r)
        {
            try { Directory.CreateDirectory(StateDir); File.WriteAllText(AskedFile, r.Tag); } catch { }
        }

        /// <summary>
        /// Downloads, verifies and starts the update. Returns true when the caller should exit the app now
        /// (the new version is being started). Blocking: call off the UI thread. Throws with a readable message on failure.
        /// </summary>
        internal static bool Apply(Release r, Action<string> log)
        {
            var installed = IsInstalled;
            var asset = installed ? SetupAsset : PortableAsset;
            if (!r.Assets.TryGetValue(asset, out var url)) throw new InvalidOperationException("Release " + r.Tag + " has no " + asset + ".");

            string expected = null;
            if (r.Assets.TryGetValue(SumsAsset, out var sumsUrl))
            {
                using (var wc = Client()) expected = FindHash(wc.DownloadString(sumsUrl), asset);
                if (expected == null) throw new InvalidOperationException(SumsAsset + " has no entry for " + asset + ".");
            }

            if (installed)
            {
                var tmp = Path.Combine(Path.GetTempPath(), "cleanyourwindows-setup-" + r.Version + ".exe");
                log("Downloading " + asset + " " + r.Tag + "...");
                Download(url, tmp);
                Verify(tmp, expected);
                log("Starting the installer. The app restarts by itself when it's done.");
                Process.Start(new ProcessStartInfo(tmp, "/VERYSILENT /SUPPRESSMSGBOXES /NORESTART /CLOSEAPPLICATIONS /relaunch=1") { UseShellExecute = true });
                return true;
            }

            var exe = ExePath;
            var fresh = exe + ".new";
            var old = exe + ".old";
            log("Downloading " + asset + " " + r.Tag + " next to the current exe...");
            try { Download(url, fresh); }
            catch (Exception ex) when (ex is UnauthorizedAccessException || ex.InnerException is UnauthorizedAccessException)
            {
                throw new InvalidOperationException("No permission to write to " + AppDir + ". Download the new version from the release page instead.");
            }
            try { Verify(fresh, expected); }
            catch { TryDelete(fresh); throw; }

            TryDelete(old);
            File.Move(exe, old);                 // allowed while running
            try { File.Move(fresh, exe); }
            catch { File.Move(old, exe); TryDelete(fresh); throw; }
            log("Updated to " + r.Tag + ". Restarting...");
            Process.Start(new ProcessStartInfo(exe) { UseShellExecute = true, WorkingDirectory = AppDir });
            return true;
        }

        /// <summary>Removes the *.old exe left behind by a portable update (it may still be exiting).</summary>
        internal static void CleanupAfterUpdate()
        {
            var old = ExePath + ".old";
            if (!File.Exists(old)) return;
            new Thread(() =>
            {
                for (var i = 0; i < 20 && File.Exists(old); i++)
                {
                    try { File.Delete(old); } catch { Thread.Sleep(500); }
                }
            }) { IsBackground = true }.Start();
        }

        private static void Download(string url, string path)
        {
            var part = path + ".part";
            TryDelete(part);
            using (var wc = Client()) wc.DownloadFile(url, part);
            TryDelete(path);
            File.Move(part, path);
        }

        private static string FindHash(string sums, string name)
        {
            foreach (var line in sums.Split('\n'))
            {
                var parts = line.Trim().Split(new[] { ' ', '\t', '*' }, StringSplitOptions.RemoveEmptyEntries);
                if (parts.Length == 2 && parts[1].Equals(name, StringComparison.OrdinalIgnoreCase)) return parts[0].ToLowerInvariant();
            }
            return null;
        }

        private static void Verify(string path, string expected)
        {
            if (expected == null) return;
            string actual;
            using (var sha = SHA256.Create())
            using (var f = File.OpenRead(path))
                actual = BitConverter.ToString(sha.ComputeHash(f)).Replace("-", "").ToLowerInvariant();
            if (actual != expected)
            {
                TryDelete(path);
                throw new InvalidOperationException("Checksum mismatch for the downloaded file; update cancelled.");
            }
        }

        private static void TryDelete(string path)
        {
            try { if (File.Exists(path)) File.Delete(path); } catch { }
        }
    }
}
