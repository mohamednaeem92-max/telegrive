# Smoke-tests a built Telegrive.exe on a Windows machine: launches it, waits
# for a real window, checks the DLLs the process loads, and captures a shot.
#
#   powershell -ExecutionPolicy Bypass -File tool/smoke_windows.ps1 `
#     -Exe <path> [-Seconds 45] [-Screenshot <path>] [-KeepRunning]
#
# Exits 0 only when a window appeared, Flutter loaded, and TDLib loaded.

param(
  [Parameter(Mandatory = $true)][string] $Exe,
  [int] $Seconds = 45,
  [string] $Screenshot = (Join-Path $env:TEMP 'telegrive-window.png'),
  [switch] $KeepRunning
)
$ErrorActionPreference = 'Stop'

Add-Type -AssemblyName System.Drawing, System.Windows.Forms

Add-Type @'
using System;
using System.Runtime.InteropServices;
public class TelegriveWin {
  [StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left, Top, Right, Bottom; }
  [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
  [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int c);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int GetWindowTextW(IntPtr h, System.Text.StringBuilder s, int n);
  [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
  [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int cx, int cy, uint flags);
}
'@

# Without this, GetWindowRect answers in scaled units while CopyFromScreen
# reads physical pixels, so the screenshot lands somewhere else on the desktop.
[void][TelegriveWin]::SetProcessDPIAware()

if (-not (Test-Path $Exe)) { throw "no such file: $Exe" }
$file = Get-Item $Exe
"exe      : $($file.FullName)"
"size     : {0:N1} MB" -f ($file.Length / 1MB)
"sha256   : $((Get-FileHash $file.FullName -Algorithm SHA256).Hash.ToLower())"
"signature: $((Get-AuthenticodeSignature $file.FullName).Status)"

# PE machine type, so a 32-bit or ARM binary is caught before it fails oddly.
$fs = [System.IO.File]::OpenRead($file.FullName)
$br = New-Object System.IO.BinaryReader($fs)
$fs.Position = 0x3C
$pe = $br.ReadInt32()
$fs.Position = $pe + 4
$machine = $br.ReadUInt16()
$br.Close(); $fs.Close()
$arch = switch ($machine) { 0x8664 { 'x64' } 0xAA64 { 'arm64' } 0x14c { 'x86' } default { "0x{0:X}" -f $machine } }
"arch     : $arch"
if ($machine -ne 0x8664) { "RESULT   : FAIL - expected an x64 binary"; exit 1 }

# Sibling files the app cannot run without.
foreach ($need in 'flutter_windows.dll', 'tdjson.dll', 'data\app.so') {
  $p = Join-Path $file.DirectoryName $need
  $present = Test-Path $p
  "{0,-18}: {1}" -f $need, $(if ($present) { 'present' } else { 'MISSING' })
  if (-not $present) { "RESULT   : FAIL - $need is missing"; exit 1 }
}
$mpv = Get-ChildItem $file.DirectoryName -Filter 'libmpv*.dll' -ErrorAction SilentlyContinue
"libmpv           : $(if ($mpv) { ($mpv.Name -join ', ') } else { 'MISSING' })"

"--- launching ---"
$before = Get-Date
$proc = Start-Process -FilePath $file.FullName -WorkingDirectory $file.DirectoryName -PassThru
"pid      : $($proc.Id)"

$handle = [IntPtr]::Zero
$deadline = (Get-Date).AddSeconds($Seconds)
while ((Get-Date) -lt $deadline) {
  Start-Sleep -Milliseconds 500
  if ($proc.HasExited) { break }
  $proc.Refresh()
  if ($proc.MainWindowHandle -ne [IntPtr]::Zero) { $handle = $proc.MainWindowHandle; break }
}

if ($proc.HasExited) {
  "RESULT   : FAIL - exited after $([math]::Round(((Get-Date) - $before).TotalSeconds,1)) s with code $($proc.ExitCode)"
  $ev = Get-WinEvent -FilterHashtable @{ LogName = 'Application'; StartTime = $before; Id = 1000, 1026 } -ErrorAction SilentlyContinue |
    Select-Object -First 1
  if ($ev) { "event log: $($ev.Message -replace '\s+', ' ')" }
  exit 1
}
if ($handle -eq [IntPtr]::Zero) {
  "RESULT   : FAIL - still running after $Seconds s but no window appeared"
  Stop-Process -Id $proc.Id -Force -ErrorAction SilentlyContinue
  exit 1
}

$sb = New-Object System.Text.StringBuilder 512
[void][TelegriveWin]::GetWindowTextW($handle, $sb, 512)
$title = $sb.ToString()
"window   : '$title' (handle $handle)"

# TDLib can be loaded slightly after the first window frame, so give it a few
# seconds beyond window creation before calling it missing.
$engineOk = $false
$tdlibOk = $false
$moduleDeadline = (Get-Date).AddSeconds(20)
while ((Get-Date) -lt $moduleDeadline) {
  $proc.Refresh()
  try { $mods = @($proc.Modules | ForEach-Object { $_.ModuleName }) } catch { $mods = @() }
  $engineOk = $mods -contains 'flutter_windows.dll'
  $tdlibOk = $mods -contains 'tdjson.dll'
  if ($engineOk -and $tdlibOk) { break }
  if ($proc.HasExited) { break }
  Start-Sleep -Milliseconds 500
}
foreach ($m in 'flutter_windows.dll', 'tdjson.dll') {
  "{0,-18}: {1}" -f "loaded $m", $(if ($mods -contains $m) { 'yes' } else { 'NO' })
}
"modules  : $($mods.Count) total"

[void][TelegriveWin]::ShowWindow($handle, 9)
# SetForegroundWindow is ignored for a process that isn't already foreground,
# so the window is raised above everything for the capture instead.
[void][TelegriveWin]::SetWindowPos($handle, [IntPtr](-1), 0, 0, 0, 0, 0x0043)
[void][TelegriveWin]::SetForegroundWindow($handle)
Start-Sleep -Seconds 3

$rect = New-Object TelegriveWin+RECT
if ([TelegriveWin]::GetWindowRect($handle, [ref]$rect)) {
  $w = $rect.Right - $rect.Left
  $h = $rect.Bottom - $rect.Top
  "geometry : ${w}x${h} at $($rect.Left),$($rect.Top)"
  if ($w -gt 0 -and $h -gt 0) {
    $bmp = New-Object System.Drawing.Bitmap $w, $h
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.CopyFromScreen($rect.Left, $rect.Top, 0, 0, $bmp.Size)
    $dir = Split-Path -Parent $Screenshot
    if ($dir -and -not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    $bmp.Save($Screenshot, [System.Drawing.Imaging.ImageFormat]::Png)
    $g.Dispose(); $bmp.Dispose()
    "screenshot: $Screenshot"
  }
  [void][TelegriveWin]::SetWindowPos($handle, [IntPtr](-2), 0, 0, 0, 0, 0x0043)
}

$alive = -not $proc.HasExited
"uptime   : $([math]::Round(((Get-Date) - $before).TotalSeconds,1)) s, alive=$alive"
$verdict = if (-not $alive) { 'FAIL - exited while being inspected' }
  elseif (-not $title) { 'FAIL - no window title' }
  elseif (-not $engineOk) { 'FAIL - window up but flutter_windows.dll not loaded' }
  elseif (-not $tdlibOk) { 'FAIL - window up but tdjson.dll not loaded (TDLib missing)' }
  else { 'PASS - window up, Flutter engine and TDLib loaded' }
"RESULT   : $verdict"

if (-not $KeepRunning) { Stop-Process -Id $proc.Id -Force -ErrorAction SilentlyContinue }
if ($verdict -notlike 'PASS*') { exit 1 }
