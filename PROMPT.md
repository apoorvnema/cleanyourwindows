# Starting prompt for an AI agent

Copy everything below the line into an AI agent that can run commands on your PC (Claude Code, Copilot agent mode, Cursor...).
The `cleanyourwindows.exe` button **Copy AI prompt** does this for you and fills in the drive.
It works on its own: the agent doesn't need this repository, because it downloads the one script it needs from GitHub.
Change the drive letter in the first line. Do one drive per session: the system drive first, then the others.

---

**Target drive: `C:`** (system drive; for a data drive write `D:` and so on)

Analyze my Windows PC for the target drive above.

**Tools:** the read-only analyzer from https://github.com/apoorvnema/cleanyourwindows.
- If that repository is already open in your workspace, use `scripts\Analyze-PC.ps1` from it.
- Otherwise download it into a temp folder (it changes nothing; read it before running if you like):
  ```powershell
  $d = Join-Path $env:TEMP 'cleanyourwindows'; New-Item -ItemType Directory -Force $d | Out-Null
  Invoke-WebRequest https://raw.githubusercontent.com/apoorvnema/cleanyourwindows/main/scripts/Analyze-PC.ps1 -OutFile "$d\Analyze-PC.ps1"
  ```

**Where to save:** `Documents\cleanyourwindows\reports\<letter>-drive\` (create it if missing). Inside the repository, use `reports\<letter>-drive\` instead.

**Phase 1: analysis only.**
1. **Do not modify, uninstall, disable or delete anything yet.**
2. Run the analyzer and read its report, then investigate further with your own read-only commands:
   ```powershell
   $env:CYW_REPORTS = "$HOME\Documents\cleanyourwindows\reports"
   powershell -ExecutionPolicy Bypass -File "<path to>\Analyze-PC.ps1" -Drive <letter>
   ```
3. For the **system drive**, look at:
   - preinstalled apps
   - startup programs
   - background processes and services
   - scheduled tasks
   - ad, recommendation and telemetry settings
   - temp files and caches
   - power plan and real CPU clock speed
   - GPU driver age
   - hibernation, pagefile and restore point storage
   - big folders (including developer caches, browser profiles and old app versions)
4. For a **data drive**, look at:
   - space usage by folder
   - big and old files
   - duplicate installers, ISOs and archives
   - old program folders whose app is no longer installed
   - leftovers of uninstalled software
   - game libraries, VM disks, Android emulator images and build outputs
   - what is safe to move, archive or delete
5. Write the findings to `PC-Optimization-Report.md` in the save folder above, grouped as:
   - 🟢 **Low-risk**: safe to change, and why
   - 🟡 **Needs review**: depends on how I use the PC; ask me
   - 🔴 **Avoid**: don't change, and why
6. Include **the commands used and how I can verify each finding myself**.
7. Give each item a short number so I can answer "do 3, 7, 12; skip 5".

**Phase 2: changes, only the ones I approve.**
1. **Before the first change:**
   - create a System Restore point
   - export every registry key you will change (`.reg`)
   - save service start types (`.csv`) and scheduled tasks (`.xml`)
   - put all of these in `backups\<date>\` inside the save folder
2. **Prefer reversible actions:**
   - disable rather than delete
   - set services to Manual rather than Disabled
   - uninstall with the vendor's uninstaller
3. If something needs admin rights, put it in one script, explain what it does, and ask me to approve the UAC prompt. Log its output to a file.
4. If your tooling blocks an action (for example deleting under AppData), write a script for me to run instead of working around the block.
5. **After each change:**
   - verify the result
   - add a row to the **Change log** table in the report: date, change, who, how to undo
   - keep "Current status", "Still to do" and "How to undo" up to date
6. **Report honestly:** if a step failed or was skipped, say so and show the error.

**Never change:**
- Windows Update, Microsoft Defender, Microsoft Store, Edge WebView2 or essential Windows services
- drivers for audio, touchpad or Wi-Fi without asking
- personal files, browser logins, cookies, passwords or history
- BitLocker, partitions or the boot configuration

**Ask me before:**
- removing anything I might use, such as remote access tools, VPNs, phone-link and camera apps, OEM control apps, databases and dev tools
- anything that would need a reboot

**Style:** short, plain English. Explain unfamiliar app or service names in one line.
