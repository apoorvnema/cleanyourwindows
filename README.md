# cleanyourwindows

Simple, safe, reversible clean-up and tuning for Windows 10/11 laptops and PCs. Plain PowerShell, no installs, no admin needed for the everyday tools.

## Fastest way: download the app

1. Open **[Releases](https://github.com/apoorvnema/cleanyourwindows/releases/latest)** and download one of:
   - **`cleanyourwindows-setup.exe`**: installer. Installs for your user only (no admin), adds a Start menu entry and an optional desktop icon, and can be removed from *Settings → Apps*.
   - **`cleanyourwindows.exe`**: portable, nothing to install. Put it anywhere and double-click it.

   You don't need the source code.
2. Open it. A window opens with:
   - **Clean up**: caches, developer caches, browser caches (all profiles), everything, **game launcher caches** (Steam, Epic, Ubisoft) and **Compact WSL disks**
   - **Power mode**: max performance, normal, max battery
   - **Spotify auto-update**: block / allow
   - **Analyze a drive**: a read-only report saved to `Documents\cleanyourwindows\reports\<X>-drive\`
   - **Copy AI prompt**: copies a self-contained prompt for the selected drive. Paste it into any AI agent that can run commands on your PC (Claude Code, Copilot agent mode, Cursor...); the agent downloads the read-only analyzer from this repo by itself
   - live output, plus the current power plan, battery, free space and Spotify state
3. To use it as a shortcut without the window: `cleanyourwindows.exe 5` runs option 5 (max performance) directly.

### Updates
Both versions update themselves from this repo's GitHub Releases. When a new version is out, the app asks once and shows an **Update to vX** button at the top right; the footer also has **Check for updates**.
- **Installed**: it downloads the new `cleanyourwindows-setup.exe`, runs it silently and restarts.
- **Portable**: it downloads the new `cleanyourwindows.exe` next to the current one, swaps them and restarts. If the folder isn't writable, it offers the release page instead.

Every download is checked against the release's `SHA256SUMS.txt` before it is used.

Notes:
- The exe and installer aren't code-signed, so Windows SmartScreen may say *"Windows protected your PC"*. Click **More info → Run anyway**. You can check the file against `SHA256SUMS.txt` on the release page with `Get-FileHash .\cleanyourwindows.exe`.
- It needs .NET Framework 4.8, which is built into Windows 10 (1903 and later) and Windows 11.
- The exe contains the same scripts as this repo and unpacks them to `%LOCALAPPDATA%\cleanyourwindows\<version>\` when it starts. Only your reports go to Documents.

### Or use the scripts directly

- **`Analyze.cmd`**: a **read-only** health report for any drive (space hogs, big files, duplicates, caches, startup apps, background services, ads settings, preinstalled apps). It changes nothing.
- **`PC-Tools.cmd`**: the same actions as the app, as a text menu. It can clear caches, clear browser caches across all profiles, switch between max performance, normal and max battery, and block or allow Spotify auto-update.
- **`PROMPT.md`**: a ready-made prompt for an AI coding agent (Claude Code, Copilot, Cursor and similar). It makes the agent analyse your PC first, explain everything, change only what you approve, and keep a change log.

> Never touched by anything here: Windows Update, Microsoft Defender, Microsoft Store, Edge WebView2, core Windows services, your documents, browser logins, cookies, history and passwords.

---

## Quick start

1. **Download.** Use **Code → Download ZIP** and extract it anywhere (for example `D:\Tools\cleanyourwindows`), or `git clone` the repo.
2. **Check your PC (read-only).** Double-click **`Analyze.cmd`** and press **Enter** for the system drive (C:), or type another drive letter such as `D`.
   The report is saved to `reports\C-drive\analysis-<PC>-<date>.md`. Open it in any Markdown viewer, VS Code or Notepad.
3. **Clean up and tune.** Double-click **`PC-Tools.cmd`**:

| Key | What it does | Safe? |
|---|---|---|
| 1 | Clears temp files, crash dumps, GPU shader caches and the INet cache | Yes. Everything rebuilds by itself. Games may stutter once while shaders rebuild |
| 2 | Same as 1, plus developer caches: npm, pip, yarn, Gradle, Playwright, pnpm, NuGet, Go | Yes, but they're downloaded again the next time you build |
| 3 | Clears browser caches in **all profiles** of Chrome, Edge, Brave, Vivaldi and Firefox, and old Chrome "Snapshots" | Yes. **Closes the browser first.** Logins, cookies and history are kept |
| 4 | 1 and 3 together | |
| g | **Game launcher caches**: Steam (http/depot cache, logs, dumps, web cache), Epic (web caches, logs), Ubisoft Connect (http cache, logs). Found automatically | Yes. Games, saves and logins are never touched. **Closes the launchers first** |
| w | **Compact WSL / Docker disks**: finds every WSL distro and the Docker Desktop data disk from the registry, trims free space inside each Linux distro, runs `wsl --shutdown`, then compacts each `.vhdx` with `diskpart` | Yes, nothing inside the disks is deleted. Needs one admin (UAC) prompt; closes Docker Desktop. Big disks take a few minutes |
| 5 | **Max performance**: High/Ultimate Performance plan, or the "Best performance" power mode | Use it while plugged in |
| 6 | **Normal**: Balanced | Recommended day to day |
| 7 | **Max battery**: Power Saver, or the "Best power efficiency" power mode | CPU is slowed to save battery |
| 8 / 9 | Spotify desktop app auto-update: **block** / **allow** | Allow it now and then for security fixes |
| a | **Analyze** a drive: read-only Markdown report (same as `Analyze.cmd`) | Read-only |
| s | Status: power plan, battery, free space on every drive, Spotify | Read-only |

You can also run a single action without the menu, for example from a desktop shortcut: `PC-Tools.cmd 5`.

### If Windows blocks the script
- **"Windows protected your PC" (SmartScreen):** click *More info → Run anyway*. Do this only if you downloaded the files from this repo.
- **Files from the internet are "blocked":** right-click the ZIP → *Properties* → tick **Unblock** before extracting. Or, in PowerShell inside the folder, run `Get-ChildItem -Recurse | Unblock-File`.
- The `.cmd` launchers already use `-ExecutionPolicy Bypass` for that one run. They don't change your system's policy.

### Laptop makers' apps
ASUS Armoury Crate, Lenovo Vantage, Dell Power Manager, HP Command Center, MSI Center and similar apps switch the Windows power plan when you change *their* mode (Silent, Performance, Turbo). If option 5 or 7 doesn't stick, switch the mode in that app instead.

---

## Using it with an AI agent

1. Open this folder in your AI coding tool (Claude Code, Copilot agent mode, Cursor, Windsurf...).
2. Paste the contents of **`PROMPT.md`** or point the agent at it, and say which drive to work on (start with **C:**).
3. The agent:
   - **analyses first and changes nothing**
   - writes `reports\<X>-drive\PC-Optimization-Report.md` with *low-risk / review / avoid* sections
   - waits for your go-ahead on each change
   - creates a restore point and backups before changes
   - logs every change and how to undo it
4. Do one drive at a time: the system drive (C:) first, then the data drives (D:, E:...).

---

## Folder layout

```
cleanyourwindows/
├─ PC-Tools.cmd          one-click menu (runs scripts/PC-Tools.ps1)
├─ Analyze.cmd           read-only report for a drive (runs scripts/Analyze-PC.ps1)
├─ PROMPT.md             starting prompt for an AI agent
├─ scripts/
│  ├─ PC-Tools.ps1
│  └─ Analyze-PC.ps1
├─ app/                  cleanyourwindows.exe source (C# WinForms, .NET Framework 4.8; embeds the scripts and PROMPT.md)
├─ installer/            Inno Setup script for cleanyourwindows-setup.exe
├─ .github/workflows/    release.yml: builds the exe and the installer when a v* tag is pushed
└─ reports/              YOUR results, one folder per drive. Git-ignored, stays private
   ├─ C-drive/
   └─ D-drive/
```

`reports/` is git-ignored because it contains your computer name, username, installed software, browser-profile emails and registry backups. **Don't publish it.**

## Requirements
- Windows 10 or 11 (64-bit), with Windows PowerShell 5.1 (built in) or PowerShell 7.
- No admin rights for `PC-Tools` or `Analyze`. Run `Analyze` as admin to also see restore-point storage.

## Undo
- Caches: nothing to undo, they rebuild themselves.
- Power: pick another option, or use Settings → System → Power & battery.
- Spotify: option 9.

## Making a release (maintainers)
```
git tag v1.0.1
git push origin v1.0.1
```
GitHub Actions checks that the scripts parse in Windows PowerShell 5.1, builds `cleanyourwindows.exe` with the scripts embedded, builds `cleanyourwindows-setup.exe` with Inno Setup, smoke-tests both, and publishes a release with the exe, the installer, a scripts ZIP and SHA256 checksums. Installed and portable copies pick the new release up through their updater.

Build locally: `dotnet build app/CleanYourWindows.csproj -c Release -p:Version=1.0.0` (any .NET 6+ SDK). For the installer, copy the exe to `dist\` and run `iscc /DAppVersion=1.0.0 installer\cleanyourwindows.iss` ([Inno Setup 6](https://jrsoftware.org/isinfo.php)).

## Contributing
Issues and pull requests are welcome. Keep scripts:
- **safe by default**: caches only, never user data
- **reversible**
- **compatible with Windows PowerShell 5.1**, so no `?:`, `??` or other PowerShell 7-only syntax
- **generic**: no hard-coded usernames, drive letters or vendor-only paths without a fallback

## License
[MIT](LICENSE) © 2026 Apoorv Nema
