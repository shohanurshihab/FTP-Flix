@echo off
rem Registers the ftpmpv:// link type for the current Windows user, so the "Play in mpv" button in FTP-Flix opens mpv.
rem No admin rights needed. Double-click this file once. Needs mpv installed (https://mpv.io/installation/).
powershell -NoProfile -ExecutionPolicy Bypass -Command "$s=[IO.File]::ReadAllText('%~f0'); $i=$s.LastIndexOf('#'+'PS#'); iex $s.Substring($i+4)"
echo.
pause
exit /b
#PS#
$ErrorActionPreference = 'Stop'
$dir = Join-Path $env:LOCALAPPDATA 'ftpflix-mpv'
New-Item -ItemType Directory -Force -Path $dir | Out-Null

$handler = @'
# Called by Windows with one argument: ftpmpv://play/<base64url of the video URL>[?t=<start seconds>]
param([string]$Link)
Add-Type -AssemblyName System.Windows.Forms
function Fail($m) { [void][System.Windows.Forms.MessageBox]::Show($m, 'FTP-Flix mpv handler'); exit 1 }
$log = Join-Path $PSScriptRoot 'last.txt'
"received: $Link" | Set-Content $log
if ($Link -notmatch '^ftpmpv://play/([A-Za-z0-9_\-]+)(?:\?t=(\d{1,6}))?/?$') { Fail 'Unexpected link.' }
$b = $Matches[1].Replace('-', '+').Replace('_', '/')
while ($b.Length % 4) { $b += '=' }
try { $url = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($b)) } catch { Fail 'Bad link.' }
if ($url -notmatch '^https?://[^\s"]+$') { Fail 'Only http/https links are allowed.' }   # never pass anything else to mpv
$start = 0
if ($Link -match '\?t=(\d{1,6})') { $start = [int]$Matches[1] }
$cfg = Join-Path $PSScriptRoot 'mpv-path.txt'
$exe = $null
if (Test-Path $cfg) { $exe = (Get-Content $cfg -Raw).Trim() }
if (-not $exe -or -not (Test-Path $exe)) {
  $c = Get-Command mpv.exe -ErrorAction SilentlyContinue
  if ($c) { $exe = $c.Source }
}
if (-not $exe) {
  $c = Get-Command mpv.com, mpvnet.exe -ErrorAction SilentlyContinue | Select-Object -First 1
  if ($c -and $c.Source -like '*.exe') { $exe = $c.Source }
}
if (-not $exe) { # a running mpv tells us where it lives
  $pr = Get-Process mpv, mpvnet -ErrorAction SilentlyContinue | Where-Object { $_.Path } | Select-Object -First 1
  if ($pr) { $exe = $pr.Path }
}
if (-not $exe) { # Windows "App Paths" registrations
  foreach ($n in 'mpv.exe', 'mpvnet.exe') { foreach ($h in 'HKCU', 'HKLM') {
    $v = (Get-ItemProperty "${h}:\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\$n" -ErrorAction SilentlyContinue).'(default)'
    if ($v -and (Test-Path $v)) { $exe = $v; break } } if ($exe) { break } }
}
if (-not $exe) { # common install places, then a shallow search
  $roots = @($env:ProgramFiles, ${env:ProgramFiles(x86)}, "$env:LOCALAPPDATA\Programs", "$env:LOCALAPPDATA\Microsoft\WinGet", "$env:USERPROFILE\scoop\apps", 'C:\ProgramData\chocolatey', 'C:\mpv', "$env:USERPROFILE\Downloads", "$env:USERPROFILE\Desktop", "$env:USERPROFILE\Documents", 'D:\', 'E:\')
  foreach ($r in $roots) { if ($r -and (Test-Path $r)) {
    $f = Get-ChildItem -Path $r -Recurse -Depth 4 -Include mpv.exe, mpvnet.exe -File -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($f) { $exe = $f.FullName; break } } }
}
if (-not $exe) { # ask once and remember
  $d = New-Object System.Windows.Forms.OpenFileDialog
  $d.Title = 'Find mpv.exe (asked once)'; $d.Filter = 'mpv|mpv.exe;mpvnet.exe|Programs|*.exe'
  if ($d.ShowDialog() -eq 'OK') { $exe = $d.FileName } else { Fail 'mpv was not found. Install it from https://mpv.io/installation/ and try again.' }
}
Set-Content -Path $cfg -Value $exe
$args2 = '--keep-open=yes'
if ($start -gt 0) { $args2 += " --start=$start" }
$args2 += ' -- "' + $url + '"'
"exe: $exe`nargs: $args2" | Add-Content $log
Start-Process -FilePath $exe -ArgumentList $args2
'@
Set-Content -Path (Join-Path $dir 'mpv-open.ps1') -Value $handler -Encoding UTF8

# remove the older 'mpv' scheme this installer used before, but only if it is ours
$old = 'HKCU:\Software\Classes\mpv\shell\open\command'
if ((Test-Path $old) -and ((Get-ItemProperty $old).'(default)' -like '*ftpflix-mpv*')) { Remove-Item -Recurse -Force 'HKCU:\Software\Classes\mpv' }
$k = 'HKCU:\Software\Classes\ftpmpv'
New-Item -Force -Path $k | Out-Null
Set-ItemProperty -Path $k -Name '(default)' -Value 'URL:ftpmpv'
Set-ItemProperty -Path $k -Name 'URL Protocol' -Value ''
New-Item -Force -Path "$k\shell\open\command" | Out-Null
$cmd = 'powershell.exe -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File "' + (Join-Path $dir 'mpv-open.ps1') + '" "%1"'
Set-ItemProperty -Path "$k\shell\open\command" -Name '(default)' -Value $cmd
Write-Host 'Done. ftpmpv:// links now open mpv.' -ForegroundColor Green
Write-Host "If mpv is not found automatically, put its full path in $dir\mpv-path.txt"
