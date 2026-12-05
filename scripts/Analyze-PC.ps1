<#
  cleanyourwindows - Analyze-PC  (READ-ONLY: changes nothing)
  Writes a Markdown report for one drive to  reports\<X>-drive\analysis-<COMPUTER>-<date>.md

  powershell -ExecutionPolicy Bypass -File scripts\Analyze-PC.ps1              # system drive (C:), full PC checks
  powershell -ExecutionPolicy Bypass -File scripts\Analyze-PC.ps1 -Drive D     # data drive: space only
  Options: -BigFileMB 500 (big-file threshold)

  For the system drive it also lists startup apps, non-Microsoft services and tasks, ad settings,
  common preinstalled apps, caches and power settings. Run as admin for a few extra details
  (restore point storage); everything else works as a normal user.
#>
param([string]$Drive = $env:SystemDrive, [int]$BigFileMB = 500)

$ErrorActionPreference = 'SilentlyContinue'
$Drive = $Drive.TrimEnd(':', '\').ToUpper(); $Root = "${Drive}:\"
if (-not (Test-Path $Root)) { Write-Error "Drive $Root not found"; exit 1 }
$IsSystem = ($Root -eq ($env:SystemDrive.TrimEnd('\') + '\'))
# Reports go to <repo>\reports, or to $env:CYW_REPORTS when set (the .exe uses Documents\cleanyourwindows\reports)
$ReportsRoot = if ($env:CYW_REPORTS) { $env:CYW_REPORTS } else { Join-Path (Split-Path -Parent $PSScriptRoot) 'reports' }
$OutDir = Join-Path $ReportsRoot "$Drive-drive"; New-Item -ItemType Directory -Force $OutDir | Out-Null
$Out = Join-Path $OutDir ("analysis-{0}-{1:yyyy-MM-dd}.md" -f $env:COMPUTERNAME, (Get-Date))
$md = New-Object System.Collections.Generic.List[string]
function Add([string]$s = '') { $md.Add($s) }
function GB($b) { '{0:N1} GB' -f ($b / 1GB) }
function Table($rows, [string[]]$cols) {
  if (-not $rows) { Add '_None found._'; Add; return }
  Add ('| ' + ($cols -join ' | ') + ' |'); Add ('|' + ('---|' * $cols.Count))
  foreach ($r in $rows) { Add ('| ' + (($cols | ForEach-Object { ("$($r.$_)" -replace '\|', '/' -replace '\r?\n', ' ') }) -join ' | ') + ' |') }
  Add
}
# FolderBytes: for small folders only; the drive itself is scanned once below
function FolderBytes($p) { (Get-ChildItem -LiteralPath $p -Recurse -Force -File -EA 0 | Measure-Object Length -Sum).Sum }
function Step($t) { Write-Host "  $t..." -ForegroundColor DarkGray }

Write-Host "Analyzing $Root (read-only)" -ForegroundColor Cyan
$os = Get-CimInstance Win32_OperatingSystem; $cs = Get-CimInstance Win32_ComputerSystem
$cpu = Get-CimInstance Win32_Processor | Select-Object -First 1
Add "# PC analysis: $Root on $env:COMPUTERNAME"; Add
Add ("Generated {0:yyyy-MM-dd HH:mm} by ``scripts/Analyze-PC.ps1`` (read-only). Nothing was changed." -f (Get-Date)); Add
Add '## System'; Add
Add "- **Model:** $($cs.Manufacturer) $($cs.Model)"
Add "- **Windows:** $($os.Caption) build $($os.BuildNumber)"
Add "- **CPU:** $($cpu.Name.Trim()) ($($cpu.NumberOfCores) cores / $($cpu.NumberOfLogicalProcessors) threads)"
Add ("- **RAM:** {0} total, {1} free now" -f (GB $cs.TotalPhysicalMemory), (GB ($os.FreePhysicalMemory * 1KB)))
Get-CimInstance Win32_VideoController | ForEach-Object { Add "- **GPU:** $($_.Name), driver $($_.DriverVersion) ($('{0:yyyy-MM-dd}' -f $_.DriverDate))" }
Add "- **Power plan:** $(((powercfg /getactivescheme) -replace '.*\(|\).*', ''))"
Add ("- **Last boot:** {0:yyyy-MM-dd HH:mm}" -f $os.LastBootUpTime); Add

# ---------------- Drive space (one fast pass over the whole drive) ----------------
Step 'Drive space'
$ld = Get-CimInstance Win32_LogicalDisk -Filter "DeviceID='${Drive}:'"
Add "## Drive $Root"; Add
if ($ld -and $ld.Size) { Add ("- **Size:** {0}, **free:** {1} ({2:N0}%), file system {3}" -f (GB $ld.Size), (GB $ld.FreeSpace), (100 * $ld.FreeSpace / $ld.Size), $ld.FileSystem) }
$disk = Get-Partition -DriveLetter $Drive | Get-Disk
if ($disk) { $pd = Get-PhysicalDisk | Where-Object DeviceId -eq $disk.Number; Add "- **Disk:** $($disk.FriendlyName) ($($pd.MediaType), $($pd.BusType))" }
Add

Step 'Scanning every file once (a few minutes on big drives)'
# Manual walk: skips junctions/symlinks (no loops, no double counting) and folders we can't read.
$top = @{}; $sub = @{}; $devDirs = @{}; $big = New-Object System.Collections.Generic.List[object]; $dupCand = @{}
$subRoots = @(); if ($IsSystem) { $subRoots = @(($env:USERPROFILE.TrimEnd('\') + '\'), ($env:LOCALAPPDATA.TrimEnd('\') + '\')) }
$devNames = @('node_modules', '.terraform', '.next', '.venv', 'venv', '.gradle', '.pnpm-store', '__pycache__', '.nuget')
$dupExt = @('.iso', '.exe', '.msi', '.zip', '.rar', '.7z', '.img', '.vhd', '.vhdx', '.apk')
$skip = '^' + [regex]::Escape($Root) + '(Windows\WinSxS|System Volume Information)'
$stack = New-Object System.Collections.Generic.Stack[System.IO.DirectoryInfo]
$stack.Push((New-Object System.IO.DirectoryInfo $Root)); $count = 0
while ($stack.Count) {
  $dir = $stack.Pop()
  if ($dir.FullName -match $skip) { continue }
  try { $items = $dir.GetFileSystemInfos() } catch { continue }
  foreach ($i in $items) {
    if ($i -is [System.IO.DirectoryInfo]) {
      if (-not ($i.Attributes -band [IO.FileAttributes]::ReparsePoint)) { $stack.Push($i) }
      continue
    }
    $len = $i.Length; $path = $i.FullName; $count++
    if (($count % 50000) -eq 0) { Write-Host "    $count files..." -ForegroundColor DarkGray }
    $rel = $path.Substring($Root.Length); $cut = $rel.IndexOf('\')
    $key = if ($cut -gt 0) { $Root + $rel.Substring(0, $cut) } else { '(files in root)' }
    $top[$key] += $len
    foreach ($sr in $subRoots) {
      if ($path.StartsWith($sr, [StringComparison]::OrdinalIgnoreCase)) {
        $r2 = $path.Substring($sr.Length); $c2 = $r2.IndexOf('\')
        if ($c2 -gt 0) { $sub[$sr + $r2.Substring(0, $c2)] += $len }
      }
    }
    # Installed apps ship their own node_modules (Electron "resources\app"): those are NOT rebuildable
    if ($path -notmatch '\\resources\\app(\.asar\.unpacked)?\\|\\Program Files|\\AppData\\|\\WindowsApps\\') { foreach ($dn in $devNames) {
      $m = $path.IndexOf("\$dn\", [StringComparison]::OrdinalIgnoreCase)
      if ($m -gt 0) { $devDirs[$path.Substring(0, $m + $dn.Length + 1)] += $len; break }
    } }
    if ($len -gt ($BigFileMB * 1MB)) { $big.Add($i) }
    if ($len -gt 100MB -and $dupExt -contains $i.Extension.ToLower() -and $path -notmatch '\(Windows|Program Files|Program Files \(x86\)|ProgramData|WindowsApps|node_modules|\.terraform)\') {
      $k = "$($i.Name)|$len"; if (-not $dupCand[$k]) { $dupCand[$k] = New-Object System.Collections.Generic.List[string] }; $dupCand[$k].Add($i.DirectoryName)
    }
  }
}
Add "_Scanned $count files._"; Add
function SizeTable($h, $n, $label) {
  Table ($h.GetEnumerator() | Sort-Object Value -Descending | Select-Object -First $n | ForEach-Object { [pscustomobject]@{ $label = $_.Key; Size = (GB $_.Value) } }) $label, 'Size'
}
Add '### Largest top-level folders'; Add
SizeTable $top 15 'Folder'
Add '### Files in the drive root'; Add
Table (Get-ChildItem -LiteralPath $Root -Force -File | Sort-Object Length -Descending | Select-Object -First 10 | ForEach-Object { [pscustomobject]@{ File = $_.Name; Size = (GB $_.Length); Note = $(switch ($_.Name) { 'hiberfil.sys' { 'Hibernation/Fast Startup. `powercfg /h off` removes it (lose hibernate)' } 'pagefile.sys' { 'Virtual memory. Leave system-managed' } 'swapfile.sys' { 'Used by Store apps. Leave it' } default { '' } }) } }) 'File', 'Size', 'Note'
if ($IsSystem) {
  Add '### Largest folders in your user profile and AppData\Local'; Add
  SizeTable $sub 20 'Folder'
}
Add "### Files over $BigFileMB MB (top 40)"; Add
Table ($big | Sort-Object Length -Descending | Select-Object -First 40 | ForEach-Object { [pscustomobject]@{ File = $_.FullName; Size = (GB $_.Length); Modified = ('{0:yyyy-MM-dd}' -f $_.LastWriteTime) } }) 'File', 'Size', 'Modified'
Add '### Developer folders that can be rebuilt (node_modules, .terraform, .next, venv...)'; Add
Add 'Deleting one is safe if you can reinstall (`npm/pnpm install`, `terraform init`, `pip install -r ...`). Projects you no longer work on are the best candidates.'; Add
$devTotal = ($devDirs.Values | Measure-Object -Sum).Sum
Add ("_Total: {0} in {1} folders. Largest 25:_" -f (GB $devTotal), $devDirs.Count); Add
SizeTable $devDirs 25 'Folder'
Add '### Same file name + size in more than one place (installers, archives, disk images over 100 MB)'; Add
Table ($dupCand.GetEnumerator() | Where-Object { $_.Value.Count -gt 1 } | ForEach-Object { $n, $l = $_.Key.Split('|'); [pscustomobject]@{ File = $n; Copies = $_.Value.Count; Each = (GB ([long]$l)); Where = ($_.Value -join '; ') } } | Sort-Object Each -Descending) 'File', 'Copies', 'Each', 'Where'

if ($IsSystem) {
  # ---------------- Caches ----------------
  Step 'Caches'
  $L = $env:LOCALAPPDATA; $U = $env:USERPROFILE
  $caches = @(
    @('Temp (user)', $env:TEMP), @('Temp (Windows, admin)', "$env:windir\Temp"), @('Crash dumps', "$L\CrashDumps"),
    @('NVIDIA shader cache', "$L\NVIDIA\DXCache"), @('D3D shader cache', "$L\D3DSCache"), @('INetCache', "$L\Microsoft\Windows\INetCache"),
    @('Windows Update download cache (admin, use Disk Cleanup)', "$env:windir\SoftwareDistribution\Download"),
    @('npm cache', "$L\npm-cache"), @('pip cache', "$L\pip\cache"), @('Gradle caches', "$U\.gradle\caches"),
    @('Playwright browsers', "$L\ms-playwright"), @('pnpm store', "$L\pnpm\store"), @('NuGet cache', "$U\.nuget\packages")
  )
  $crows = foreach ($c in $caches) { if (Test-Path $c[1]) { [pscustomobject]@{ Cache = $c[0]; Path = $c[1]; Size = (GB (FolderBytes $c[1])) } } }
  foreach ($b in @(@('Chrome', "$L\Google\Chrome\User Data"), @('Edge', "$L\Microsoft\Edge\User Data"), @('Brave', "$L\BraveSoftware\Brave-Browser\User Data"))) {
    if (-not (Test-Path $b[1])) { continue }
    $profiles = Get-ChildItem $b[1] -Directory | Where-Object { $_.Name -eq 'Default' -or $_.Name -like 'Profile *' }
    $sum = 0; foreach ($p in $profiles) { foreach ($s in 'Cache', 'Code Cache', 'GPUCache', 'Service Worker\CacheStorage') { $sum += FolderBytes (Join-Path $p.FullName $s) } }
    $crows = @($crows) + [pscustomobject]@{ Cache = "$($b[0]) caches ($(@($profiles).Count) profiles)"; Path = $b[1]; Size = (GB $sum) }
  }
  Add '## Caches (safe to clear with PC-Tools.cmd)'; Add
  Table $crows 'Cache', 'Size', 'Path'

  # ---------------- Startup ----------------
  Step 'Startup apps'
  $approved = @{}
  foreach ($k in 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run', 'HKLM:\Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run',
                 'HKLM:\Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run32', 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\StartupFolder') {
    $p = Get-ItemProperty $k; if ($p) { $p.PSObject.Properties | Where-Object Name -notlike 'PS*' | ForEach-Object { $approved[$_.Name] = $_.Value[0] } }
  }
  $st = foreach ($k in 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run', 'HKLM:\Software\Microsoft\Windows\CurrentVersion\Run', 'HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Run') {
    $p = Get-ItemProperty $k
    if ($p) { $p.PSObject.Properties | Where-Object Name -notlike 'PS*' | ForEach-Object {
      [pscustomobject]@{ Name = $_.Name; State = $(if ($approved[$_.Name] -band 1) { 'disabled' } else { 'enabled' }); Where = ($k -replace 'HKEY_LOCAL_MACHINE|Software\\|Microsoft\\Windows\\CurrentVersion\\', ''); Command = "$($_.Value)".Substring(0, [math]::Min(110, "$($_.Value)".Length)) } } }
  }
  $folders = "$env:APPDATA\Microsoft\Windows\Start Menu\Programs\Startup", "$env:ProgramData\Microsoft\Windows\Start Menu\Programs\StartUp"
  $st = @($st) + @(Get-ChildItem $folders -File | Where-Object Name -ne 'desktop.ini' | ForEach-Object {
    [pscustomobject]@{ Name = $_.Name; State = $(if ($approved[$_.Name] -band 1) { 'disabled' } else { 'enabled' }); Where = 'Startup folder'; Command = $_.FullName } })
  Add '## Startup apps'; Add
  Add 'Disable in Task Manager -> Startup apps (reversible). Keep audio, touchpad, GPU and security entries.'; Add
  Table ($st | Sort-Object State, Name) 'Name', 'State', 'Where', 'Command'

  # ---------------- Services ----------------
  Step 'Services'
  $svc = Get-CimInstance Win32_Service | Where-Object { $_.StartMode -eq 'Auto' -and $_.PathName -notmatch '\\Windows\\(system32|SysWOW64)\\svchost' -and $_.PathName -notmatch 'Windows Defender|Microsoft\\Edge|WindowsApps|\\Windows\\System32\\' } |
         Sort-Object State, DisplayName
  Add '## Third-party services set to start automatically'; Add
  Add 'Candidates for "Manual" if you only use the app sometimes (databases, VPNs, updaters). Never change Windows Update, Defender, Store or core Windows services.'; Add
  Table ($svc | ForEach-Object { [pscustomobject]@{ Service = $_.DisplayName; Name = $_.Name; State = $_.State; Path = ("$($_.PathName)" -replace '"', '').Substring(0, [math]::Min(90, ("$($_.PathName)" -replace '"', '').Length)) } }) 'Service', 'Name', 'State', 'Path'
  $bad = Get-CimInstance Win32_Service | Where-Object { $_.PathName -and $_.StartMode -ne 'Disabled' } | ForEach-Object {
    $exe = ($_.PathName -replace '^"([^"]+)".*', '$1' -replace '^(\S+\.exe).*', '$1')
    if ($exe -match '^[A-Za-z]:\\' -and -not (Test-Path -LiteralPath $exe)) { [pscustomobject]@{ Service = $_.DisplayName; Name = $_.Name; Missing = $exe } } }
  Add '### Services whose program file is missing (leftovers of uninstalled apps)'; Add
  Table $bad 'Service', 'Name', 'Missing'

  # ---------------- Scheduled tasks ----------------
  Step 'Scheduled tasks'
  $tasks = Get-ScheduledTask | Where-Object { $_.TaskPath -notlike '\Microsoft\*' -and $_.State -ne 'Disabled' } | ForEach-Object {
    [pscustomobject]@{ Task = "$($_.TaskPath)$($_.TaskName)"; State = $_.State; Runs = (($_.Actions | ForEach-Object Execute) -join '; ') } }
  Add '## Non-Microsoft scheduled tasks (enabled)'; Add
  Add 'Mostly updaters and telemetry helpers. Review before disabling.'; Add
  Table $tasks 'Task', 'State', 'Runs'

  # ---------------- Preinstalled apps ----------------
  Step 'Preinstalled apps'
  $common = 'Microsoft.BingNews', 'Microsoft.BingWeather', 'Microsoft.MicrosoftSolitaireCollection', 'Clipchamp.Clipchamp', 'Microsoft.GetHelp',
            'Microsoft.People', 'Microsoft.Todos', 'Microsoft.MixedReality.Portal', 'Microsoft.MicrosoftOfficeHub', 'Microsoft.PowerAutomateDesktop',
            'MicrosoftCorporationII.MicrosoftFamily', 'Microsoft.Windows.DevHome', 'Microsoft.ZuneMusic', 'Microsoft.ZuneVideo', 'Microsoft.WindowsFeedbackHub',
            'Microsoft.549981C3F5F10', 'Microsoft.Copilot', 'Microsoft.BingSearch', 'Microsoft.YourPhone', 'Microsoft.XboxApp', 'Microsoft.GamingApp',
            'Microsoft.XboxSpeechToTextOverlay', 'Microsoft.OutlookForWindows', 'MSTeams', 'SpotifyAB.SpotifyMusic', 'Disney.37853FAF33E31',
            'Facebook.Facebook', 'Facebook.Instagram', 'king.com.CandyCrushSaga', 'AmazonVideo.PrimeVideo', 'BytedancePte.Ltd.TikTok'
  $apps = Get-AppxPackage | Where-Object { $_.Name -in $common } | ForEach-Object { [pscustomobject]@{ App = $_.Name; Version = $_.Version } }
  Add '## Common preinstalled apps found'; Add
  Add 'Usually safe to remove if unused (`Get-AppxPackage <name> | Remove-AppxPackage`). Reinstall from the Microsoft Store. Never remove the Store, App Installer, WebView2 or Xbox Identity/TCUI if you use Game Bar.'; Add
  Table $apps 'App', 'Version'

  # ---------------- Ads / recommendations ----------------
  Step 'Ad and recommendation settings'
  $cdm = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'
  $checks = @(
    @('Advertising ID', 'HKCU:\Software\Microsoft\Windows\CurrentVersion\AdvertisingInfo', 'Enabled'),
    @('Tailored experiences', 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Privacy', 'TailoredExperiencesWithDiagnosticDataEnabled'),
    @('Silently installed suggested apps', $cdm, 'SilentInstalledAppsEnabled'), @('Start menu suggestions', $cdm, 'SystemPaneSuggestionsEnabled'),
    @('Tips and suggestions', $cdm, 'SoftLandingEnabled'), @('Lock screen fun facts/tips', $cdm, 'RotatingLockScreenOverlayEnabled'),
    @('Settings app suggestions', $cdm, 'SubscribedContent-338393Enabled'), @('"Welcome experience" after updates', $cdm, 'SubscribedContent-310093Enabled'),
    @('Start menu account notifications', 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced', 'Start_AccountNotifications'),
    @('File Explorer sync-provider ads', 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced', 'ShowSyncProviderNotifications'),
    @('Transparency effects', 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize', 'EnableTransparency')
  )
  $adRows = foreach ($c in $checks) { $v = (Get-ItemProperty $c[1] -Name $c[2]).($c[2]); [pscustomobject]@{ Setting = $c[0]; Value = $(if ($null -eq $v) { 'default (on)' } elseif ($v -eq 0) { 'off' } else { 'ON' }) } }
  Add '## Ad, recommendation and visual settings'; Add
  Add 'Turn these off in Settings -> Privacy & security -> General, Settings -> Personalization -> Start, and Settings -> System -> Notifications.'; Add
  Table $adRows 'Setting', 'Value'

  # ---------------- Misc ----------------
  Step 'Other checks'
  Add '## Other checks'; Add
  $sr = vssadmin list shadowstorage 2>$null | Select-String 'Maximum|Used Shadow'
  if ($sr) { Add "- **Restore point storage:** $((($sr | ForEach-Object { $_.Line.Trim() }) -join '; '))" } else { Add '- **Restore point storage:** run as admin to see it' }
  Add "- **Hibernation file:** $(if (Test-Path "$Root\hiberfil.sys" ) { 'present' } else { 'off' })"
  $installed = Get-ItemProperty HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*, HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*, HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\* |
               Where-Object { $_.DisplayName -and -not $_.SystemComponent }
  $old = $installed | Where-Object { $_.DisplayName -match 'Java (8|7)|Java\(TM\) (6|7)|Adobe Flash|Silverlight|QuickTime|WinRAR [1-5]\.|uTorrent|CCleaner|Driver Booster|Memory Optimizer|McAfee|Norton|Avast|AVG ' }
  Add '- **Outdated or often-unneeded programs:**'
  if ($old) { $old | Sort-Object DisplayName -Unique | ForEach-Object { Add "  - $($_.DisplayName) $($_.DisplayVersion)" } } else { Add '  - none found' }
  Add; Add "_Installed programs total: $(@($installed | Sort-Object DisplayName -Unique).Count)._"; Add
}

Add '---'; Add
Add 'Next step: review this file, decide what to change, then use `PC-Tools.cmd` for cleanup/power, or give this report and `PROMPT.md` to an AI agent.'
[IO.File]::WriteAllLines($Out, $md, (New-Object System.Text.UTF8Encoding $false))
Write-Host "Report written: $Out" -ForegroundColor Green
if ($env:CYW_OPEN_REPORT -eq '1') { Start-Process explorer.exe "/select,`"$Out`"" }
