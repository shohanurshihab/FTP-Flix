@echo off
rem Registers the mpv:// link type for the current Windows user, so the "Play in mpv" button in FTP-Flix opens mpv.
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
# Called by Windows with one argument: mpv://play/<base64url of the video URL>[?t=<start seconds>]
param([string]$Link)
Add-Type -AssemblyName System.Windows.Forms
function Fail($m) { [void][System.Windows.Forms.MessageBox]::Show($m, 'FTP-Flix mpv handler'); exit 1 }
if ($Link -notmatch '^mpv://play/([A-Za-z0-9_\-]+)(?:\?t=(\d{1,6}))?/?$') { Fail 'Unexpected link.' }
$b = $Matches[1].Replace('-', '+').Replace('_', '/')
while ($b.Length % 4) { $b += '=' }
try { $url = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($b)) } catch { Fail 'Bad link.' }
if ($url -notmatch '^https?://[^\s"]+$') { Fail 'Only http/https links are allowed.' }   # never pass anything else to mpv
$start = if ($Matches[2]) { [int]$Matches[2] } else { 0 }
$cfg = Join-Path $PSScriptRoot 'mpv-path.txt'
$exe = $null
if (Test-Path $cfg) { $exe = (Get-Content $cfg -Raw).Trim() }
if (-not $exe -or -not (Test-Path $exe)) {
  $c = Get-Command mpv.exe -ErrorAction SilentlyContinue
  if ($c) { $exe = $c.Source }
}
if (-not $exe) {
  foreach ($p in @("$env:ProgramFiles\mpv\mpv.exe", "${env:ProgramFiles(x86)}\mpv\mpv.exe", "$env:LOCALAPPDATA\Programs\mpv\mpv.exe", "$env:USERPROFILE\scoop\apps\mpv\current\mpv.exe", 'C:\mpv\mpv.exe')) { if (Test-Path $p) { $exe = $p; break } }
}
if (-not $exe) { Fail "mpv.exe not found. Put its full path on one line in:`n$cfg" }
$a = @('--force-window=yes', '--keep-open=yes')
if ($start -gt 0) { $a += "--start=$start" }
$a += '--'; $a += $url
Start-Process -FilePath $exe -ArgumentList $a
'@
Set-Content -Path (Join-Path $dir 'mpv-open.ps1') -Value $handler -Encoding UTF8

$k = 'HKCU:\Software\Classes\mpv'
New-Item -Force -Path $k | Out-Null
Set-ItemProperty -Path $k -Name '(default)' -Value 'URL:mpv'
Set-ItemProperty -Path $k -Name 'URL Protocol' -Value ''
New-Item -Force -Path "$k\shell\open\command" | Out-Null
$cmd = 'powershell.exe -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File "' + (Join-Path $dir 'mpv-open.ps1') + '" "%1"'
Set-ItemProperty -Path "$k\shell\open\command" -Name '(default)' -Value $cmd
Write-Host 'Done. mpv:// links now open mpv.' -ForegroundColor Green
Write-Host "If mpv is not found automatically, put its full path in $dir\mpv-path.txt"
