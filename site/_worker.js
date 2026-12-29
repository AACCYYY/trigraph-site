// The website's small server part: video streaming and the /buy link.
const SHOP = 'https://payhip.com/b/qXlny';      // the Payhip product link
const SUPPORT = '';   // a separate tip link; empty means use the shop

export default {
  async fetch(request, env) {
    const path = new URL(request.url).pathname;
    if (path === '/buy') return Response.redirect(SHOP || new URL('/', request.url).href, 302);
    if (path === '/support') return Response.redirect(SUPPORT || SHOP || new URL('/', request.url).href, 302);
    // Opening /me once stops this browser being counted as a visitor.
    if (path === '/me') return new Response('<!doctype html><meta name="viewport" content="width=device-width"><meta name="robots" content="noindex"><title>Not counted</title><body style="font:18px system-ui;padding:3rem">This browser is no longer counted as a visitor. <a href="/">Open Sill</a>', {
      headers: { 'content-type': 'text/html; charset=utf-8', 'cache-control': 'no-store', 'set-cookie': 'notrack=1; Path=/; Max-Age=34560000; Secure; SameSite=Lax' }
    });
    if (path.endsWith('.mp4')) return video(request, env);
    return env.ASSETS.fetch(request);
  }
};

// Safari and iOS only play video from servers that answer byte-range requests.
async function video(request, env) {
  const res = await env.ASSETS.fetch(new Request(request.url, { method: 'GET' }));
  if (!res.ok) return res;
  const h = new Headers({ 'content-type': 'video/mp4', 'accept-ranges': 'bytes', 'cache-control': 'public, max-age=3600' });
  if (res.headers.get('etag')) h.set('etag', res.headers.get('etag'));
  const buf = await res.arrayBuffer(), size = buf.byteLength, head = request.method === 'HEAD';
  const m = /^bytes=(\d*)-(\d*)$/.exec(request.headers.get('range') || '');
  if (!m || (!m[1] && !m[2])) { h.set('content-length', size); return new Response(head ? null : buf, { headers: h }); }
  const start = m[1] ? +m[1] : Math.max(0, size - +m[2]);
  const end = m[1] && m[2] ? Math.min(+m[2], size - 1) : size - 1;
  if (start >= size || start > end) { h.set('content-range', `bytes */${size}`); return new Response(null, { status: 416, headers: h }); }
  h.set('content-range', `bytes ${start}-${end}/${size}`); h.set('content-length', end - start + 1);
  return new Response(head ? null : buf.slice(start, end + 1), { status: 206, headers: h });
}
