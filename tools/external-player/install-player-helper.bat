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
Add-Type -AssemblyName System.Drawing
function Fail($m) { [void][System.Windows.Forms.MessageBox]::Show($m, 'FTP-Flix external player'); exit 1 }
$log = Join-Path $PSScriptRoot 'last.txt'
"received: $Link" | Set-Content $log
$cfg = Join-Path $PSScriptRoot 'player-path.txt'
$old = Join-Path $PSScriptRoot 'mpv-path.txt'
function ExeFromCmd($c) { if (-not $c) { return $null }; if ($c -match '^\s*"([^"]+\.exe)"') { return $Matches[1] }; if ($c -match '^\s*([^"]+?\.exe)') { return $Matches[1] }; return $null }
function Find-Players {
  $skip = 'chrome|msedge|firefox|brave|opera|vivaldi|iexplore|explorer|notepad|wordpad|code\.exe|photos|mspaint|dllhost|rundll|cmd\.exe|powershell|7zfm|winrar|zune|setup|uninst'
  $found = @{}
  function Add($exe) { if ($exe -and (Test-Path $exe) -and ($exe -notmatch $skip)) { $found[$exe.ToLower()] = $exe } }
  foreach ($ext in '.mkv', '.mp4', '.avi') {   # programs Windows already offers for video files
    foreach ($k in "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\FileExts\$ext\OpenWithList", "HKCR:\$ext\OpenWithList") {
      $it = Get-ItemProperty $k -ErrorAction SilentlyContinue
      if ($it) { foreach ($pr in $it.PSObject.Properties) { if ($pr.Value -is [string] -and $pr.Value -like '*.exe') {
        $n = $pr.Value
        foreach ($ap in "HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\$n", "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\$n") { Add ((Get-ItemProperty $ap -ErrorAction SilentlyContinue).'(default)') }
        Add (ExeFromCmd ((Get-ItemProperty "HKCR:\Applications\$n\shell\open\command" -ErrorAction SilentlyContinue).'(default)'))
        $g = Get-Command $n -ErrorAction SilentlyContinue; if ($g) { Add $g.Source } } } }
    }
  }
  foreach ($k in Get-ChildItem 'HKLM:\SOFTWARE\Clients\Media', 'HKLM:\SOFTWARE\WOW6432Node\Clients\Media' -ErrorAction SilentlyContinue) {   # registered media players
    Add (ExeFromCmd ((Get-ItemProperty "$($k.PSPath)\shell\open\command" -ErrorAction SilentlyContinue).'(default)')) }
  foreach ($n in 'vlc.exe', 'mpv.exe', 'mpvnet.exe', 'PotPlayerMini64.exe', 'PotPlayerMini.exe', 'mpc-hc64.exe', 'mpc-hc.exe', 'smplayer.exe', 'kmplayer64.exe', 'wmplayer.exe') {
    foreach ($ap in "HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\$n", "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\$n") { Add ((Get-ItemProperty $ap -ErrorAction SilentlyContinue).'(default)') }
    $g = Get-Command $n -ErrorAction SilentlyContinue; if ($g) { Add $g.Source } }
  foreach ($pth in "$env:ProgramFiles\VideoLAN\VLC\vlc.exe", "${env:ProgramFiles(x86)}\VideoLAN\VLC\vlc.exe", "$env:ProgramFiles\mpv\mpv.exe", 'C:\mpv\mpv.exe', "$env:ProgramFiles\DAUM\PotPlayer\PotPlayerMini64.exe", "$env:ProgramFiles\MPC-HC\mpc-hc64.exe", "$env:ProgramFiles\MPC-BE x64\mpc-be64.exe", "$env:ProgramFiles\Windows Media Player\wmplayer.exe") { Add $pth }
  $found.Values | ForEach-Object { $nm = try { (Get-Item $_).VersionInfo.FileDescription } catch { $null }; if (-not $nm) { $nm = [IO.Path]::GetFileNameWithoutExtension($_) }; [pscustomobject]@{ Name = $nm; Path = $_ } } | Sort-Object Name
}
function Pick {
  New-PSDrive -Name HKCR -PSProvider Registry -Root HKEY_CLASSES_ROOT -ErrorAction SilentlyContinue | Out-Null
  $list = @(Find-Players)
  $f = New-Object System.Windows.Forms.Form
  $f.Text = 'Choose your video player'; $f.Size = New-Object System.Drawing.Size(560, 420); $f.StartPosition = 'CenterScreen'; $f.TopMost = $true
  $l = New-Object System.Windows.Forms.Label; $l.Text = 'Video players found on this PC:'; $l.Location = '12,10'; $l.AutoSize = $true; $f.Controls.Add($l)
  $lb = New-Object System.Windows.Forms.ListBox; $lb.Location = '12,34'; $lb.Size = '520,290'; $lb.Font = New-Object System.Drawing.Font('Segoe UI', 10)
  foreach ($x in $list) { [void]$lb.Items.Add($x.Name + '   -   ' + $x.Path) }
  if ($list.Count) { $lb.SelectedIndex = 0 }; $f.Controls.Add($lb)
  $script:chosen = $null
  $ok = New-Object System.Windows.Forms.Button; $ok.Text = 'Use this'; $ok.Location = '12,336'; $ok.Size = '110,32'
  $ok.Add_Click({ if ($lb.SelectedIndex -ge 0) { $script:chosen = $list[$lb.SelectedIndex].Path; $f.Close() } }); $f.Controls.Add($ok)
  $br = New-Object System.Windows.Forms.Button; $br.Text = 'Browse...'; $br.Location = '132,336'; $br.Size = '110,32'
  $br.Add_Click({ $d = New-Object System.Windows.Forms.OpenFileDialog; $d.Title = 'Find the player program (.exe)'; $d.Filter = 'Programs|*.exe'; if ($d.ShowDialog() -eq 'OK') { $script:chosen = $d.FileName; $f.Close() } }); $f.Controls.Add($br)
  $ca = New-Object System.Windows.Forms.Button; $ca.Text = 'Cancel'; $ca.Location = '422,336'; $ca.Size = '110,32'; $ca.Add_Click({ $f.Close() }); $f.Controls.Add($ca)
  $lb.Add_DoubleClick({ if ($lb.SelectedIndex -ge 0) { $script:chosen = $list[$lb.SelectedIndex].Path; $f.Close() } })
  [void]$f.ShowDialog()
  if ($script:chosen) { Set-Content -Path $cfg -Value $script:chosen }
  return $script:chosen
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
