# RE4 Quick Pickup installer for Windows. Start it by double-clicking install.bat.
#   install.bat              install or update
#   install.bat -Uninstall   remove the mod
#   install.bat -GameDir "D:\Games\Steam\steamapps\common\Resident Evil 4"
param(
    [switch]$Uninstall,
    [switch]$Defaults,
    [string]$GameDir = ""
)
$ErrorActionPreference = "Stop"

$AppId = 254700
$SupportedSha256 = "19AED4AF0AB06A748FF8744D45AC5580FCD6BE6B6B7E944B1AB8822A00C8EE4A"
$Here = Split-Path -Parent $MyInvocation.MyCommand.Path
$DllSrc = Join-Path $Here "files\xinput1_3.dll"
$IniTemplate = Join-Path $Here "files\default.ini"

function Fail($msg) { Write-Host ""; Write-Host "Error: $msg" -ForegroundColor Red; exit 1 }

function Get-SteamLibraries {
    $roots = @()
    foreach ($key in "HKCU:\Software\Valve\Steam", "HKLM:\SOFTWARE\WOW6432Node\Valve\Steam", "HKLM:\SOFTWARE\Valve\Steam") {
        $p = Get-ItemProperty -Path $key -ErrorAction SilentlyContinue
        if ($p -and $p.SteamPath) { $roots += ($p.SteamPath -replace "/", "\") }
        if ($p -and $p.InstallPath) { $roots += $p.InstallPath }
    }
    $libs = @()
    foreach ($r in ($roots | Select-Object -Unique)) {
        $libs += $r
        $vdf = Join-Path $r "steamapps\libraryfolders.vdf"
        if (Test-Path $vdf) {
            foreach ($m in [regex]::Matches((Get-Content $vdf -Raw), '"path"\s+"([^"]+)"')) {
                $libs += ($m.Groups[1].Value -replace "\\\\", "\")
            }
        }
    }
    return $libs | Select-Object -Unique
}

if (-not $GameDir) {
    foreach ($lib in Get-SteamLibraries) {
        $acf = Join-Path $lib "steamapps\appmanifest_$AppId.acf"
        if (-not (Test-Path $acf)) { continue }
        $m = [regex]::Match((Get-Content $acf -Raw), '"installdir"\s+"([^"]+)"')
        if (-not $m.Success) { continue }
        $dir = Join-Path $lib ("steamapps\common\" + $m.Groups[1].Value)
        if (Test-Path (Join-Path $dir "Bin32\bio4.exe")) { $GameDir = $dir; break }
    }
}
if (-not $GameDir) {
    Fail "Resident Evil 4 (2005) was not found in your Steam libraries.`nRun it again as: install.bat -GameDir `"C:\path\to\Resident Evil 4`""
}
$Bin = Join-Path $GameDir "Bin32"
if (-not (Test-Path (Join-Path $Bin "bio4.exe"))) { Fail "$Bin\bio4.exe not found. Is this the Resident Evil 4 folder?" }
if (Get-Process -Name bio4 -ErrorAction SilentlyContinue) { Fail "Resident Evil 4 is running. Quit the game first." }

$Dll = Join-Path $Bin "xinput1_3.dll"
$Backup = Join-Path $Bin "xinput1_3.dll.re4qp-backup"
$Ini = Join-Path $Bin "RE4QuickPickup.ini"

function Test-Ours($path) {
    if (-not (Test-Path $path)) { return $false }
    return [System.Text.Encoding]::ASCII.GetString([System.IO.File]::ReadAllBytes($path)).Contains("RE4 Quick Pickup")
}

Write-Host "RE4 Quick Pickup"
Write-Host "Game folder: $GameDir"

if ($Uninstall) {
    if (Test-Ours $Dll) { Remove-Item $Dll; Write-Host "Removed Quick Pickup." } else { Write-Host "Quick Pickup is not installed." }
    if (Test-Path $Backup) { Move-Item $Backup $Dll; Write-Host "Restored your previous xinput1_3.dll." }
    Remove-Item (Join-Path $Bin "RE4QuickPickup.ini"), (Join-Path $Bin "RE4QuickPickup.log") -ErrorAction SilentlyContinue
    Write-Host "Done."
    exit 0
}

if (-not (Test-Path $DllSrc)) { Fail "files\xinput1_3.dll is missing next to this script. Extract the whole zip first." }
$sum = (Get-FileHash (Join-Path $Bin "bio4.exe") -Algorithm SHA256).Hash
if ($sum -ne $SupportedSha256) {
    Write-Host ""
    Write-Host "Warning: this bio4.exe is not the version the mod supports (Steam, update 1.1.0)." -ForegroundColor Yellow
    Write-Host "The mod will load but stay inactive, and the game plays as usual."
}
if ((Test-Path $Dll) -and -not (Test-Ours $Dll)) {
    Move-Item $Dll $Backup -Force
    Write-Host "Kept your previous xinput1_3.dll as xinput1_3.dll.re4qp-backup."
}
Copy-Item $DllSrc $Dll -Force
Write-Host "Installed Quick Pickup."

if (-not (Test-Path $Ini)) {
    $text = (Get-Content $IniTemplate -Raw) -replace "\r\n", "`n"
    [System.IO.File]::WriteAllText($Ini, ($text -replace "`n", "`r`n"), (New-Object System.Text.UTF8Encoding $false))
    Write-Host "Wrote $Ini"
}
Write-Host ""
Write-Host "Done. Start Resident Evil 4 from Steam as usual." -ForegroundColor Green
