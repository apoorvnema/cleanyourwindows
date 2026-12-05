<#
  cleanyourwindows - PC-Tools
  Cache cleanup, browser cache cleanup, power mode switch and Spotify auto-update switch.
  Works on any Windows 10/11 PC with Windows PowerShell 5.1 or PowerShell 7. No admin needed.

  Start:   run cleanyourwindows.exe (GitHub Releases), double-click PC-Tools.cmd (repo root), or
           powershell -ExecutionPolicy Bypass -File scripts\PC-Tools.ps1 [choice]
  Example: powershell -ExecutionPolicy Bypass -File scripts\PC-Tools.ps1 5     (max performance)

  Safety: only caches and temp files are deleted (they rebuild themselves). Locked files are skipped.
  Never touched: documents, browser logins/cookies/history/bookmarks/extensions, Windows Update,
  Microsoft Defender, Microsoft Store, Edge WebView2, system services.
#>
param([string]$Action)

$L = $env:LOCALAPPDATA; $U = $env:USERPROFILE; $R = $env:APPDATA
function Free { "{0:N1} GB" -f ((Get-PSDrive ($env:SystemDrive.TrimEnd(':'))).Free / 1GB) }
function SizeMB($p) { $s = (Get-ChildItem -LiteralPath $p -Recurse -Force -File -EA 0 | Measure-Object Length -Sum).Sum; if ($s) { $s / 1MB } else { 0 } }
function Clear-Path($p, [bool]$contentsOnly) {
  if (-not (Test-Path -LiteralPath $p)) { return }
  $b = SizeMB $p
  if ($contentsOnly) { Get-ChildItem -LiteralPath $p -Force -EA 0 | Remove-Item -Recurse -Force -EA 0 }
  else { Remove-Item -LiteralPath $p -Recurse -Force -EA 0 }
  $a = if (Test-Path -LiteralPath $p) { SizeMB $p } else { 0 }
  "{0,-75} {1,7:N0} MB -> {2,6:N0} MB" -f $p, $b, $a
}

# ---------------- Caches ----------------
function Clear-UserCaches([switch]$Dev) {
  $f0 = Free
  $contents = @("$env:TEMP", "$L\CrashDumps", "$L\NVIDIA\DXCache", "$L\NVIDIA\GLCache", "$L\AMD\DxCache",
                "$L\AMD\GLCache", "$L\Intel\ShaderCache", "$L\D3DSCache", "$L\Microsoft\Windows\INetCache")
  foreach ($p in $contents) { Clear-Path $p $true }
  Clear-Path "$L\Spotify\chrome_debug.log" $false
  Clear-Path "$R\Spotify\chrome_debug.log" $false
  if ($Dev) {
    if (Get-Command npm -EA 0) { "npm:  " + (npm cache clean --force 2>&1 | Select-Object -Last 1) }
    if (Get-Command pip -EA 0) { "pip:  " + (pip cache purge 2>&1 | Select-Object -Last 1) }
    if (Get-Command yarn -EA 0) { "yarn: " + (yarn cache clean 2>&1 | Select-Object -Last 1) }
    foreach ($p in "$U\.gradle\caches", "$U\.gradle\wrapper\dists", "$U\.gradle\.tmp", "$L\ms-playwright",
                   "$L\pnpm\store", "$L\pnpm-cache", "$L\NuGet\v3-cache", "$L\go-build") { Clear-Path $p $false }
  }
  "Free space on $env:SystemDrive before $f0, after $(Free)"
}

# ---------------- Browsers (all profiles) ----------------
$Chromium = @(
  @{ Name = 'Chrome';  Proc = 'chrome';  Data = "$L\Google\Chrome\User Data";               App = "$env:ProgramFiles\Google\Chrome\Application" },
  @{ Name = 'Edge';    Proc = 'msedge';  Data = "$L\Microsoft\Edge\User Data";              App = "${env:ProgramFiles(x86)}\Microsoft\Edge\Application" },
  @{ Name = 'Brave';   Proc = 'brave';   Data = "$L\BraveSoftware\Brave-Browser\User Data"; App = "$env:ProgramFiles\BraveSoftware\Brave-Browser\Application" },
  @{ Name = 'Vivaldi'; Proc = 'vivaldi'; Data = "$L\Vivaldi\User Data";                     App = "$L\Vivaldi\Application" }
)
function Close-App($proc, $name) {
  if (-not (Get-Process $proc -EA 0)) { return }
  "Closing $name (reopen it and press Ctrl+Shift+T to restore tabs)..."
  Get-Process $proc -EA 0 | ForEach-Object { $_.CloseMainWindow() | Out-Null }
  $i = 0; while ((Get-Process $proc -EA 0) -and $i -lt 15) { Start-Sleep 1; $i++ }
  Get-Process $proc -EA 0 | Stop-Process -Force -EA 0; Start-Sleep 2
}
function Clear-BrowserCaches {
  $f0 = Free
  foreach ($b in $Chromium) {
    if (-not (Test-Path -LiteralPath $b.Data)) { continue }
    "--- $($b.Name)"
    Close-App $b.Proc $b.Name
    Get-ChildItem -LiteralPath $b.Data -Directory | Where-Object { $_.Name -eq 'Default' -or $_.Name -like 'Profile *' } | ForEach-Object {
      $sum = 0
      foreach ($sub in 'Cache', 'Code Cache', 'GPUCache', 'Service Worker\CacheStorage', 'Service Worker\ScriptCache') {
        $d = Join-Path $_.FullName $sub
        if (Test-Path -LiteralPath $d) { $sum += SizeMB $d; Remove-Item -LiteralPath $d -Recurse -Force -EA 0 }
      }
      "{0,-12} freed {1,7:N0} MB" -f $_.Name, $sum
    }
    foreach ($sub in 'ShaderCache', 'GrShaderCache', 'GraphiteDawnCache') { Clear-Path (Join-Path $b.Data $sub) $true }
    # Old Snapshots: keep the ones for the installed major version
    $ver = Get-ChildItem -LiteralPath $b.App -Directory -EA 0 | Where-Object { $_.Name -match '^\d+\.' } |
           Sort-Object { [version]$_.Name } | Select-Object -Last 1
    if ($ver) {
      $major = [int]$ver.Name.Split('.')[0]
      Get-ChildItem -LiteralPath (Join-Path $b.Data 'Snapshots') -Directory -EA 0 |
        Where-Object { $_.Name -match '^\d+\.' -and [int]$_.Name.Split('.')[0] -lt $major } |
        ForEach-Object { Clear-Path $_.FullName $false }
    }
  }
  $ff = "$L\Mozilla\Firefox\Profiles"
  if (Test-Path $ff) {
    "--- Firefox"; Close-App 'firefox' 'Firefox'
    Get-ChildItem $ff -Directory | ForEach-Object { Clear-Path (Join-Path $_.FullName 'cache2') $false }
  }
  "Free space on $env:SystemDrive before $f0, after $(Free)"
}

# ---------------- Power ----------------
# Uses the classic power plan when the PC has it; otherwise (Modern Standby laptops that only have
# "Balanced") sets the Windows power-mode slider. Plans are matched by English name first, then by
# the standard Windows GUIDs, so it also works on non-English Windows.
Add-Type -Namespace CMW -Name Power -EA 0 -MemberDefinition @'
[DllImport("powrprof.dll")] public static extern uint PowerSetActiveOverlayScheme(Guid g);
[DllImport("powrprof.dll")] public static extern uint PowerGetEffectiveOverlayScheme(out Guid g);
'@
$Std = @{ 'Balanced' = '381b4222-f694-41f0-9685-ff5bb260df2e'; 'High Performance' = '8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c'
          'Power Saver' = 'a1841308-3540-4fab-bcfa-8cb2c62a8ae2'; 'Ultimate Performance' = 'e9a42b02-d5df-448d-aa00-03f14749eb61' }
$Overlay = @{ 'Power Saver' = '961cc777-2547-4f9d-8174-7d86181b8a7a'; 'Balanced' = '00000000-0000-0000-0000-000000000000'
              'High Performance' = 'ded574b5-45a0-4f42-8737-46345c09c238' }
function Get-Plans {
  powercfg /list | ForEach-Object {
    if ($_ -match '([0-9a-f-]{36})\s+\((.+?)\)(\s*\*)?') { [pscustomobject]@{ Guid = $Matches[1]; Name = $Matches[2]; Active = [bool]$Matches[3] } }
  }
}
function Find-Plan($name) {
  $plans = @(Get-Plans)
  $p = $plans | Where-Object { $_.Name -eq $name } | Select-Object -First 1
  if (-not $p) { $p = $plans | Where-Object { $_.Guid -eq $Std[$name] } | Select-Object -First 1 }
  $p
}
function Get-PowerText {
  $a = Get-Plans | Where-Object Active | Select-Object -First 1
  $g = [guid]::Empty; $mode = ''
  if ([CMW.Power]::PowerGetEffectiveOverlayScheme([ref]$g) -eq 0) {
    if ($g.ToString() -eq $Overlay['Power Saver']) { $mode = ', mode: best power efficiency' }
    elseif ($g.ToString() -eq $Overlay['High Performance']) { $mode = ', mode: best performance' }
  }
  "$($a.Name)$mode"
}
function Set-Power($want) {
  $plan = Find-Plan $want
  if ($want -eq 'High Performance' -and -not $plan) { $plan = Find-Plan 'Ultimate Performance' }
  if ($plan) {
    powercfg /setactive $plan.Guid
    if ($want -eq 'Balanced') { [CMW.Power]::PowerSetActiveOverlayScheme([guid]$Overlay['Balanced']) | Out-Null }
  } else {
    # No such plan on this PC: use Balanced + the Windows power-mode slider instead
    $bal = Find-Plan 'Balanced'; if ($bal) { powercfg /setactive $bal.Guid }
    [CMW.Power]::PowerSetActiveOverlayScheme([guid]$Overlay[$want]) | Out-Null
  }
  "Power now: $(Get-PowerText)"
  "Note: OEM apps (ASUS Armoury Crate, Lenovo Vantage, Dell Power Manager, MSI Center...) can switch this back when they change their own mode."
}

# ---------------- Spotify auto-update (desktop version only) ----------------
$SpExe = @("$R\Spotify\Spotify.exe", "$L\Spotify\Spotify.exe") | Where-Object { Test-Path $_ } | Select-Object -First 1
$SpUpd = "$L\Spotify\Update"
function Get-SpotifyState {
  if (-not $SpExe) {
    if (Get-AppxPackage *SpotifyMusic* -EA 0) { return 'Store version (updated by Microsoft Store, not controlled here)' }
    return 'not installed'
  }
  if ((Test-Path -LiteralPath $SpUpd) -and (icacls $SpUpd | Select-String ([regex]::Escape($env:USERNAME) + ':(\(OI\)\(CI\))?\(DENY\)'))) { 'auto-update BLOCKED' } else { 'auto-update allowed' }
}
function Disable-SpotifyUpdate {
  if (-not $SpExe) { "Spotify desktop app not found: $(Get-SpotifyState)"; return }
  Get-Process Spotify -EA 0 | Stop-Process -Force -EA 0
  if (Test-Path -LiteralPath $SpUpd) { Get-ChildItem -LiteralPath $SpUpd -Force -EA 0 | Remove-Item -Recurse -Force -EA 0 }
  else { New-Item -ItemType Directory -Path $SpUpd -Force | Out-Null }
  icacls $SpUpd /deny "${env:USERNAME}:(OI)(CI)(W,D,DC)" | Out-Null
  "Spotify auto-update BLOCKED. Spotify still works; allow updates now and then for security fixes."
}
function Enable-SpotifyUpdate {
  if (Test-Path -LiteralPath $SpUpd) { icacls $SpUpd /remove:d $env:USERNAME | Out-Null }
  "Spotify auto-update ALLOWED. It updates the next time Spotify starts."
}

function Show-Status {
  "Computer   : $env:COMPUTERNAME"
  "Power      : $(Get-PowerText)"
  $b = Get-CimInstance Win32_Battery -EA 0 | Select-Object -First 1
  if ($b) { "Battery    : $($b.EstimatedChargeRemaining)% " + $(if ($b.BatteryStatus -eq 2) { '(plugged in)' } else { '(on battery)' }) }
  Get-PSDrive -PSProvider FileSystem | Where-Object { $_.Name.Length -eq 1 -and $_.Used -ne $null -and ($_.Used + $_.Free) -gt 0 } | ForEach-Object {
    "Drive {0}:   : {1:N1} GB free of {2:N0} GB" -f $_.Name, ($_.Free / 1GB), (($_.Used + $_.Free) / 1GB)
  }
  "Spotify    : $(Get-SpotifyState)"
}

# ---------------- Game launcher caches (games and saves are never touched) ----------------
function Clear-GameLauncherCaches {
  $f0 = Free
  Close-App 'steam' 'Steam'; Close-App 'EpicGamesLauncher' 'Epic Games Launcher'; Close-App 'upc' 'Ubisoft Connect'
  $steam = (Get-ItemProperty 'HKCU:\Software\Valve\Steam' -EA 0).SteamPath
  if ($steam) {
    $steam = $steam -replace '/', '\'
    "--- Steam ($steam)"
    foreach ($s in 'appcache\httpcache', 'depotcache', 'logs', 'dumps') { Clear-Path (Join-Path $steam $s) $true }
    Clear-Path "$L\Steam\htmlcache" $true
  }
  if (Test-Path "$L\EpicGamesLauncher\Saved") {
    "--- Epic Games Launcher"
    Get-ChildItem "$L\EpicGamesLauncher\Saved" -Directory -EA 0 | Where-Object { $_.Name -like 'webcache*' } | ForEach-Object { Clear-Path $_.FullName $false }
    foreach ($s in 'Logs', 'Crashes') { Clear-Path "$L\EpicGamesLauncher\Saved\$s" $true }
  }
  $ubi = (Get-ItemProperty 'HKLM:\SOFTWARE\WOW6432Node\Ubisoft\Launcher' -EA 0).InstallDir
  if ($ubi) {
    "--- Ubisoft Connect ($ubi)"
    foreach ($s in 'cache\http', 'logs', 'crashes') { Clear-Path (Join-Path $ubi $s) $true }
  }
  "Free space on $env:SystemDrive before $f0, after $(Free)"
}

# ---------------- WSL / Docker virtual disk compaction ----------------
# WSL disks (.vhdx) grow but never shrink. This trims free space inside each Linux distro, shuts WSL
# down, then compacts every disk with diskpart (needs one UAC prompt). Nothing inside the disks is deleted.
function Get-WslDisks {
  $list = New-Object System.Collections.Generic.List[object]
  Get-ChildItem 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Lxss' -EA 0 | ForEach-Object {
    $p = Get-ItemProperty $_.PSPath
    if (-not $p.BasePath) { return }
    $base = $p.BasePath -replace '^\\\\\?\\', ''
    $vhd = Join-Path $base $(if ($p.VhdFileName) { $p.VhdFileName } else { 'ext4.vhdx' })
    if (Test-Path -LiteralPath $vhd) { $list.Add([pscustomobject]@{ Distro = $p.DistributionName; Path = $vhd }) }
    if ($p.DistributionName -like 'docker-desktop*') {
      foreach ($d in (Join-Path (Split-Path $base -Parent) 'disk\docker_data.vhdx'), (Join-Path $base 'docker_data.vhdx')) {
        if (Test-Path -LiteralPath $d) { $list.Add([pscustomobject]@{ Distro = 'docker-desktop (data)'; Path = $d }) }
      }
    }
  }
  foreach ($d in "$L\Docker\wsl\disk\docker_data.vhdx", "$L\Docker\wsl\data\ext4.vhdx") {
    if ((Test-Path -LiteralPath $d) -and -not ($list | Where-Object { $_.Path -eq $d })) { $list.Add([pscustomobject]@{ Distro = 'docker-desktop (data)'; Path = $d }) }
  }
  $list
}
function Compact-WslDisks {
  if (-not (Get-Command wsl.exe -EA 0)) { "WSL is not installed."; return }
  $disks = @(Get-WslDisks)
  if (-not $disks) { "No WSL disks found."; return }
  "WSL disks found:"
  $before = @{}
  foreach ($d in $disks) { $before[$d.Path] = (Get-Item -LiteralPath $d.Path).Length; "  {0,-24} {1,8:N2} GB  {2}" -f $d.Distro, ($before[$d.Path] / 1GB), $d.Path }

  if (Get-Process 'Docker Desktop' -EA 0) {
    "Closing Docker Desktop (start it again afterwards)..."
    Get-Process 'Docker Desktop', 'com.docker.backend', 'com.docker.build' -EA 0 | Stop-Process -Force -EA 0; Start-Sleep 3
  }
  # Trim unused blocks inside normal distros so compaction can give the space back
  foreach ($d in $disks | Where-Object { $_.Distro -notlike 'docker-desktop*' }) {
    "Trimming free space inside $($d.Distro)..."
    & wsl.exe -d $d.Distro -u root -e sh -c 'fstrim -av 2>/dev/null || true' 2>&1 | ForEach-Object { "$_" -replace "`0", '' } |
      Where-Object { $_ -and $_ -notmatch 'systemd user session' } | ForEach-Object { "    $_" }
  }
  "Shutting down WSL..."; & wsl.exe --shutdown; Start-Sleep 5

  $dp = Join-Path $env:TEMP 'cyw-compact.txt'; $log = Join-Path $env:TEMP 'cyw-compact.log'
  $lines = foreach ($d in $disks) { "select vdisk file=`"$($d.Path)`""; 'attach vdisk readonly'; 'compact vdisk'; 'detach vdisk' }
  Set-Content -Path $dp -Value $lines -Encoding ASCII
  if (Test-Path -LiteralPath $log) { Clear-Content -LiteralPath $log }
  "Compacting with diskpart (approve the UAC prompt; large disks take a few minutes)..."
  try {
    Start-Process powershell.exe -Verb RunAs -Wait -WindowStyle Hidden -ArgumentList "-NoProfile -Command `"diskpart /s '$dp' *> '$log'`"" -EA Stop
  } catch { "Cancelled or not allowed: $($_.Exception.Message)"; return }
  if (Test-Path $log) { Get-Content $log | Where-Object { $_ -match 'successfully|error' } | ForEach-Object { $_.Trim() } | Select-Object -Unique | ForEach-Object { "    $_" } }
  "Result:"
  foreach ($d in $disks) {
    $a = (Get-Item -LiteralPath $d.Path).Length
    "  {0,-24} {1,8:N2} GB -> {2,8:N2} GB  (freed {3:N2} GB)" -f $d.Distro, ($before[$d.Path] / 1GB), ($a / 1GB), (($before[$d.Path] - $a) / 1GB)
  }
}

# ---------------- Read-only drive analysis ----------------
function Invoke-Analyze {
  $script = Join-Path $PSScriptRoot 'Analyze-PC.ps1'
  if (-not (Test-Path $script)) { "Analyze-PC.ps1 not found next to PC-Tools.ps1"; return }
  $d = (Read-Host "Drive letter to analyze (Enter = $env:SystemDrive)").Trim().TrimEnd(':')
  if (-not $d) { $d = $env:SystemDrive.TrimEnd(':') }
  & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $script -Drive $d
}

function Invoke-Choice($a) {
  switch ($a) {
    '1' { Clear-UserCaches }
    '2' { Clear-UserCaches -Dev }
    '3' { Clear-BrowserCaches }
    '4' { Clear-UserCaches; Clear-BrowserCaches }
    '5' { Set-Power 'High Performance' }
    '6' { Set-Power 'Balanced' }
    '7' { Set-Power 'Power Saver' }
    '8' { Disable-SpotifyUpdate }
    '9' { Enable-SpotifyUpdate }
    'g' { Clear-GameLauncherCaches }
    'w' { Compact-WslDisks }
    'a' { Invoke-Analyze }
    's' { Show-Status }
    default { "Unknown choice: $a" }
  }
}

if ($Action) { Invoke-Choice $Action.ToLower(); return }
while ($true) {
  Write-Host "`n================ cleanyourwindows: PC Tools ================" -ForegroundColor Cyan
  Show-Status
  Write-Host @"

  1  Clean caches (temp, crash dumps, GPU shader caches, IE/INet cache)
  2  Clean caches + developer caches (npm, pip, yarn, Gradle, Playwright, pnpm, NuGet, Go)
  3  Clean browser caches, ALL profiles (Chrome, Edge, Brave, Vivaldi, Firefox; closes them)
  4  1 + 3 together
  g  Game launcher caches (Steam, Epic, Ubisoft; games and saves untouched; closes the launchers)
  w  Compact WSL / Docker disks (finds every distro, trims, shuts WSL down, compacts; one UAC prompt)
  5  MAX PERFORMANCE  (plug in the charger)
  6  NORMAL / Balanced (recommended day to day)
  7  MAX BATTERY
  8  Spotify auto-update: BLOCK      9  Spotify auto-update: ALLOW
  a  ANALYZE a drive (read-only report, changes nothing)
  s  Refresh status                  q  Quit
"@
  $c = (Read-Host 'Choose').Trim().ToLower()
  if ($c -eq 'q' -or $c -eq '') { break }
  Invoke-Choice $c
}
