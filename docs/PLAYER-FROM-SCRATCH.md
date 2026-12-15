# FTP-Flix web player: build it from scratch

Audience: a human or an agent that must rebuild this app (or a copy for other servers) in one go. It lists what to build, in what order, which parts to copy instead of writing, and every trap that cost time. Read `HANDOFF.md` for the history of how each fix was found.

## 0. What you are building
A personal, Netflix-style web app that browses open-directory servers ("Index of /" pages, nginx/Apache style) and plays their video files in the browser. One static site, no backend. Used on desktop Chrome first; phones work.

Must-haves:
1. Add servers (https or plain http), crawl them into a local index, daily re-index.
2. Library, search, per-server pages, My List, Continue watching, TMDB posters/metadata.
3. Player that plays almost everything: native `<video>` for what Chrome can play, a WebAssembly "compatibility" engine for MKV/AVI/HEVC/AC3/E-AC3/DTS, with audio-track switching, subtitles (external files and embedded), resume to the exact second, VLC hand-off.
4. Works on servers without CORS via a CORS proxy (Cloudflare Worker or `proxy.py`).
5. Remote `config.json` for proxy/token/TMDB key/servers/home rows.

Non-goals: accounts, transcoding on a server, DRM, finding servers.

## 1. Stack and files
Static hosting only (GitHub Pages, Cloudflare Worker assets). No build step.

| File | What |
|---|---|
| `index.html` | the whole app (vanilla JS, about 1400 lines, one `<script>`) |
| `compat.html` | hidden same-origin iframe that hosts the compatibility engine and wraps `fetch` |
| `element-browser.js` | **vendored engine**: [avbridge](https://github.com/keishi/avbridge) (MIT) bundle, patched, see section 6 |
| `libav-*.mjs`, `libav-6.8.8.0-*.wasm.*` | libav.js loaders and wasm decoder builds that ship with avbridge (variants `avbridge` 7 MB and `webcodecs` 2 MB) |
| `LICENSE-avbridge.txt` | keep it |
| `config.json` | remote config (section 9) |
| `proxy.py` | local CORS proxy + static server (`python proxy.py`, port 8787) |
| `docs/engine-patches.diff` | all changes made to the stock avbridge bundle (applies with `patch -p1`) |
| `docs/test-kit/` | sample generator, range server, A/V sync measurer |

**Copy, do not rewrite:** `element-browser.js` (stock bundle + `docs/engine-patches.diff`), `libav-*`, `compat.html`. Obtain the stock bundle from the avbridge release matching libav 6.8.8.0 (or from git history of this repo: first commit of `element-browser.js`, then `patch -p1 < docs/engine-patches.diff`; the result is byte-identical to the current file).

## 2. Build order (each step has a check)
1. **Shell and state.** `LS` = localStorage JSON helper; `S` = app state; `idb` = IndexedDB (`ctgplay`/`kv`) for the index (key `index`) and folder cache (`dir:*`). Check: reload keeps settings.
2. **Fetch layer.** `xfetch(url)`: try direct, on failure retry through the proxy; remember hosts that worked directly (`directHosts`). `proxyUrl()` returns a template containing `{url}` (and optionally `{token}`). `mixed(u)` = https page and http target; `playable(u)` wraps a mixed URL in the proxy unless the host answers directly. Patch `window.fetch` to add a `Content-Range` header when a CORS extension hides it (the engine needs it). Check: list a CORS-enabled server and one without.
3. **Directory parser.** Parse "Index of" HTML with `DOMParser`: rows are `<a href>` entries; skip `../`, sort links (`?C=`), and entries that leave the folder; directories end with `/`; sizes and dates are plain text after the link; decode names with `decodeURIComponent` inside try/catch. Videos by extension (mkv mp4 avi mov m4v webm ts wmv flv mpg), subtitles (srt vtt ass ssa sub). Check: parses the nginx and Apache listing shapes.
4. **Names.** Strip release junk (resolution, codecs, groups, brackets), extract year `(19xx|20xx)`, season/episode with `s(\d+)e(\d+)` or `NxNN`, normalise for matching (`Names.norm`). A folder is a title when it carries a year or contains videos or season folders; treat `Season N`, `Specials`, `Subs` as non-titles.
5. **Crawler/index.** Breadth-first with a worker pool (6-8 parallel), depth limit, `S.items = [{t,u,y,tv,f,...}]` saved to idb, `lastscan` timestamp, daily background reindex, progress bar, per-server `miss` handling so one dead server does not wipe the index. `uniqAll()` dedupes titles across servers by normalised name+year and keeps alternates (`alternates(m)`) for the "other servers" picker.
6. **TMDB.** Search by title+year, cache the result per title in `S.meta`, posters from `image.tmdb.org`. Key priority: user setting > remote config > built-in default (obfuscated, never print it in docs).
7. **UI.** Home (hero, Continue, My List, random movies/shows, per-server rows, config rows), Library grid with filters, Search, Servers tab (per-server page with search and Movies/Shows filter, Show more), Detail (seasons & episodes, section 7), Settings (servers, proxy, TMDB, remote config, Reset server data, sync). Back button must work (`history.replaceState`/`popstate`).
8. **Player shell.** Fullscreen overlay with controls, keyboard shortcuts, volume, speed, fit (contain/cover/fill), tools panel (audio, subtitles, engine, servers, VLC, diagnostics), progress saving every few seconds into `S.prog[url] = {t,d}`, `S.done`, `S.recent[showUrl] = {ep,...}` for Continue.
9. **Compatibility engine.** Section 5 to 6. Check with the sample files from `docs/test-kit/make-samples.sh`.
10. **Subtitles, audio labels, diagnostics, sync.** Sections 7 and 8.
11. **Remote config and PWA niceties.** Section 9.
12. **Deploy.** GitHub Pages from the branch (source = "Deploy from a branch"); do not add a Pages Actions workflow in addition (it fails and shows red while the branch build still deploys). Optionally upload the same files to a Cloudflare Worker with static assets.

## 3. Engine selection (the core idea)
`<video>` native first for mp4/webm/m4v/mov; the compat engine first for mkv/avi/wmv/flv/ts/etc. (`Player > Tools > Engine` overrides). Automatic takeover when native fails (`error` event), when the file plays without sound (`checkSilent`: Chrome plays AC3/DTS files silently), or on a timeout. Strategies inside the compat engine (avbridge decides, `classifyContext` can be wrapped):
- `remux`: mediabunny demux to MSE. H.264 + AAC/MP3 in MKV. Browser decodes everything: best.
- `hybrid`: WebCodecs video (hardware) + libav.js software audio decode (AC3, E-AC3, DTS, TrueHD, Vorbis, ...). Used for most BDIX movies.
- `fallback`: libav.js video **and** audio in wasm (AVI/XviD, WMV, odd codecs). Slowest.
The bundled libav builds have **no AAC decoder**: an AAC track only plays in native/remux. In hybrid/fallback, selecting an AAC track is silent, so the UI must warn (`noSound(track)`) and the English auto-pick must skip tracks that cannot decode.

## 4. Networking rules that decide whether it works
- Plain-http server on the https page: the browser blocks it as mixed content. Options: Chrome site settings "Insecure content: Allow" (then direct works), the Cloudflare proxy (refuses raw IP hosts with 403), or `proxy.py` on the LAN. The server also needs CORS headers, or the user needs a CORS extension.
- Servers saved without scheme get `http://` added; ports must be preserved (`212.200.115.2:8012`); a missing port once sent requests to port 80.
- Never send video bytes through a free Worker proxy if avoidable: listings, subtitles and posters go through it; video plays direct when the server allows.
- Range requests must work (206 + `Content-Range`). If the server ignores Range the read-ahead cache disables itself for that file and falls through to plain fetch.

## 5. compat.html: the iframe protocol (copy it, understand it)
The app creates `<iframe src="./compat.html?v=..">` (same origin, hidden, `pointer-events:none`), awaits `contentWindow.ready` (a promise set by compat.html after importing the engine), creates `<avbridge-video>` inside it, sets `fit`, `src`, `currentTime`, `volume`, `playbackRate`, calls `play()`, listens for `ready`, `error`, `trackschange`. Audio tracks via `AV.audioTracks` (`{id,label,language,codec}`) and `AV.setAudioTrack(id)`; subtitles are drawn by the app (own overlay), not by the engine.

`compat.html` must do four things before importing the engine:
1. **Use the parent's patched `fetch`** (Content-Range fix), but rebuild the Response **inside the iframe realm**. Chunks from a parent-realm stream fail the engine's `instanceof Uint8Array`; the symptom is H.264+AAC MKV stuck at t=0 with "data must be a Uint8Array".
2. **Read-ahead cache.** The engine reads files in sequential 256 KB Range requests, one at a time, so throughput = 256 KB / server latency. With 300 ms latency that is 0.8 MB/s, below a 6 Mbps stream, and audio starves first. Fix: wrap `window.fetch`; for Range requests under 4 MB on http(s) URLs fetch aligned 2 MB blocks, keep 24, prefetch 5 ahead in parallel when access is sequential, serve slices from memory as `206` responses with a correct `Content-Range`. Pass through open-ended and large requests; mark the file `off` if the server answers 200. Measured: 1 of 6 test beeps heard before, 6 of 6 after.
3. **Subtitle tap.** `makeTap(cfg)` parses Matroska Cluster/BlockGroup/SimpleBlock out of the byte stream flowing through fetch and calls `window.__avSub(track, start, end, text)` for the wanted subtitle track numbers. Feed it from both the passthrough and the cache path.
4. **Log capture.** `window.__log` keeps `console.warn/error`, `error` and `unhandledrejection` (1500 chars each) for the diagnostics popup.
Also in the iframe: `import('./element-browser.js?v=<stamp>')` with a version query so a new release is never served from a stale browser cache.

## 6. Engine patches (all in `docs/engine-patches.diff`)
1. **Audio track id mapping** (`__audStreams`, `__streamFor`): app/mediabunny track ids are 1-based, libav stream indices 0-based; in hybrid and fallback map by audio-track order. Without it: "no stream with id 4", wrong default language.
2. **Subtitle pump** (`__subInit`, `__subPump`, gated by `globalThis.__avSubLibav`): read subtitle packets in hybrid/fallback through libav and send raw text to the parent (`w.__avSub`). The parent dedupes (same text within 0.2 s over the last 80 cues) because the tap and the pump can both deliver.
3. **Loader:** dynamic import of `libav-<variant>.mjs?b=<stamp>` with one retry using `?r=<now>` (a stale cached copy threw `ReferenceError: c is not defined`); cache the 7 MB wasm in Cache Storage (`ftpflix-libav-v1`) and pass a blob `wasmurl`; the parent warms that cache about 6 s after load. First play dropped from 29 s to seconds.
4. **Pixel formats** in `laFrameToVideoFrame`: yuvj420/422/444, yuv444p, 10-bit 4:2:0/4:2:2/4:4:4 (ids 62, 64, 68 in current ffmpeg); copy high-bit-depth planes by bytes (`new Uint8Array(row.buffer, row.byteOffset, row.byteLength)`), and throw `Unsupported pixel format <id>` so the id shows up in logs.
5. **Cold-start gate** `waitForBuffer()`: need 250 ms of audio buffered (was 40 ms), release on "video-only grace" only after 2.5 s (was 0.5 s), timeout 4 s.
6. **Output latency** in `AudioOutput.now()`: subtract `min(0.6, peak ctx.outputLatency) + globalThis.__avSync`; use the **peak** (Chrome reports 0 again after a seek), slew at 4 ms per call so nothing jumps. `globalThis.__avAud()` exposes the numbers for diagnostics.
7. **Disable the renderer's PTS re-calibration** (`globalThis.__avNoCalib !== false` keeps `ptsCalibrationUs = 0`). **This was the real cause of the long-standing audio delay.** The stock renderer snapped video PTS to the audio clock on the first painted frame and every 10 s, assuming the queue head should show "now"; when audio started late or the video queue was backed up, that wrong offset was locked in (about 1 s late, then "corrected" at the next re-snap). Audio clock and video PTS are on one media timeline; no re-alignment is needed. Verified on the real PC: perfect sync.
Rule of thumb from this: before adding compensation on top of an engine, read its own auto-corrections.

## 7. App-level behaviours worth copying exactly
- **Resume:** play from the saved second without a visible seek. For the compat engine set `currentTime = at` **before** assigning `src` (seeking while the engine is starting gave a black screen); for native set it on `loadedmetadata`. Do not do both. Continue on the hero/rows calls `resumeFrom(a)`: open the exact episode folder from `S.recent[show].ep`, no season/episode chooser.
- **Detail view seasons:** `showFolder(url, trail)` where `trail = [{n,u}]`. Breadcrumb is a **flat** list of nodes (never nest arrays inside `el(...)` children: they stringify with commas, which printed ",Season 02"). Show "← Show" link, clickable crumbs, previous/next sibling folder buttons and a chip row of sibling folders (parent listing from the cache).
- **External subtitles:** `folder(url)` lists nested `Subs`/`Subtitles` dirs in parallel; match files to the episode by shared name prefix or the season/episode key (`epOf`), English first, max 20; never list other episodes' subs. Convert SRT/ASS to VTT cues in JS (`parseSubs`, `toVtt`), own overlay `#embSub`, size via `--cs`, delay with +/- buttons.
- **Embedded MKV subs:** read the Tracks element from the first 1.5 MB with a Range request (`mkvSubs`) to get track number, language, name, codec; cues arrive through the tap (remux) or the pump (hybrid/fallback). ASS lines: drop the first 8 comma fields, strip `{...}` and `\N`.
- **Embedded MP4 subs (tx3g):** parse `moov` (any position, may be at the end), then read samples with small Range requests (4 concurrent, 4 retries, merged ranges). Also returns audio track names (mdhd language, codec): never show "SoundHandler".
- **Labels:** strip ad tags/domains (`cleanLbl`) from subtitle and audio labels (`[www.1TamilMV.money]`).
- **Audio picker:** English by default; compat auto-switch for MP4 with more than one audio track when Chrome lacks `audioTracks`.
- **VLC:** desktop: download an `.m3u` containing the URL (vlc:// is not registered on Windows), plus Copy link; mobile: intent/vlc:// options.
- **Manual A/V offset:** buttons `«` -250, -50, +50, `»` +250 ms and typed value, stored in `S.avSyncBy[showUrl]`, default `S.avSync` follows the last change; applied as `iframe.contentWindow.__avSync`. A fallback only; the sync should be right without it.
- **Reset server data:** clears index, listings, caches, `directHosts`; keeps servers, proxy, TMDB key, list, history.

## 8. Diagnostics (build this early, it paid for itself)
"Why no sound/subs?" button and a "Why?" button on failures show: strategy and server, played position, video state, audio tracks (selected marked) with warnings for undecodable codecs, the `Audio clock:` line (`__avAud()`: device delay, seen range, buffer, sample rate, context state), subtitle files found, embedded track line counts, the engine log tail. The user pastes it; every hard bug in `HANDOFF.md` was solved from such reports.

## 9. Remote config
`config.json` next to the app is fetched with `cache:'no-store'` at startup, last good copy kept in localStorage, applied before first render; the Settings page has a URL field, "Save & refresh", status and a Proxy token box. Priority: user Settings > config.json > built-in defaults.
```json
{ "version": 1,
  "proxy": "https://proxy.example/?k={token}&url={url}", "proxyToken": "",
  "tmdb": "", "servers": [{"name":"Plus","url":"https://fs.plus.net.bd/"}],
  "removeServers": [], "rows": [{"title":"Plus shows","server":"Plus","type":"show","sort":"random","count":20,"path":"","match":""}] }
```
A server the user removes by hand is remembered in `S.dismissed` and not re-added. Anything in a public Pages file is public; do not put secrets there.

## 10. Test method (do this, do not eyeball)
The sandbox/CI cannot reach the real servers, so build a local rig (`docs/test-kit/`): `make-samples.sh` (beep+flash file, a 6 Mbps 5.1 file, 10-bit, 4:4:4, AAC MKV, 3-language E-AC3), `range-server.js` (Range + CORS, `DELAY`, `THR`, `RLOG`), Playwright scripts. The beep+flash method: video flashes white and audio beeps at the same media times (every 3 s); in the page sample the canvas and an `AnalyserNode` every 5 ms and compare rising edges. A 3 s period avoids the 1 s ambiguity that a 1 s period has. Expected: about -25 ms steady, no drift over 60 s, same after a seek and after resume. Reproduce server problems with `DELAY=300 THR=2500000`.
Regression list to run after every engine change: E-AC3 3-language (default English, switching), HEVC+AC3, XviD AVI (fallback), H.264+AAC MKV (remux), 10-bit, MP4 native, MKV with embedded SRT, MP4 with tx3g, long (4 min) hybrid with subs.
Playwright notes: Chromium with `--autoplay-policy=no-user-gesture-required`; player controls auto-hide, click via `element.click()` in `evaluate`.

## 11. Pitfalls checklist
- Version-query every engine file (`compat.html?v=`, `element-browser.js?v=`, loader `?b=`) or users keep stale code.
- Realm mismatch for `Uint8Array` across iframe and parent.
- AAC is not decodable in the wasm builds; MP4/MKV with only AAC must stay on native/remux.
- Do not call seek on the compat element before it is ready.
- `outputLatency` is 0 right after a seek: keep the peak.
- Do not trust the engine's PTS re-calibration.
- Nested arrays as DOM children print commas.
- GitHub Pages: pick branch deploy **or** an Actions workflow, not both.
- The signing/obfuscation of the built-in TMDB key is not security; never write the key into docs.
- Servers with raw IPs cannot use the Cloudflare proxy.
- Sorting or matching thousands of titles must not touch disk or the DOM per comparison.
