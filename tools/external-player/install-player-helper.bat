@echo off
rem Registers the ftpplay:// link type for the current Windows user, so FTP-Flix can open videos in your own player
rem (VLC, mpv, PotPlayer, MPC-HC ...). No admin rights needed. Double-click this file once.
powershell -NoProfile -ExecutionPolicy Bypass -Command "$s=[IO.File]::ReadAllText('%~f0'); $i=$s.LastIndexOf('#'+'PS#'); iex $s.Substring($i+4)"
echo.
pause
exit /b
#PS#
$ErrorActionPreference = 'Stop'
$dir = Join-Path $env:LOCALAPPDATA 'ftpflix-mpv'
New-Item -ItemType Directory -Force -Path $dir | Out-Null

$handler = @'
# Called by Windows with one argument:
#   ftpplay://play/<base64url of the video URL>[?t=<start seconds>]   open the video in the chosen player
#   ftpplay://choose                                                   pick the player program (any .exe)
param([string]$Link)
Add-Type -AssemblyName System.Windows.Forms
function Fail($m) { [void][System.Windows.Forms.MessageBox]::Show($m, 'FTP-Flix external player'); exit 1 }
$log = Join-Path $PSScriptRoot 'last.txt'
"received: $Link" | Set-Content $log
$cfg = Join-Path $PSScriptRoot 'player-path.txt'
$old = Join-Path $PSScriptRoot 'mpv-path.txt'
function Pick {
  $d = New-Object System.Windows.Forms.OpenFileDialog
  $d.Title = 'Choose your video player (VLC, mpv, PotPlayer, MPC-HC ...)'; $d.Filter = 'Programs|*.exe'
  $d.InitialDirectory = $env:ProgramFiles
  if ($d.ShowDialog() -eq 'OK') { Set-Content -Path $cfg -Value $d.FileName; return $d.FileName }
  return $null
}
if ($Link -match '^ftpplay://choose') { $p = Pick; if ($p) { [void][System.Windows.Forms.MessageBox]::Show("Player set to:`n$p", 'FTP-Flix external player') }; exit 0 }
if ($Link -notmatch '^ftpplay://play/([A-Za-z0-9_\-]+)(?:\?t=(\d{1,6}))?/?$') { Fail 'Unexpected link.' }
$b = $Matches[1].Replace('-', '+').Replace('_', '/')
while ($b.Length % 4) { $b += '=' }
try { $url = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($b)) } catch { Fail 'Bad link.' }
if ($url -notmatch '^https?://[^\s"]+$') { Fail 'Only http/https links are allowed.' }   # never pass anything else to the player
$start = 0
if ($Link -match '\?t=(\d{1,6})') { $start = [int]$Matches[1] }
$exe = $null
foreach ($f in $cfg, $old) { if (-not $exe -and (Test-Path $f)) { $x = (Get-Content $f -Raw).Trim(); if ($x -and (Test-Path $x)) { $exe = $x } } }
if (-not $exe) { # first use: try to find a known player, otherwise ask
  foreach ($n in 'vlc.exe', 'mpv.exe', 'PotPlayerMini64.exe', 'mpvnet.exe') {
    $c = Get-Command $n -ErrorAction SilentlyContinue; if ($c) { $exe = $c.Source; break } }
  if (-not $exe) { foreach ($p in "$env:ProgramFiles\VideoLAN\VLC\vlc.exe", "${env:ProgramFiles(x86)}\VideoLAN\VLC\vlc.exe", "$env:ProgramFiles\mpv\mpv.exe", 'C:\mpv\mpv.exe') { if (Test-Path $p) { $exe = $p; break } } }
  if (-not $exe) { $exe = Pick }
  if (-not $exe) { exit 1 }
  Set-Content -Path $cfg -Value $exe
}
$n = [IO.Path]::GetFileName($exe).ToLower()
if ($n -like 'vlc*') { $a = @(); if ($start -gt 0) { $a += "--start-time=$start" }; $a += "`"$url`"" }
elseif ($n -like 'mpv*') { $a = @('--keep-open=yes'); if ($start -gt 0) { $a += "--start=$start" }; $a += '--'; $a += "`"$url`"" }
elseif ($n -like 'potplayer*') { $a = @("`"$url`""); if ($start -gt 0) { $a += ('/seek=' + [TimeSpan]::FromSeconds($start).ToString('hh\:mm\:ss')) } }
else { $a = @("`"$url`"") }   # MPC-HC and others: just the link
"exe: $exe`nargs: $($a -join ' ')" | Add-Content $log
Start-Process -FilePath $exe -ArgumentList ($a -join ' ')
'@
Set-Content -Path (Join-Path $dir 'mpv-open.ps1') -Value $handler -Encoding UTF8

# drop the earlier schemes this installer used, but only if they are ours
foreach ($sc in 'mpv', 'ftpmpv') {
  $o = "HKCU:\Software\Classes\$sc\shell\open\command"
  if ((Test-Path $o) -and ((Get-ItemProperty $o).'(default)' -like '*ftpflix-mpv*')) { Remove-Item -Recurse -Force "HKCU:\Software\Classes\$sc" }
}
$k = 'HKCU:\Software\Classes\ftpplay'
New-Item -Force -Path $k | Out-Null
Set-ItemProperty -Path $k -Name '(default)' -Value 'URL:ftpplay'
Set-ItemProperty -Path $k -Name 'URL Protocol' -Value ''
New-Item -Force -Path "$k\shell\open\command" | Out-Null
$cmd = 'powershell.exe -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File "' + (Join-Path $dir 'mpv-open.ps1') + '" "%1"'
Set-ItemProperty -Path "$k\shell\open\command" -Name '(default)' -Value $cmd
Write-Host 'Done. In FTP-Flix use External player > Play in external player. Use "Choose player" to pick VLC, mpv, PotPlayer ...' -ForegroundColor Green
