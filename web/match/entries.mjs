// Photos entered for judging, kept in a Supabase database. Only this server talks to it, with a
// secret key from the environment. Without the key there is no database and the game offers nothing.
import { createHash } from 'node:crypto';
import { profile } from './ranks.mjs';

// A browser makes up a random code for itself. The database only ever sees this fingerprint of it.
export const fingerprint = (code) => (typeof code === 'string' && /^[0-9a-f]{32}$/.test(code) ? createHash('sha256').update(code).digest('hex') : '');

export function open({ url = process.env.SUPABASE_URL, key = process.env.SUPABASE_SECRET_KEY, wait = 6000 } = {}) {
	if (!url || !key) return null;
	const ask = (method, query, prefer, body) => fetch(`${url}/rest/v1/entries${query}`, {
		method, headers: { apikey: key, 'Content-Type': 'application/json', Prefer: prefer }, body: body && JSON.stringify(body), signal: AbortSignal.timeout(wait),
	});
	const fail = (what, why) => { console.error('entries', what, why); };
	return {
		async enter(entry) { // the table itself allows one photo per seat and per player in a match
			try {
				const r = await ask('POST', '', 'return=minimal', entry);
				if (r.ok) return 'ok';
				if (r.status === 409) return 'already';
				fail('enter', r.status);
			} catch (e) { fail('enter', e.name); }
			return 'failed';
		},
		async forget(owner) { // how many are gone, or -1
			try {
				const r = await ask('DELETE', `?owner=eq.${owner}`, 'return=minimal,count=exact');
				if (r.ok) return Number(r.headers.get('content-range')?.split('/')[1] ?? 0) || 0;
				fail('forget', r.status);
			} catch (e) { fail('forget', e.name); }
			return -1;
		},
	};
}

// Plain requests to the address of the match server: {"forget": code} removes all entries of one player,
// {"rank": code} tells how they stand in ranked play, {"forget_rank": code} removes that.
export async function answer(req, res, entries, ranks) {
	const say = (status, m) => res.writeHead(status, { 'Content-Type': 'application/json', 'Cache-Control': 'no-store' }).end(JSON.stringify(m));
	if (req.method !== 'POST') return res.writeHead(426, { 'Content-Type': 'text/plain' }).end('This address only speaks WebSocket.');
	let text = '', m;
	for await (const part of req) if ((text += part).length > 200) break;
	try { m = JSON.parse(text); } catch { /* not JSON */ }
	if (typeof m?.rank === 'string') return say(200, await profile(ranks, m.rank));
	const store = m?.forget_rank === undefined ? entries : ranks, owner = fingerprint(m?.forget_rank ?? m?.forget);
	if (!owner) return say(400, { why: 'no code' });
	const forgotten = await store?.forget(owner) ?? -2;
	if (forgotten === -1 && store === ranks) return say(409, { why: 'in a match' }); // it still needs them
	return forgotten < 0 ? say(503, { why: 'not now' }) : say(200, { forgotten });
}
