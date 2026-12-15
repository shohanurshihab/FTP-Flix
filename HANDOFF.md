# FTP-Flix handoff

Personal streaming web app for BDIX open-directory servers. Single file `index.html` (vanilla JS), plus a hidden iframe `compat.html` that runs the **avbridge** engine (`element-browser.js` + libav.js wasm) for files browsers cannot play natively. Static hosting only (GitHub Pages / Cloudflare Worker). The Android app was dropped.

## Layout
- `index.html`: UI, state `S` (localStorage via `LS`, big data in IndexedDB `idb` 'ctgplay'/'kv'), crawler/index, player, subtitles, settings.
- `compat.html`: iframe host for the engine. Rebuilds `fetch` Responses so chunks are iframe-realm `Uint8Array` (avbridge checks `instanceof`), taps Matroska bytes for subtitles, keeps `window.__log`.
- `element-browser.js`: bundled engine, **patched** (see below). `libav-*.mjs/.wasm.*`: decoder builds (no AAC decoder in these).
- `config.json`: remote config (see below). `proxy.py`: local CORS proxy. `README.md`: feature list.

## Playback strategies
native `<video>` -> `remux` (mediabunny to MSE; H.264+AAC MKV) -> `hybrid` (WebCodecs video + libav audio for AC3/E-AC3) -> `fallback` (libav video+audio). AAC audio only plays in native/remux. Selecting an AAC track in hybrid/fallback is silent (the UI warns).

## Engine patches in element-browser.js
1. Audio track id mapping (`__audStreams`/`__streamFor`): app ids are 1-based, libav 0-based.
2. Subtitle pump (`__subInit`/`__subPump`, `globalThis.__avSubLibav`): reads subtitle packets in hybrid/fallback and sends raw text to the parent `w.__avSub`.
3. Loader: import with `?b=<stamp>` plus retry `?r=<now>` (stale cached `libav-avbridge.mjs` once threw `c is not defined`); wasm cached in Cache Storage `ftpflix-libav-v1`, parent warms it ~6 s after load.
4. `AudioOutput.now()` subtracts output latency + `globalThis.__avSync` (Picture +/-50 ms buttons).
5. Cold-start gate `waitForBuffer()`: now waits for 250 ms of audio (was 40 ms) and only releases on "video-only grace" after 2.5 s (was 0.5 s); overall timeout 4 s. Reason: video started before audio had arrived, so audio ran about 1 s late until it caught up. Pre-buffering is the fix; the manual sync buttons remain.
7. Renderer PTS calibration disabled (`globalThis.__avNoCalib`, default on; set `false` to restore). The stock renderer snapped video PTS to the audio clock on the first painted frame and again every 10 s, assuming the queue head should show *now*. When audio started late or the video queue was backed up, that locked in a constant A/V offset ("about 1 s late, then corrected" at the next re-snap). Audio clock and video PTS share one media timeline, so no re-alignment is needed. Local result: offset about -25 ms steady over 55 s, seeks and resume in sync. Expected to be the real cause of the Panchayat delay; unconfirmed on the user's PC.
6. `laFrameToVideoFrame`: handles more pixel formats (yuvj420/422/444, yuv444p, 10-bit 4:2:0/4:2:2/4:4:4) and copies high-bit-depth planes by bytes. Unknown formats now throw `Unsupported pixel format <id>` so the id is visible in the engine log. (Cause of the "Record of Ragnarok" log spam; could not reproduce a failing file locally, so the exact format of that file is unconfirmed. If it still fails, the number in the log says which format to add.)

## Read-ahead (compat.html)
The engine reads big files in sequential 256 KB Range requests, one at a time, so on servers with latency throughput = 256 KB / latency; high-bitrate files starved (audio first, long startup desync). `compat.html` now wraps `fetch` with a block cache: 2 MB blocks, 5 fetched ahead in parallel, 24 kept; small Range requests are served from memory, open-ended / large requests and servers without Range pass through. Test: `beepbig.mkv` (720p 6 Mbps, 5.1 E-AC3, beep + flash every 3 s) on a server with 300 ms latency and 2.5 MB/s: before 1 of 6 beeps heard, after 6 of 6 in sync.

## Subtitles
- External: `folder()` lists nested Subs dirs; `subsFor()` matches by file prefix or SxE key; English first, max 20.
- Embedded MKV: `mkvSubs()` reads Tracks header; remux path parsed by tap in compat.html, hybrid path by the libav pump. MP4 tx3g: `mp4Subs()` (Range reads of samples). Shown in own overlay `#embSub`.
- Labels are cleaned of ad tags/URLs (`cleanLbl`, e.g. `[www.1TamilMV.money]`).
- "Why no sound/subs?" button opens a diagnostic report (`diagData()`); paste it when something fails.

## Manual A/V offset
Player bar: `«` -250 ms, `Picture -50ms`, `Picture +50ms`, `»` +250 ms, `Sync` (type ms). Positive = picture later (sound arrives late). Stored per show in `S.avSyncBy[movieUrl]`; `S.avSync` is the default for shows without their own (it follows the last change, so a device-level offset carries to new shows). Applied to the engine as `__avSync`. Needed because a constant offset remains on some files (Panchayat S05E01: container start times are all 0 and device delay is 40 ms, so the cause is inside the decode/output path and was not found).

## Networking
- `xfetch`: direct first, falls back to the CORS proxy. Plain http servers on an https page need Chrome "Insecure content: Allow" or the proxy; the Cloudflare proxy refuses raw IPs (403) and the server needs CORS headers.
- `playable(u)` wraps mixed-content URLs in the proxy unless the host answered directly (`directHosts`).

## Remote config (`config.json`)
Fetched at startup (`cache: no-store`), last good copy kept in localStorage, applied before render. Settings has URL field, Save & refresh, status line, and Proxy token. Priority: your own Settings values > config.json > built-in.
```json
{
  "version": 1,
  "proxy": "https://proxy.example/?k={token}&url={url}",
  "proxyToken": "secret",
  "tmdb": "your-tmdb-key",
  "servers": [{ "name": "Plus", "url": "https://fs.plus.net.bd/" }],
  "removeServers": ["http://old.example/"],
  "rows": [{ "title": "Plus shows", "server": "Plus", "type": "show", "sort": "random", "count": 20, "path": "optional substring", "match": "optional regex on title" }]
}
```
Servers in config are added if missing; a server you remove by hand is remembered (`S.dismissed`) and not re-added. Row `server` matches a server name or URL part. `type`: movie|show|any. `sort`: recent (default)|random|az. Note: the file is public on Pages, so a token in it is not secret. Keep real secrets in Settings or point the config URL at a private host.

## UI notes
- Detail view: season folders show breadcrumb, prev/next season buttons and season chips (`showFolder(url, trail)`).
- Continue resumes the exact episode and second (`resumeFrom`). Servers tab = per-server browse + search. Settings: Reset server data keeps servers/proxy/TMDB/list/history.

## Testing (not in repo)
Sandbox cannot reach the user's servers. Tests used local Range+CORS file server, ffmpeg-made samples (E-AC3 multi-audio, HEVC, AVI, SRT/ASS/tx3g subs, 10-bit, 4:4:4) and Playwright (headless Chromium, `--autoplay-policy=no-user-gesture-required`). Real-world timing (audio lag, slow servers) can only be confirmed on the user's PC.

## Open items / ideas
- Confirm audio lag gone on real slow servers (Panchayat S05E01 on fs.plus.net.bd). If not, raise the 250 ms audio gate or auto-resync.
- Confirm Ragnarok video decodes; else add the pixel format from the log.
- Not done: lite TV build, access restriction, Netlify upload, Worker Range support, "treat every video as a title" crawler option.
- Debug accessor `__c` on `Player` is harmless and can be removed.
