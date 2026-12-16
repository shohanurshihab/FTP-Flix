# Play in mpv (desktop)

mpv decodes every codec natively, so there is no sync problem and no browser limit.
The web app's "Open in app" menu has a **Play in mpv** entry; this helper makes it work.

## Windows
1. Install mpv (https://mpv.io/installation/ , or `winget install mpv`).
2. Double-click `install-mpv-handler.bat` once. No admin rights needed.
3. In FTP-Flix: player -> **Open in app** -> **Play in mpv**. The browser asks once to allow opening mpv.

The link is `ftpmpv://play/<base64url(video URL)>?t=<resume seconds>`. The handler only accepts http/https
URLs and passes them to mpv after `--`, so a link cannot inject mpv options.
The handler looks for mpv (PATH, running process, App Paths, common folders). If it still cannot find it, it opens a file picker once and remembers your choice in `%LOCALAPPDATA%\ftpflix-mpv\mpv-path.txt`.

## Linux / macOS (not automated)
Use the "Download playlist (.m3u)" entry and open it with mpv or VLC, or copy the link and run `mpv "<link>"`.

## Status
Written without access to a Windows machine: the link format and the decode step are tested, the registry/PowerShell
part is not. If it fails, report the message the dialog shows.

## Troubleshooting
The handler writes what it received and the mpv command it ran to `%LOCALAPPDATA%\ftpflix-mpv\last.txt`. The scheme is `ftpmpv://` (not `mpv://`) so it never clashes with another mpv handler you may have installed.
