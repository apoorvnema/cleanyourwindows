using System;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.Linq;
using System.Threading.Tasks;
using System.Windows.Forms;

namespace CleanYourWindows
{
    internal sealed class MainForm : Form
    {
        // Palette
        private static readonly Color Bg = Color.FromArgb(243, 244, 246);
        private static readonly Color Card = Color.White;
        private static readonly Color Header = Color.FromArgb(17, 24, 39);
        private static readonly Color Muted = Color.FromArgb(107, 114, 128);
        private static readonly Color Text1 = Color.FromArgb(17, 24, 39);
        private static readonly Color Blue = Color.FromArgb(37, 99, 235);
        private static readonly Color Green = Color.FromArgb(22, 163, 74);
        private static readonly Color Amber = Color.FromArgb(217, 119, 6);
        private static readonly Color Red = Color.FromArgb(220, 38, 38);
        private static readonly Color Purple = Color.FromArgb(124, 58, 237);
        private static readonly Color Slate = Color.FromArgb(71, 85, 105);
        private static readonly Color Orange = Color.FromArgb(217, 119, 87);

        private readonly Label _status = new Label();
        private readonly RichTextBox _log = new RichTextBox();
        private readonly ComboBox _drive = new ComboBox();
        private readonly Label _busy = new Label();
        private readonly ToolTip _tips = new ToolTip { AutoPopDelay = 15000, InitialDelay = 300 };
        private bool _running;
        private Button _update;
        private Updater.Release _latest;
        private readonly float _scale;
        private int S(int v) => (int)Math.Round(v * _scale);

        public MainForm()
        {
            using (var g = CreateGraphics()) _scale = Math.Max(1f, g.DpiX / 96f);
            Text = "cleanyourwindows " + Program.Version;
            Font = new Font("Segoe UI", 9.75f);
            BackColor = Bg;
            AutoScaleMode = AutoScaleMode.Dpi;
            StartPosition = FormStartPosition.CenterScreen;
            MinimumSize = new Size(S(1000), S(700));
            var wa = Screen.PrimaryScreen.WorkingArea;
            Size = new Size(Math.Min(S(1200), wa.Width - 40), Math.Min(S(880), wa.Height - 40));
            try { Icon = Icon.ExtractAssociatedIcon(Application.ExecutablePath); } catch { }

            var root = new TableLayoutPanel { Dock = DockStyle.Fill, ColumnCount = 1, RowCount = 3, BackColor = Bg };
            root.RowStyles.Add(new RowStyle(SizeType.AutoSize));
            root.RowStyles.Add(new RowStyle(SizeType.Percent, 100));
            root.RowStyles.Add(new RowStyle(SizeType.AutoSize));
            Controls.Add(root);

            root.Controls.Add(BuildHeader(), 0, 0);

            var body = new TableLayoutPanel { Dock = DockStyle.Fill, ColumnCount = 2, RowCount = 1, Padding = new Padding(14, 12, 14, 6) };
            body.ColumnStyles.Add(new ColumnStyle(SizeType.Absolute, S(500)));
            body.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 100));
            root.Controls.Add(body, 0, 1);

            var left = new FlowLayoutPanel { Dock = DockStyle.Fill, FlowDirection = FlowDirection.TopDown, WrapContents = false, AutoScroll = true, Padding = new Padding(0, 0, 8, 0) };
            body.Controls.Add(left, 0, 0);

            left.Controls.Add(CardPanel("Clean up", "Caches and empty space only. Your files, logins and games are kept.",
                Btn("Clean caches", Blue, "Temp files, crash dumps, GPU shader caches, INet cache", () => RunTool("1")),
                Btn("+ Developer caches", Blue, "Also npm, pip, yarn, Gradle, Playwright, pnpm, NuGet, Go (re-downloaded on next build)", () => RunTool("2")),
                Btn("Browser caches", Blue, "Chrome, Edge, Brave, Vivaldi, Firefox - all profiles. Closes the browsers first.", () => { if (Confirm("This closes Chrome, Edge, Brave, Vivaldi and Firefox.\nTabs come back with Ctrl+Shift+T.\n\nContinue?")) RunTool("3"); }),
                Btn("Clean everything", Green, "Caches + browser caches together (closes browsers)", () => { if (Confirm("This closes your browsers and clears all caches.\n\nContinue?")) RunTool("4"); }),
                Btn("Game launcher caches", Blue, "Steam, Epic and Ubisoft web/download caches and logs. Games and saves are never touched. Closes the launchers.", () => { if (Confirm("This closes Steam, Epic and Ubisoft Connect if they are open.\n\nContinue?")) RunTool("g"); }),
                Btn("Compact WSL disks", Purple, "Finds every WSL distro and Docker disk, trims free space, shuts WSL down and compacts the .vhdx files. Nothing inside is deleted. One admin (UAC) prompt.", () => { if (Confirm("This shuts down WSL and closes Docker Desktop, then compacts the virtual disks.\nYou'll get one admin prompt; big disks take several minutes.\n\nContinue?")) RunTool("w"); })));

            left.Controls.Add(CardPanel("Power mode", "Armoury Crate, Vantage and similar apps may switch this back.",
                Btn("Max performance", Red, "High/Ultimate Performance plan, or the 'Best performance' power mode. Use on charger.", () => RunTool("5")),
                Btn("Normal", Slate, "Balanced - recommended day to day", () => RunTool("6")),
                Btn("Max battery", Green, "Power Saver plan, or the 'Best power efficiency' power mode", () => RunTool("7"))));

            left.Controls.Add(CardPanel("Spotify auto-update", "Desktop version only. Allow it now and then for security fixes.",
                Btn("Block updates", Amber, "Write-protects Spotify's update folder", () => RunTool("8")),
                Btn("Allow updates", Slate, "Removes the block; Spotify updates on next start", () => RunTool("9"))));

            _drive.DropDownStyle = ComboBoxStyle.DropDownList;
            _drive.Width = S(92); _drive.Margin = new Padding(0, 6, 8, 6); _drive.Font = new Font("Segoe UI", 10.5f);
            foreach (var d in DriveInfo.GetDrives().Where(x => x.DriveType == DriveType.Fixed && x.IsReady))
                _drive.Items.Add(d.Name.TrimEnd('\\'));
            if (_drive.Items.Count > 0) _drive.SelectedIndex = 0;
            _tips.SetToolTip(_drive, "Drive used by Analyze and by Copy AI prompt (top right)");

            left.Controls.Add(CardPanel("Analyze a drive (read-only)", "Report of space hogs, big files, dev folders, startup apps and more.",
                _drive,
                Btn("Analyze", Purple, "Takes 1-5 minutes. Changes nothing.", () => RunAnalyze()),
                Btn("Open reports", Slate, Program.ReportsDir, () => Process.Start("explorer.exe", "\"" + Program.ReportsDir + "\""))));


            body.Controls.Add(BuildLog(), 1, 0);
            root.Controls.Add(BuildFooter(), 0, 2);

            Shown += (s, e) => { Log("Ready. Reports are saved to " + Program.ReportsDir, Muted); RefreshStatus(); CheckForUpdates(false); };
        }

        // ---------------- layout helpers ----------------
        private Control BuildHeader()
        {
            var p = new TableLayoutPanel { Dock = DockStyle.Top, AutoSize = true, BackColor = Header, ColumnCount = 3, Padding = new Padding(18, 14, 18, 14) };
            p.ColumnStyles.Add(new ColumnStyle(SizeType.AutoSize));
            p.ColumnStyles.Add(new ColumnStyle(SizeType.Percent, 100));
            p.ColumnStyles.Add(new ColumnStyle(SizeType.AutoSize));
            var titles = new FlowLayoutPanel { FlowDirection = FlowDirection.TopDown, AutoSize = true, WrapContents = false, BackColor = Header };
            titles.Controls.Add(new Label { Text = "cleanyourwindows", ForeColor = Color.White, Font = new Font("Segoe UI Semibold", 18f), AutoSize = true, Margin = new Padding(0) });
            titles.Controls.Add(new Label { Text = "Safe, reversible cleanup and tuning for Windows   v" + Program.Version, ForeColor = Color.FromArgb(156, 163, 175), AutoSize = true, Margin = new Padding(2, 0, 0, 0) });
            p.Controls.Add(titles, 0, 0);
            _status.ForeColor = Color.FromArgb(209, 213, 219); _status.Font = new Font("Consolas", 9.5f); _status.AutoSize = true;
            _status.Margin = new Padding(30, 2, 10, 0); _status.Text = "Reading status...";
            p.Controls.Add(_status, 1, 0);
            var actions = new FlowLayoutPanel { AutoSize = true, WrapContents = false, BackColor = Header, Anchor = AnchorStyles.Right, Margin = new Padding(0) };
            _update = Btn("Update", Green, "A new version is available", () => StartUpdate());
            _update.Visible = false;
            actions.Controls.Add(_update);
            actions.Controls.Add(Btn("Copy AI prompt", Orange, "Copies a self-contained AI prompt for the drive selected under 'Analyze'. Paste it into an AI agent that can run commands on this PC (Claude Code, Copilot, Cursor...). The agent downloads the analyzer from GitHub itself.", () => CopyPrompt()));
            actions.Controls.Add(Btn("Refresh", Color.FromArgb(55, 65, 81), "Refresh status", () => RefreshStatus()));
            p.Controls.Add(actions, 2, 0);
            return p;
        }

        private Control BuildLog()
        {
            var card = new Panel { Dock = DockStyle.Fill, BackColor = Color.FromArgb(15, 23, 42), Padding = new Padding(12, 10, 12, 10), Margin = new Padding(6, 4, 0, 10) };
            var title = new Label { Text = "OUTPUT", Dock = DockStyle.Top, ForeColor = Color.FromArgb(148, 163, 184), Font = new Font("Segoe UI Semibold", 8.5f), Height = 22 };
            var clear = new LinkLabel { Text = "clear", Dock = DockStyle.Right, LinkColor = Color.FromArgb(148, 163, 184), AutoSize = true };
            clear.LinkClicked += (s, e) => _log.Clear();
            title.Controls.Add(clear);
            _log.Dock = DockStyle.Fill; _log.ReadOnly = true; _log.BorderStyle = BorderStyle.None;
            _log.BackColor = Color.FromArgb(15, 23, 42); _log.ForeColor = Color.FromArgb(226, 232, 240);
            _log.Font = new Font("Consolas", 9.75f); _log.WordWrap = false; _log.DetectUrls = false;
            card.Controls.Add(_log); card.Controls.Add(title);
            return card;
        }

        private Control BuildFooter()
        {
            var p = new FlowLayoutPanel { Dock = DockStyle.Bottom, AutoSize = true, BackColor = Color.FromArgb(229, 231, 235), Padding = new Padding(16, 6, 16, 6) };
            _busy.AutoSize = true; _busy.ForeColor = Muted; _busy.Text = "Idle";
            p.Controls.Add(_busy);
            var link = new LinkLabel { Text = "github.com/apoorvnema/cleanyourwindows", AutoSize = true, Margin = new Padding(30, 0, 0, 0), LinkColor = Blue };
            link.LinkClicked += (s, e) => Process.Start("https://github.com/apoorvnema/cleanyourwindows");
            p.Controls.Add(link);
            var check = new LinkLabel { Text = "Check for updates", AutoSize = true, Margin = new Padding(30, 0, 0, 0), LinkColor = Blue };
            check.LinkClicked += (s, e) => CheckForUpdates(true);
            p.Controls.Add(check);
            p.Controls.Add(new Label { Text = "MIT License - Apoorv Nema", AutoSize = true, ForeColor = Muted, Margin = new Padding(30, 0, 0, 0) });
            return p;
        }

        private Panel CardPanel(string title, string note, params Control[] items)
        {
            var card = new TableLayoutPanel { BackColor = Card, AutoSize = true, ColumnCount = 1, Padding = new Padding(S(14), S(10), S(14), S(10)), Margin = new Padding(0, 0, 0, S(10)) };
            card.MinimumSize = new Size(S(470), 0); card.MaximumSize = new Size(S(470), 0);
            card.Controls.Add(new Label { Text = title, Font = new Font("Segoe UI Semibold", 11f), ForeColor = Text1, AutoSize = true, Margin = new Padding(0, 0, 0, 2) });
            card.Controls.Add(new Label { Text = note, ForeColor = Muted, AutoSize = true, MaximumSize = new Size(S(440), 0), Font = new Font("Segoe UI", 8.75f), Margin = new Padding(0, 0, 0, 6) });
            var row = new FlowLayoutPanel { AutoSize = true, WrapContents = true, MaximumSize = new Size(S(445), 0), Margin = new Padding(0) };
            row.Controls.AddRange(items);
            card.Controls.Add(row);
            card.Paint += (s, e) => { using (var pen = new Pen(Color.FromArgb(229, 231, 235))) e.Graphics.DrawRectangle(pen, 0, 0, card.Width - 1, card.Height - 1); };
            return card;
        }

        private Button Btn(string text, Color color, string tip, Action onClick)
        {
            var b = new Button
            {
                Text = text, FlatStyle = FlatStyle.Flat, BackColor = color, ForeColor = Color.White, Cursor = Cursors.Hand,
                Font = new Font("Segoe UI Semibold", 9.5f), AutoSize = true, MinimumSize = new Size(S(132), S(36)),
                Padding = new Padding(8, 2, 8, 2), Margin = new Padding(0, 4, 8, 4), UseVisualStyleBackColor = false
            };
            b.FlatAppearance.BorderSize = 0;
            b.FlatAppearance.MouseOverBackColor = ControlPaint.Light(color, 0.25f);
            b.FlatAppearance.MouseDownBackColor = ControlPaint.Dark(color, 0.1f);
            b.Click += (s, e) => onClick();
            if (!string.IsNullOrEmpty(tip)) _tips.SetToolTip(b, tip);
            return b;
        }

        // ---------------- actions ----------------
        private string Drive => (_drive.SelectedItem as string ?? Environment.GetEnvironmentVariable("SystemDrive") ?? "C:").TrimEnd(':');

        private void RunTool(string option) => Run("PC-Tools.ps1", option, "Running option " + option + "...", true);

        private void RunAnalyze()
        {
            Log("Analyzing drive " + Drive + ": (read-only, takes 1-5 minutes)...", Purple);
            Run("Analyze-PC.ps1", "-Drive " + Drive, "Analyzing " + Drive + ":...", true, () =>
            {
                var dir = Path.Combine(Program.ReportsDir, Drive + "-drive");
                var latest = Directory.Exists(dir) ? new DirectoryInfo(dir).GetFiles("analysis-*.md").OrderByDescending(f => f.LastWriteTime).FirstOrDefault() : null;
                if (latest != null) Process.Start("explorer.exe", "/select,\"" + latest.FullName + "\"");
            });
        }

        private void Run(string script, string args, string busyText, bool refreshAfter, Action done = null)
        {
            if (_running) { Log("Please wait, something is still running.", Amber); return; }
            _running = true; SetBusy(busyText);
            Log("> " + script + " " + args, Muted);
            var p = new Process { StartInfo = Program.PowerShell(script, args), EnableRaisingEvents = true };
            p.OutputDataReceived += (s, e) => { if (e.Data != null) BeginInvoke((Action)(() => Log(e.Data, null))); };
            p.ErrorDataReceived += (s, e) => { if (!string.IsNullOrWhiteSpace(e.Data)) BeginInvoke((Action)(() => Log(e.Data, Red))); };
            p.Exited += (s, e) => BeginInvoke((Action)(() =>
            {
                _running = false; SetBusy("Idle");
                Log(p.ExitCode == 0 ? "Done." : "Finished with exit code " + p.ExitCode, p.ExitCode == 0 ? Green : Amber);
                p.Dispose();
                done?.Invoke();
                if (refreshAfter) RefreshStatus();
            }));
            try { p.Start(); p.BeginOutputReadLine(); p.BeginErrorReadLine(); }
            catch (Exception ex) { _running = false; SetBusy("Idle"); Log("Could not start PowerShell: " + ex.Message, Red); }
        }

        private void RefreshStatus()
        {
            var p = new Process { StartInfo = Program.PowerShell("PC-Tools.ps1", "s"), EnableRaisingEvents = true };
            p.Exited += (s, e) =>
            {
                string text;
                try { text = p.StandardOutput.ReadToEnd().Trim(); } catch { text = "Status unavailable"; }
                BeginInvoke((Action)(() => { _status.Text = text.Replace("\r", ""); }));
                p.Dispose();
            };
            try { p.Start(); } catch (Exception ex) { _status.Text = "Status unavailable: " + ex.Message; }
        }

        private string PromptText()
        {
            var md = Program.ReadEmbedded("PROMPT.md");
            var cut = md.IndexOf("\n---", StringComparison.Ordinal);
            var body = cut >= 0 ? md.Substring(cut + 4).Trim() : md;
            var d = Drive + ":";
            var kind = d.Equals(Environment.GetEnvironmentVariable("SystemDrive") ?? "C:", StringComparison.OrdinalIgnoreCase) ? "system drive" : "data drive";
            body = body.Replace("**Target drive: `C:`** (system drive; for a data drive write `D:` and so on)", "**Target drive: `" + d + "`** (" + kind + ")");
            return body;
        }

        private void CopyPrompt()
        {
            Clipboard.SetText(PromptText());
            Log("AI prompt for drive " + Drive + ": copied. Paste it into an AI agent that can run commands on this PC (Claude Code, Copilot agent mode, Cursor...).", Green);
        }

        // ---------------- updates ----------------
        private void CheckForUpdates(bool manual)
        {
            if (!manual && Updater.Current == null) return; // dev build
            if (manual) Log("Checking for updates...", Muted);
            Task.Run(() => { try { return Updater.GetLatest(); } catch (Exception ex) { if (manual) BeginInvoke((Action)(() => Log("Update check failed: " + ex.Message, Amber))); return null; } })
                .ContinueWith(t => BeginInvoke((Action)(() =>
                {
                    var r = t.Result;
                    if (r == null) return;
                    if (Updater.Current == null) { Log("Development build " + Program.Version + "; the latest release is " + r.Tag + ".", Muted); return; }
                    if (!Updater.IsNewer(r)) { if (manual) Log("You have the latest version (" + Program.Version + ").", Green); return; }
                    _latest = r;
                    _update.Text = "Update to " + r.Tag;
                    _tips.SetToolTip(_update, (Updater.IsInstalled ? "Downloads and runs the new installer" : "Replaces this exe with the new version") + ", then restarts the app.");
                    _update.Visible = true;
                    Log("Version " + r.Tag + " is available (you have " + Program.Version + "). Click 'Update to " + r.Tag + "' at the top right.", Green);
                    if (manual || !Updater.AlreadyAsked(r))
                    {
                        Updater.MarkAsked(r);
                        if (MessageBox.Show(this, "cleanyourwindows " + r.Tag + " is available (you have " + Program.Version + ").\n\nUpdate now? The app restarts by itself.",
                                "cleanyourwindows update", MessageBoxButtons.YesNo, MessageBoxIcon.Information) == DialogResult.Yes)
                            StartUpdate();
                    }
                })));
        }

        private void StartUpdate()
        {
            var r = _latest;
            if (r == null) return;
            if (_running) { Log("Please wait, something is still running.", Amber); return; }
            _running = true; SetBusy("Updating to " + r.Tag + "..."); _update.Enabled = false;
            Task.Run(() =>
            {
                try
                {
                    if (Updater.Apply(r, msg => BeginInvoke((Action)(() => Log(msg, Blue)))))
                        BeginInvoke((Action)(() => Application.Exit()));
                }
                catch (Exception ex)
                {
                    BeginInvoke((Action)(() =>
                    {
                        _running = false; SetBusy("Idle"); _update.Enabled = true;
                        Log("Update failed: " + ex.Message, Red);
                        if (MessageBox.Show(this, "The update failed:\n" + ex.Message + "\n\nOpen the release page to download it yourself?", "cleanyourwindows update",
                                MessageBoxButtons.YesNo, MessageBoxIcon.Warning) == DialogResult.Yes)
                            Process.Start(r.PageUrl);
                    }));
                }
            });
        }

        // ---------------- small helpers ----------------
        private bool Confirm(string msg) => MessageBox.Show(this, msg, "cleanyourwindows", MessageBoxButtons.OKCancel, MessageBoxIcon.Question) == DialogResult.OK;

        private void SetBusy(string text)
        {
            _busy.Text = text; _busy.ForeColor = text == "Idle" ? Muted : Blue;
            UseWaitCursor = text != "Idle";
        }

        private void Log(string line, Color? color)
        {
            _log.SelectionStart = _log.TextLength; _log.SelectionLength = 0;
            _log.SelectionColor = color ?? _log.ForeColor;
            _log.AppendText(line + Environment.NewLine);
            _log.SelectionColor = _log.ForeColor;
            _log.ScrollToCaret();
        }
    }
}
