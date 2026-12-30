// The website's small server part: it counts how many games reach each rule. Nothing about the player is kept:
// no address, no device, no cookie, just "one more" added to a number for that day.
// Needs a D1 database bound as COUNTS. Without it the game works the same and nothing is counted.
const EVENTS = { rule: [1, 10], hint: [1, 10], left: [1, 10], won: [10, 10], trip: [1, 9], pack: [1, 9], day: [1, 2] };
const WHO = ['', 'Nana Nuran', 'Mert', 'The snowman', 'Chef Colette', 'Baron Viktor', 'Commander Deniz', 'Osman', 'The three cats', 'The pilot'];

export default {
  async fetch(request, env) {
    const path = new URL(request.url).pathname;
    if (path === '/hit') return hit(request, env);
    if (path === '/stats') return stats(env);
    // Opening /me once stops this browser being counted.
    if (path === '/me') return new Response(page('Not counted', '<h1>Not counted</h1><p>Games in this browser are no longer counted. <a href="/">Play One Bag</a></p>'), {
      headers: { ...HTML, 'set-cookie': 'notrack=1; Path=/; Max-Age=34560000; Secure; SameSite=Lax' }
    });
    return env.ASSETS.fetch(request);
  }
};

const HTML = { 'content-type': 'text/html; charset=utf-8', 'cache-control': 'no-store', 'x-robots-tag': 'noindex' };
const TABLE = 'CREATE TABLE IF NOT EXISTS counts (day TEXT, e TEXT, n INTEGER, total INTEGER, PRIMARY KEY (day, e, n))';

async function hit(request, env) {
  if (request.method !== 'POST') return new Response('POST only', { status: 405 });
  if (request.headers.get('origin') !== new URL(request.url).origin) return new Response('Not from the game', { status: 403 });
  if (!env.COUNTS) return new Response(null, { status: 204 });
  let b;
  try { b = JSON.parse((await request.text()).slice(0, 200)); } catch { return new Response('Bad request', { status: 400 }); }
  const range = Object.hasOwn(EVENTS, b?.e) && EVENTS[b.e];
  if (!range || !Number.isInteger(b.n) || b.n < range[0] || b.n > range[1]) return new Response('Bad request', { status: 400 });
  await env.COUNTS.batch([
    env.COUNTS.prepare(TABLE),
    env.COUNTS.prepare('INSERT INTO counts VALUES (?1, ?2, ?3, 1) ON CONFLICT DO UPDATE SET total = total + 1').bind(new Date().toISOString().slice(0, 10), b.e, b.n)
  ]);
  return new Response(null, { status: 204 });
}

async function stats(env) {
  if (!env.COUNTS) return new Response(page('One Bag numbers', '<h1>Not counting yet</h1><p>The database isn’t connected.</p>'), { headers: HTML });
  const [, r, d] = await env.COUNTS.batch([env.COUNTS.prepare(TABLE), env.COUNTS.prepare('SELECT e, n, SUM(total) AS total FROM counts GROUP BY e, n'), env.COUNTS.prepare("SELECT day, total FROM counts WHERE e = 'rule' AND n = 1 ORDER BY day DESC LIMIT 14")]);
  const get = (e, n) => r.results.find(x => x.e === e && x.n === n)?.total || 0, games = get('rule', 1), won = get('won', 10), pc = x => games ? Math.round(100 * x / games) : 0;
  let worst = 0, drop = 0;
  const rows = Array.from({ length: 10 }, (_, i) => { const n = i + 1, got = get('rule', n), next = n < 10 ? get('rule', n + 1) : won, lost = Math.max(0, got - next); if (lost > drop) { drop = lost; worst = n; } return { n, got, lost }; });
  const body = `<h1>One Bag numbers</h1><p class="big"><b>${games}</b> game${games === 1 ? '' : 's'} started, <b>${won}</b> finished</p>` +
    (worst ? `<p>Most people stop at <b>rule ${worst}</b>: ${drop} got there and no further.</p>` : '<p>No games counted yet.</p>') +
    `<div class="t">${rows.map(x => `<div${x.n === worst ? ' class="w"' : ''}><span>Rule ${x.n}</span><i><u style="width:${Math.min(100, pc(x.got))}%"></u></i><b>${x.got}</b><small>${x.lost ? x.lost + ' stopped' : ''}</small></div>`).join('')}</div>` +
    `<h2>Other passengers</h2><p>${WHO.slice(1).map((w, i) => `${w}: <b>${get('trip', i + 1)}</b> started, <b>${get('pack', i + 1)}</b> packed`).join('<br>')}</p><h2>Bag of the day</h2><p><b>${get('day', 1)}</b> started, <b>${get('day', 2)}</b> packed</p>` +
    `<h2>Games started each day</h2><p>${d.results.map(x => `${x.day}: <b>${x.total}</b>`).join('<br>') || 'None yet'}</p><p class="s">Counts games, not people. Someone who is still playing shows as stopped. Browsers that opened /me aren’t counted. Days are in UTC.</p>`;
  return new Response(page('One Bag numbers', body), { headers: HTML });
}

const page = (title, body) => `<!doctype html><html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><meta name="robots" content="noindex"><title>${title}</title><style>body{margin:0;background:#f8c74f;color:#2a1a2e;font:18px/1.5 system-ui,sans-serif;padding:32px 18px}body>*{max-width:620px;margin-inline:auto}h1{font-size:34px;line-height:1.1;margin-block:0 10px}h2{font-size:21px;margin-block:32px 6px}.big{font-size:22px}.t{background:#fffdf4;padding:14px 16px;border-radius:14px}.t div{display:grid;grid-template-columns:66px minmax(0,1fr) 44px 92px;gap:10px;align-items:center;min-height:36px}.t i{height:16px;background:#2a1a2e1a;border-radius:4px;overflow:hidden}.t u{display:block;height:100%;background:#23908f}.w u{background:#d23a24}.t b{text-align:right}small{font-size:14px}.s{font-size:15px}a{color:inherit}</style>${body}</html>`;
