// Photos entered for judging, kept in a Supabase database. Only this server talks to it, with a
// secret key from the environment. Without the key there is no database and the game offers nothing.
import { createHash } from 'node:crypto';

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

// Plain requests to the address of the match server: {"forget": code} removes all entries of one player.
export async function answer(req, res, entries) {
	const say = (status, m) => res.writeHead(status, { 'Content-Type': 'application/json', 'Cache-Control': 'no-store' }).end(JSON.stringify(m));
	if (req.method !== 'POST') return res.writeHead(426, { 'Content-Type': 'text/plain' }).end('This address only speaks WebSocket.');
	let text = '', owner = '';
	for await (const part of req) if ((text += part).length > 200) break;
	try { owner = fingerprint(JSON.parse(text)?.forget); } catch { /* not JSON */ }
	if (!owner) return say(400, { why: 'no code' });
	const forgotten = entries ? await entries.forget(owner) : -1;
	return forgotten < 0 ? say(503, { why: 'not now' }) : say(200, { forgotten });
}
