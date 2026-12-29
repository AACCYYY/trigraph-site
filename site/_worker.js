// The website's small server part: video streaming and the /buy link.
const SHOP = 'https://payhip.com/b/qXlny';      // the Payhip product link
const SUPPORT = '';   // a separate tip link; empty means use the shop

// Sill sales, reported by Payhip and read by the owner's iPhone widget. Needs the KV binding SALES and the secret PAYHIP_KEY.
const PRODUCT = 'qXlny', CURRENCY = 'USD', BEFORE = 2500;   // BEFORE: cents earned before this was set up
const TOTAL = '/sales-af0f3aa37571d9cfef54a747.json';

export default {
  async fetch(request, env) {
    const path = new URL(request.url).pathname;
    if (path === '/buy') return Response.redirect(SHOP || new URL('/', request.url).href, 302);
    if (path === '/support') return Response.redirect(SUPPORT || SHOP || new URL('/', request.url).href, 302);
    if (path === '/suggest') return Response.redirect('https://payhip.com/SillACY/contact', 302);   // the app's idea link
    if (path === '/update') return Response.redirect(new URL('/help#update', request.url).href, 302);   // the app's update link
    // Opening /me once stops this browser being counted as a visitor.
    if (path === '/me') return new Response('<!doctype html><meta name="viewport" content="width=device-width"><meta name="robots" content="noindex"><title>Not counted</title><body style="font:18px system-ui;padding:3rem">This browser is no longer counted as a visitor. <a href="/">Open Sill</a>', {
      headers: { 'content-type': 'text/html; charset=utf-8', 'cache-control': 'no-store', 'set-cookie': 'notrack=1; Path=/; Max-Age=34560000; Secure; SameSite=Lax' }
    });
    if (path === '/payhip') return sale(request, env);
    if (path === TOTAL) return total(env);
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

const cents = v => Math.round(Number(v)) || 0;
const sha256 = async text => [...new Uint8Array(await crypto.subtle.digest('SHA-256', new TextEncoder().encode(text)))].map(b => b.toString(16).padStart(2, '0')).join('');

// Each sale is one entry, so a repeated message is never counted twice. Only the amount is kept, nothing about the buyer.
async function sale(request, env) {
  if (request.method !== 'POST') return new Response('POST only', { status: 405 });
  if (!env.SALES || !env.PAYHIP_KEY) return new Response('Not set up', { status: 503 });
  let e;
  try { e = await request.json(); } catch { return new Response('Bad request', { status: 400 }); }
  if (!e || e.signature !== await sha256(env.PAYHIP_KEY.trim())) return new Response('Wrong signature', { status: 403 });
  const ours = Array.isArray(e.items) && e.items.some(i => i.product_key === PRODUCT);
  if (!ours || !e.id || !['paid', 'refunded'].includes(e.type) || e.currency !== CURRENCY || cents(e.price) <= 0) return new Response('Ignored');
  const key = 'sale:' + e.id, refunded = e.type === 'refunded';
  // A late "paid" message must not undo a refund.
  if (!refunded && (await env.SALES.getWithMetadata(key)).metadata?.refunded) return new Response('OK');
  const net = cents(e.price) - cents(e.stripe_fee) - cents(e.payhip_fee) - (refunded ? cents(e.amount_refunded) : 0);
  await env.SALES.put(key, '1', { metadata: { net, refunded } });
  return new Response('OK');
}

async function total(env) {
  if (!env.SALES) return new Response('Not set up', { status: 503 });
  let sum = BEFORE, cursor;
  do {
    const page = await env.SALES.list({ prefix: 'sale:', cursor });
    for (const k of page.keys) sum += k.metadata?.net ?? 0;
    cursor = page.list_complete ? null : page.cursor;
  } while (cursor);
  return Response.json({ cents: sum, currency: CURRENCY }, { headers: { 'cache-control': 'no-store', 'x-robots-tag': 'noindex' } });
}
