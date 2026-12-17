// CORS proxy for FTP-Flix with video Range support. Paste into a Cloudflare Worker (Edit code), Deploy.
// Use https://YOUR-WORKER.workers.dev/?url={url} as the proxy in FTP-Flix > Settings.
export default { async fetch(req) {
  const cors = { 'Access-Control-Allow-Origin': '*', 'Access-Control-Allow-Headers': '*', 'Access-Control-Allow-Methods': 'GET,HEAD,OPTIONS', 'Access-Control-Expose-Headers': 'Content-Length,Content-Range,Accept-Ranges,Content-Type' };
  if (req.method === 'OPTIONS') return new Response(null, { status: 204, headers: cors });
  const u = new URL(req.url).searchParams.get('url');
  if (!u) return new Response('CORS proxy ready. Use ?url=https://...', { headers: cors });
  const h = { 'User-Agent': 'Mozilla/5.0' }; const rg = req.headers.get('Range'); if (rg) h['Range'] = rg;   // forward Range: needed for 206 Partial Content
  const r = await fetch(u, { method: req.method === 'HEAD' ? 'HEAD' : 'GET', headers: h, redirect: 'follow' });
  const out = new Headers();
  for (const k of ['content-type', 'content-length', 'content-range', 'accept-ranges', 'last-modified', 'etag']) { const v = r.headers.get(k); if (v) out.set(k, v); }
  if (!out.has('accept-ranges')) out.set('accept-ranges', 'bytes');
  for (const k in cors) out.set(k, cors[k]);
  return new Response(r.body, { status: r.status, headers: out });
} }
