# FTP-Flix

A single-file (`index.html`) Netflix-style browser for nginx / h5ai / Apache directory servers.
Live site (after enabling GitHub Pages): https://shohanurshihab.github.io/FTP-Flix/

- Search all servers, merged duplicates with a server picker, continue watching, My List, mark watched, surprise me
- Embedded subtitles (SRT/ASS inside MKV) are read from the bytes the player already downloads and shown in an overlay; picture subtitles (PGS/VobSub) cannot be shown
- "Why no sound/subs?" button in the player explains what failed (codec, track, subtitle matching) and can copy a report
- Fixed: H.264+AAC MKV files did not play (response chunks from the parent frame failed the engine's Uint8Array check)
- MP4 subtitles (tx3g / mov_text) are read from the file's sample table and shown in the overlay; MP4 audio names come from the file's language tags (not "SoundHandler"); MP4s with several audio tracks switch to the compatibility player so tracks can be chosen
- Continue opens the exact episode and second where you stopped (no season/episode picking)
- Settings > Reset server data: deletes the search index, folder caches and scan log; keeps servers, CORS proxy, TMDB key and cache, settings, My List and history
- The 7 MB decoder is cached in the browser (Cache Storage) and pre-loaded in the background, so MKV/E-AC3 files start fast after the first time
- Embedded MKV subtitles are collected from both the download stream and the decoder's demuxer (complete in compatibility mode)
- Picture -50ms / +50ms buttons fix audio/video sync in compatibility mode; the picture also follows the device's audio output delay automatically
- Servers tab (next to Library): every server with its own indexed titles, search, Movies/Shows filter
- Plain http:// servers: added by address (scheme optional), read and played through the CORS proxy on the https site
- Subtitles: only the ones that belong to the playing file or episode (same name or SxE number); reads Subs / Subtitles / English / Eng Subs folders, including per-episode folders inside them
- Audio tracks: picks English, otherwise the first track (fixed an off-by-one in the bundled compat engine that chose the wrong track and made the last one unreachable)
- Open in VLC on PC downloads a small .m3u playlist (Windows has no vlc:// handler); Copy link works too
- Player: subtitles (SRT/VTT), volume, speed, fit/fill/zoom, skip 85 s, lock, PiP, share, copy link for VLC
- Works on phones and desktop

## CORS
Browsers block reading another site's directory listing unless the server sends CORS headers.
- Desktop: install a "CORS" browser extension and turn it on.
- Anywhere: set a **CORS proxy** in Settings. Example Cloudflare Worker (free):

```js
export default { async fetch(req) {
  const u = new URL(req.url).searchParams.get('url');
  const r = await fetch(u, { headers: { 'User-Agent': 'Mozilla/5.0' } });
  const h = new Headers(r.headers); h.set('Access-Control-Allow-Origin', '*');
  return new Response(r.body, { status: r.status, headers: h });
} }
```
Then use `https://YOUR-WORKER.workers.dev/?url={url}` as the proxy. A proxy outside Bangladesh cannot reach servers that only allow local ISPs.
Video files play directly and never need the proxy. MKV/HEVC/AC3 may not play in a browser; use "VLC link".

## Run on your PC (works when servers only allow your local ISP, and gives phones a link)
1. Download all the files of this repo into one folder (there are no subfolders).
2. Run `python proxy.py` (Python 3, nothing to install; on Windows try `py proxy.py`).
3. PC: open http://localhost:8787. Phone on the same Wi-Fi: open the `http://<PC-IP>:8787` address it prints.
The proxy is set automatically; no extension needed.

## Player engines
- **Normal**: the browser's own player (fast). Used first for MP4/WebM/M4V/MOV.
- **Compatible** ([avbridge](https://github.com/keishi/avbridge), MIT, in the repo root (`element-browser.js`, `libav-*.mjs/.wasm`, `compat.html`)): plays MKV, AVI, WMV, FLV, TS, HEVC, AC3/E-AC3/DTS and more, with audio-track switching (English is picked by default). It starts first for MKV/AVI/etc. and automatically takes over when the normal player fails or plays silently. Change it in Player > Tools > Engine.
- It reads the video with range requests, so the server must allow cross-origin access (your CORS extension, or the local `proxy.py`). If everything fails use **Tools > Open in app** (VLC, Infuse, MX Player, .m3u playlist or copy link).

## Updated Cloudflare Worker (supports video Range requests)
```js
export default { async fetch(req) {
  const cors = { 'Access-Control-Allow-Origin': '*', 'Access-Control-Allow-Headers': '*', 'Access-Control-Expose-Headers': '*' };
  if (req.method === 'OPTIONS') return new Response(null, { headers: cors });
  const u = new URL(req.url).searchParams.get('url');
  if (!u) return new Response('CORS proxy ready. Use ?url=https://...', { headers: cors });
  const h = { 'User-Agent': 'Mozilla/5.0' }; const rg = req.headers.get('Range'); if (rg) h.Range = rg;
  const r = await fetch(u, { method: req.method === 'HEAD' ? 'HEAD' : 'GET', headers: h });
  const out = new Headers(r.headers); for (const k in cors) out.set(k, cors[k]);
  return new Response(r.body, { status: r.status, headers: out });
} }
```
- Remote config: `config.json` (proxy + `{token}`, TMDB key, servers, home rows), see HANDOFF.md
- Season navigation: breadcrumb, prev/next season, season chips
- More video pixel formats (10-bit, 4:4:4) and stronger audio pre-buffering in compatibility mode
- Manual A/V sync: -250/-50/+50/+250 ms and typed value, saved per show

## Rebuilding from scratch
See `docs/PLAYER-FROM-SCRATCH.md` (build order, engine patches, traps), `docs/engine-patches.diff` and `docs/test-kit/`. History of every fix: `HANDOFF.md`.


- **Movi engine (beta)**: pick *Movi (beta)* in Tools > Engine. Loads movi-player 0.4.1 from jsdelivr on first use, shows its own controls (`Leave Movi` returns to Auto), saves progress and resume like the other engines. Never chosen automatically; falls back to Auto if it errors or does not start within 25 s. `movi-test.html` is a standalone test page for it. Tested in headless Chromium only: plays H.264/10-bit/E-AC3 files, stalls on HEVC/MPEG-4 there.
- **External player** button: Android opens the system list of video apps; on PC the helper in `tools/external-player/` lets you choose VLC/mpv/PotPlayer (see its README).
- **Change player** button (player top bar): switch between our player and Movi; the choice is sticky until you change it. The 'can't play' screen offers *Play with Movi* and *External player* side by side. The External player dialog has a setup panel for the Windows helper.
