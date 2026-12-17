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
7. Renderer PTS calibration disabled (`globalThis.__avNoCalib`, default on; set `false` to restore). The stock renderer snapped video PTS to the audio clock on the first painted frame and again every 10 s, assuming the queue head should show *now*. When audio started late or the video queue was backed up, that locked in a constant A/V offset ("about 1 s late, then corrected" at the next re-snap). Audio clock and video PTS share one media timeline, so no re-alignment is needed. Local result: offset about -25 ms steady over 55 s, seeks and resume in sync. **Confirmed by the user on the real PC (Panchayat S05E01 on fs.plus.net.bd): perfect sync.**
6. `laFrameToVideoFrame`: handles more pixel formats (yuvj420/422/444, yuv444p, 10-bit 4:2:0/4:2:2/4:4:4) and copies high-bit-depth planes by bytes. Unknown formats now throw `Unsupported pixel format <id>` so the id is visible in the engine log. (Cause of the "Record of Ragnarok" log spam; could not reproduce a failing file locally, so the exact format of that file is unconfirmed. If it still fails, the number in the log says which format to add.)

## Read-ahead (compat.html)
The engine reads big files in sequential 256 KB Range requests, one at a time, so on servers with latency throughput = 256 KB / latency; high-bitrate files starved (audio first, long startup desync). `compat.html` now wraps `fetch` with a block cache: 2 MB blocks, 5 fetched ahead in parallel, 24 kept; small Range requests are served from memory, open-ended / large requests and servers without Range pass through. Test: `beepbig.mkv` (720p 6 Mbps, 5.1 E-AC3, beep + flash every 3 s) on a server with 300 ms latency and 2.5 MB/s: before 1 of 6 beeps heard, after 6 of 6 in sync.

## Subtitles
- External: `folder()` lists nested Subs dirs; `subsFor()` matches by file prefix or SxE key; English first, max 20.
- Embedded MKV: `mkvSubs()` reads Tracks header; remux path parsed by tap in compat.html, hybrid path by the libav pump. MP4 tx3g: `mp4Subs()` (Range reads of samples). Shown in own overlay `#embSub`.
- Labels are cleaned of ad tags/URLs (`cleanLbl`, e.g. `[www.1TamilMV.money]`).
- "Why no sound/subs?" button opens a diagnostic report (`diagData()`); paste it when something fails.

## Manual A/V offset
Player bar: `«` -250 ms, `Picture -50ms`, `Picture +50ms`, `»` +250 ms, `Sync` (type ms). Positive = picture later (sound arrives late). Stored per show in `S.avSyncBy[movieUrl]`; `S.avSync` is the default for shows without their own (it follows the last change, so a device-level offset carries to new shows). Applied to the engine as `__avSync`. Needed because a constant offset remains on some files (kept as a fallback; the real cause of the Panchayat delay was the renderer re-calibration, item 7 above).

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
- A/V sync confirmed good by the user after the calibration fix. If a delay ever returns, check `__avNoCalib`, the 'Audio clock' line in the diagnostics report, and the read-ahead cache first.
- Confirm Ragnarok video decodes; else add the pixel format from the log.
- Not done: lite TV build, access restriction, Netlify upload, Worker Range support, "treat every video as a title" crawler option.
- Debug accessor `__c` on `Player` is harmless and can be removed.

## History: what went wrong and how it was fixed (in order)
Each entry: symptom -> cause -> fix. Use it to recognise a regression quickly.

1. **E-AC3/AC3 files silent or wrong language (hybrid/fallback).** Cause: avbridge track ids are 1-based, libav stream indices 0-based, so "no stream with id 4" and the wrong default track. Fix: `__audStreams`/`__streamFor` mapping in element-browser.js (verified with a 3-language E-AC3 file).
2. **H.264+AAC MKV never played (stuck at t=0, "data must be a Uint8Array").** Cause: the iframe used the parent's `fetch`, so chunks were parent-realm Uint8Arrays and failed the engine's `instanceof` checks. Fix: compat.html rebuilds the Response with iframe-realm chunks.
3. **AAC track selected in hybrid/fallback = silence.** Cause: the bundled libav builds have no AAC decoder. Fix: AAC only plays in native/remux; the UI warns (`noSound`), the English pick skips undecodable tracks, and diagnostics explain it.
4. **Subtitles from other episodes listed, many files showed none.** Cause: `subsFor` returned every sub in the folder and ignored nested Subs dirs and embedded tracks. Fix: matching by file prefix / SxE key, parallel nested listing, then embedded subtitle support (MKV via a byte tap and a libav pump, MP4 tx3g via Range reads of samples) with own overlay.
5. **Embedded subs sparse or flickering in hybrid.** Cause: the engine exposed almost no subtitle cues in hybrid. Fix: libav subtitle pump feeding the parent, parent-side dedupe.
6. **"Open in VLC" did nothing on desktop.** Cause: the vlc:// scheme is not registered on Windows. Fix: .m3u download as the primary action, copy link as the second.
7. **http (IP) servers failed.** Cause: mixed content on https, the Cloudflare Worker refuses raw IPs (403), and servers lacking CORS headers. Fix: direct-first fetch with proxy fallback, `playable()`/`directHosts`, clear settings hint (allow insecure content, CORS extension, or run proxy.py).
8. **Continue asked to choose season/episode.** Fix: `resumeFrom` opens the exact episode folder and the saved second.
9. **Audio labelled "SoundHandler".** Fix: MP4 audio labels from mdhd language/codec (`mp4Aud`).
10. **Loader error `c is not defined` (stale cached libav-avbridge.mjs) and 29 s start.** Fix: cache-busted import with one retry, 7 MB wasm cached in Cache Storage and warmed in the background.
11. **First audio/video desync (about 1 s at start).** Cause (partial): cold-start gate released on a 500 ms video-only grace before audio arrived. Fix: gate waits for 250 ms of audio, grace 2.5 s. Added output-latency compensation and the manual picture offset as a safety net.
12. **Video error "Unsupported pixel format" (Record of Ragnarok).** Cause: the frame converter knew only a few 8-bit formats. Fix: added yuvj420/422/444, yuv444p and 10-bit 4:2:0/4:2:2/4:4:4, copies high-bit-depth planes by bytes, error now prints the numeric format id.
13. **High-bitrate files lose audio / drift on slower servers.** Cause: the engine read the file in 256 KB pieces, one request at a time, so throughput = 256 KB / server latency (below the stream rate on 300 ms latency). Fix: read-ahead block cache in compat.html (2 MB blocks, 5 ahead, 24 kept). Reproduced and verified with a 6 Mbps 5.1 test file (1 of 6 beeps heard before, 6 of 6 after).
14. **Continue showed a black screen in compat mode.** Cause: the saved position was applied during engine start-up. Fix: set `currentTime` before `src` for the compat engine so playback starts at the saved position.
15. **Audio offset after seeking.** Mitigation: keep the peak `outputLatency` instead of the instantaneous value (Chrome reports 0 again after a graph restart). Part of the user-visible issue; the main cause was item 16.
16. **Constant audio delay on the real files (the long-running Panchayat problem).** Cause: the stock avbridge video renderer re-calibrated video PTS to the audio clock on the first painted frame and every 10 s, assuming the queue head should show "now". When audio started late or the video queue was backed up, that wrong offset was locked in until the next re-snap (hence "about 1 s late, then corrected"). Container timing was fine (ffprobe start times all 0) and device delay was only 40 ms. Fix: re-calibration disabled (`__avNoCalib`). User confirmed perfect sync.
17. **Season navigation / breadcrumb.** Cause: the breadcrumb built nested arrays that rendered as ",Season 02". Fix: flat breadcrumb, previous/next season buttons and season chips.
18. **Ad tags in track names** like `[www.1TamilMV.money]`. Fix: `cleanLbl` strips URLs/domains from subtitle and audio labels.
19. **GitHub "Deploy static content to Pages" workflow shows red.** The workflow's deploy step fails with "Fetching artifact metadata failed". Pages still publishes through the branch build ("pages build and deployment" succeeds), so the site is fine; the workflow looks redundant. Not removed yet (an attempt to delete it was blocked by a safety check; remove `.github/workflows/static.yml` if wanted).

### Lessons
- Measure instead of guessing: a beep + flash test file (flash and tone at the same media time, edges compared in the page) with an artificially slow server reproduced items 13 and 16-style problems locally. Test files and scripts lived in the session scratchpad and are not in the repo.
- Look at the engine's own "helpful" corrections (calibration, grace gates) before adding more compensation on top.
- The sandbox cannot reach the user's servers; real-world confirmation always comes from the user's PC and the "Why no sound/subs?" report.

## Rebuild guide
`docs/PLAYER-FROM-SCRATCH.md` is the one-shot spec for rebuilding this app; `docs/engine-patches.diff` applies to the stock avbridge bundle (`patch -p1`, result is byte-identical to `element-browser.js`); `docs/test-kit/` holds the sample generator and the A/V sync measurer. Keep the three in step when the engine changes (regenerate the diff with `git diff <first element-browser.js commit> HEAD -- element-browser.js`).


## Movi engine (beta, added 2026-12-16)
`begin('movi', ...)` mounts a `<movi-player controls>` inside `#pl` (class `movi` hides our bottom bar; `Leave Movi` button in the top bar). `MV` holds the element; `saveProg` reads `MV || V`. Guards: `checkSilent`, the audio auto-switch and the multi-audio MP4 switch ignore Movi mode. Never auto-selected (`pickEngine` returns movi only if `S.engine==='movi'`). 25 s watchdog and the `error` event call `leaveMovi()`. Test hook: `window.__MOVI_URL` overrides the CDN URL (module must be served with CORS and a JS MIME type). Not integrated with our subtitle/audio menus: Movi uses its own.

## Reading servers that send no CORS headers (added 2026-12-17)
Symptom (user, Chrome, no CORS extension): compatibility mode and Movi cannot read the file; E-AC3/10-bit files end in the normal player with no sound or no picture.
- `directOk(url)` does a 1-byte Range fetch. If it fails and a proxy is configured, `fail()` retries compat through the Cloudflare proxy even when 'stream video through proxy' is off (that setting now only adds the retry on other fetch errors). Movi does the same before setting its `src`.
- `viaProxy(url)` builds the proxied link as `.../video.<ext>?url=...`. Reason: with a bare `/?url=...` the engine could not tell the container and the hybrid (E-AC3) engine failed to start ('hybrid failed (undefined)'). The proxy ignores the path. `playable()` (mixed content) uses it too.
- The diagnostics report has an 'Attempts' section listing what failed before (compat error, proxy retry, normal player) plus the last engine log lines.
- Test: `range-server.js` copy without Access-Control-Allow-Origin (port 8105) + a proxy that adds CORS (8106); E-AC3 and 10-bit files then play in the hybrid engine (and in Movi).

### Proxy must support Range (found 2026-12-17)
Real report: 'libav HTTP reader ... does not support HTTP Range requests (server returned 200 for a Range probe)' and 'probe took 502487ms'. The deployed Worker was the old README version that does not forward `Range`. Now: `proxyRange(url)` checks for a 206 before using the proxy for video; if not, the player stops at once with 'Update proxy' (modal `workerHelp()` with the code in `docs/cloudflare-worker.js`) instead of downloading the whole file. Settings > CORS proxy has Test proxy / New Worker code. The result is cached per proxy+origin host so a server without Range cannot mark the proxy as old.
