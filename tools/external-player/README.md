# External player helper (Windows)

A browser cannot start programs on your PC, so this one-time helper registers an `ftpplay://` link type.
FTP-Flix then opens videos in the player you choose (VLC, mpv, PotPlayer, MPC-HC, anything that takes a URL).

1. Double-click `install-player-helper.bat` once (no admin rights).
2. In FTP-Flix: player -> **External player** -> **Choose player...** and choose from the list of video players found on your PC (or Browse; asked once; the first
   **Play** also tries to find VLC or mpv by itself).
3. **Play in external player** opens the video there, at your current position (VLC, mpv and PotPlayer; others start at 0).

Links: `ftpplay://play/<base64url(video URL)>?t=<seconds>` and `ftpplay://choose`. Only http/https URLs are accepted.
The player path is stored in `%LOCALAPPDATA%\ftpflix-mpv\player-path.txt`; `last.txt` in the same folder logs the last call.

Phones/tablets need no helper: on Android the button opens the system "open with" list of installed video players;
on iPhone it offers VLC / Infuse / nPlayer.

Status: written without a Windows machine; the link format and URL decoding are tested, the PowerShell/registry part is not.
