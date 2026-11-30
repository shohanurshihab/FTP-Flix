// Builds index.json by running the real app (index.html) in headless Chromium and calling its own crawl().
// Usage: node tools/crawl.js [servers.json] [out index.json]   (needs: npm i playwright)
const fs = require('fs'), path = require('path'), http = require('http');
const { chromium } = require('playwright');
const root = path.resolve(__dirname, '..');
const serversFile = process.argv[2] || path.join(root, 'servers.json');
const outFile = process.argv[3] || path.join(root, 'index.json');
const servers = JSON.parse(fs.readFileSync(serversFile, 'utf8'));
const MAX_MIN = +process.env.CRAWL_MAX_MIN || 80; // per server

const srv = http.createServer((q, s) => { // tiny static server so the app runs from a normal http origin
  const p = q.url.split('?')[0]; const f = path.join(root, p === '/' ? 'index.html' : p);
  if (!f.startsWith(root) || !fs.existsSync(f) || fs.statSync(f).isDirectory()) { s.writeHead(404); return s.end(); }
  s.writeHead(200, { 'content-type': f.endsWith('.html') ? 'text/html' : 'application/octet-stream' }); fs.createReadStream(f).pipe(s);
});

(async () => {
  await new Promise(r => srv.listen(0, '127.0.0.1', r));
  const base = 'http://127.0.0.1:' + srv.address().port + '/index.html';
  const browser = await chromium.launch({ args: ['--disable-web-security'] });
  const items = [], covered = [];
  for (const sv of servers) {
    const ctx = await browser.newContext();
    await ctx.addInitScript(() => { try { localStorage.setItem('sources', '[]'); } catch (e) {} const f = window.fetch; window.fetch = (u, o = {}) => { if (o.signal) return f(u, o); const ac = new AbortController(); setTimeout(() => ac.abort(), 25000); return f(u, { ...o, signal: ac.signal }); }; }); // no first-run auto scan of the default servers
    const page = await ctx.newPage();
    page.setDefaultTimeout(0);
    await page.route(/workers\.dev/, r => r.abort()); // never fall back to the Cloudflare proxy: it would hide failures and use its quota
    if (process.env.DBG) console.log('goto', base);
    await page.goto(base); if (process.env.DBG) console.log('loaded'); await page.waitForFunction(() => typeof crawl === 'function' && typeof S !== 'undefined');
    const t0 = Date.now();
    const res = await Promise.race([
      page.evaluate(async url => { S.sources = [{ name: 'x', url }]; S.items = []; S.autoIndex = false; S.proxy = ''; try { DEF.p = ''; } catch (e) {} await crawl(true); const ls = LS.get('lastscan', {}); return { items: S.items, n: ls.n || 0, fail: ls.fail || 0, failed: ls.failed || [] }; }, sv.url),
      new Promise(r => setTimeout(() => r({ items: [], n: 0, fail: 0, failed: [], timeout: true }), MAX_MIN * 6e4)),
    ]).catch(e => ({ items: [], n: 0, fail: 0, failed: [], error: String(e).slice(0, 120) }));
    const ok = res.items.length > 0 && res.fail <= Math.max(3, res.items.length * 0.02);
    console.log((ok ? 'OK   ' : 'SKIP ') + sv.url + ' titles=' + res.items.length + ' failedFolders=' + res.fail + ' ' + Math.round((Date.now() - t0) / 1000) + 's' + (res.timeout ? ' TIMEOUT' : '') + (res.error ? ' ' + res.error : ''));
    if (ok) { covered.push({ url: sv.url, n: res.items.length, fail: res.fail }); items.push(...res.items); }
    await page.context().close();
  }
  await browser.close(); srv.close();
  items.sort((a, b) => b.m - a.m);
  if (!covered.length) { console.log('No server could be indexed; leaving index.json untouched.'); return; }
  fs.writeFileSync(outFile, JSON.stringify({ v: 1, built: Date.now(), servers: covered, items }));
  console.log('Wrote ' + outFile + ': ' + items.length + ' titles from ' + covered.length + ' server(s)');
})().catch(e => { console.error(e); process.exit(1); });
