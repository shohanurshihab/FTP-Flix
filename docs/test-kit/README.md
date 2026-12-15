# Test kit (not used by the app)
Everything runs on one machine; the sandbox/CI cannot reach the real BDIX servers.

1. `sh make-samples.sh` creates the sample media (needs ffmpeg).
2. `node range-server.js <dir> 8100` serves the files with Range + CORS. Env: `DELAY=300` (ms latency per request), `THR=2500000` (bytes/s limit), `RLOG=file` (log Range requests). Run a second copy as `DELAY=300 THR=2500000 node range-server.js <dir> 8101` for a slow "server".
3. `python3 -m http.server 8102` in the repo root serves the app.
4. `npm i playwright` then:
   - `F=beep3.mkv node measure-sync.js` prints the audio-minus-video edge offsets in ms (steady about -25 ms is good; add `U=http://localhost:8101/` for the slow server, `SEEK=40` to seek after 9 s, `RESUME=30` to start from a saved position). The first number is unpaired, ignore it.
   - `RESUME=30 F=beep3.mkv node resume-probe.js` prints time/paused/strategy every 2 s (time must advance from about 31).
Pass criteria: all samples play, no page errors, offsets about -25 ms, 6 of 6 beeps on the slow server.
Playwright notes: launch chromium with `--autoplay-policy=no-user-gesture-required`; use a context with `proxy: {server:'http://127.0.0.1:1', bypass:'*'}` when the machine has a proxy.
