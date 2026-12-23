// node --test web/match. Entering a photo for judging: what a match hands over, and how it is saved.
import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { createServer } from 'node:http';
import test from 'node:test';
import modes from '../../data/match_modes.json' with { type: 'json' };
import themes from '../../data/themes.json' with { type: 'json' };
import { answer, fingerprint, open } from './entries.mjs';
import { Room } from './room.mjs';

const ANA = 'a1'.repeat(16), BEN = 'b2'.repeat(16);
const settle = () => new Promise((ok) => setImmediate(ok));
const pose = (x = 0) => { const b = Buffer.alloc(60); [1, 0, 0, 0, 1, 0, 0, 0, 1, x, 1.6, 0, 2, 5, 0].forEach((v, i) => b.writeFloatLE(v, i * 4)); return b.toString('base64'); };

// Two players who have each taken photos 1 and 2 and sent in their edits.
function match(entries, { finish = true } = {}) {
	let clock = 1000;
	const room = new Room('ABCD', { now: () => clock, entries });
	const wait = (s) => { for (let left = s; left > 0.0001; left -= 0.1) { clock += Math.min(0.1, left); room.tick(); } };
	const join = (name, token) => {
		const got = [], link = { send: (d) => got.push(typeof d === 'string' ? JSON.parse(d) : d), close() {} };
		return { p: room.join(link, { name, token }), link, got, last: (t) => got.filter((m) => m.t === t).at(-1) };
	};
	const people = [join('Ana Lena'), join('Ben')];
	const play = () => {
		for (const q of people) room.hear(q.p, { t: 'ready', on: true });
		wait(modes.theme_seconds + modes.countdown_seconds + 2);
		for (const q of people) { room.hear(q.p, { t: 'shot', n: 1, at: room.time(), pose: pose() }); }
		wait(1);
		for (const q of people) { room.hear(q.p, { t: 'shot', n: 2, at: room.time(), pose: pose(1) }); }
		wait(room.photoEnd() - room.time() + 1);
	};
	const submit = (q) => room.hear(q.p, { t: 'submit', left: 5, edits: { 2: { look: { contrast: 12 }, crop: [0, 0, 1, 1], aspect: 0, angle: 3 } } });
	play();
	if (finish) for (const q of people) submit(q);
	const enter = async (q, n = 2, by = ANA, objective = themes.themes[room.theme].objectives[0]) => { q.got.length = 0; room.hear(q.p, { t: 'enter', n, by, for: objective }); await settle(); return q.last('entered'); };
	return { room, people, wait, join, play, submit, enter };
}
const keep = () => { const saved = []; return { saved, enter: async (e) => { if (saved.some((s) => s.match === e.match && (s.seat === e.seat || s.owner === e.owner))) return 'already'; saved.push(e); return 'ok'; } }; };

test('an entry is what the server recorded, with nobody\'s name in it', async () => {
	const store = keep(), m = match(store.enter), [ana] = m.people;
	const shot = ana.p.shots[1], objective = themes.themes[m.room.theme].objectives[0];
	assert.deepEqual(await m.enter(ana), { t: 'entered', n: 2, ok: true });
	const [e] = store.saved;
	assert.match(e.match, /^[0-9a-f]{8}-[0-9a-f]{4}-4/);
	assert.deepEqual({ ...e, match: '' }, {
		match: '', seat: 0, owner: createHash('sha256').update(ANA).digest('hex'), map: 'evergreen', theme: m.room.theme, objective,
		recipe: { park: themes.parks.evergreen, mode: 'casual', at: shot.at, pose: pose(1), edit: { look: { contrast: 12 }, crop: [0, 0, 1, 1], aspect: 0, angle: 3 } },
	});
	assert.ok(!/Ana|Lena/.test(JSON.stringify(e)) && !JSON.stringify(e).includes(ANA), 'neither the name nor the code itself');
	assert.ok(!m.people[1].got.some((x) => x.t === 'entered'), 'and nobody else hears of it');
});

test('one photo per player and match', async () => {
	const store = keep(), m = match(store.enter), [ana, ben] = m.people;
	const first = m.enter(ana, 1), second = m.enter(ana, 2);
	await Promise.all([first, second]);
	assert.equal(store.saved.length, 1, 'also when both arrive at once');
	assert.deepEqual(await m.enter(ana, 2), { t: 'entered', n: 1, ok: true }, 'the answer names the photo that counts');
	assert.deepEqual(await m.enter(ben, 1, ANA), { t: 'entered', n: 1, ok: false, why: 'already' }, 'not with a second window either');
	assert.equal((await m.enter(ben, 1, BEN)).ok, true, 'others have their own');
	const before = store.saved[0].match;
	m.wait(30);
	assert.equal(m.room.phase, 'lobby');
	m.play();
	m.submit(ana);
	assert.equal((await m.enter(ana)).ok, true, 'and the next match is a new chance');
	assert.notEqual(store.saved.at(-1).match, before);
});

test('only a finished photo of this match can be entered', async () => {
	const store = keep(), m = match(store.enter, { finish: false }), [ana, ben] = m.people;
	const why = async (...a) => (await m.enter(...a)).why;
	assert.equal(await why(ana), 'not now', 'it can still be edited');
	m.submit(ana);
	assert.equal(await why(ana, 7), 'no photo');
	assert.equal(await why(ana, '2'), 'no photo');
	assert.equal(await why(ana, 2, 'Ana'), 'no code');
	assert.equal(await why(ana, 2, null), 'no code');
	assert.equal(await why(ana, 2, ANA, 'the moon'), 'wrong objective');
	assert.equal(await why(m.join('Late')), 'not now', 'somebody who only came to the lobby');
	assert.equal(await why(ben), 'not now');
	assert.equal(store.saved.length, 0);
	assert.equal((await m.enter(ana)).ok, true, 'while the others still edit is fine');
});

test('when saving fails, the player hears it and can try again', async () => {
	const answers = ['failed', 'ok'], m = match(async () => answers.shift()), [ana] = m.people;
	assert.deepEqual(await m.enter(ana), { t: 'entered', n: 2, ok: false, why: 'failed' });
	assert.equal((await m.enter(ana)).ok, true);
});

test('a slow answer from the last match does not touch the next one', async () => {
	let finish;
	const m = match(() => new Promise((ok) => { finish = ok; })), [ana] = m.people;
	await m.enter(ana);
	const late = finish;
	for (const q of m.people) m.submit(q);
	m.wait(30);
	m.play();
	m.submit(ana);
	m.enter(ana, 1);
	late('failed');
	await settle();
	assert.equal(ana.p.entry?.n, 1, 'the new one is still on its way');
});

test('coming back after a drop tells which photo was entered', async () => {
	const m = match(keep().enter), [ana] = m.people;
	assert.equal(ana.last('welcome').entered, 0);
	await m.enter(ana);
	m.room.drop(ana.p, ana.link);
	assert.equal(m.join('Ana', ana.p.token).last('welcome').entered, 2);
});

test('without a database nothing is offered', async () => {
	const m = match(undefined), [ana] = m.people;
	assert.equal(ana.last('room').entries, false);
	assert.equal((await m.enter(ana)).why, 'not now');
	assert.equal(match(keep().enter).people[0].last('room').entries, true);
	assert.equal(open({ url: '', key: 'k' }), null);
	assert.equal(open({ url: 'http://x', key: '' }), null);
});

// --- the database, played by a small server that answers the way Supabase does -------------------

async function database(reply) {
	const heard = [];
	const s = createServer(async (req, res) => {
		let body = '';
		for await (const c of req) body += c;
		heard.push({ method: req.method, url: req.url, key: req.headers.apikey, auth: req.headers.authorization, body: body && JSON.parse(body) });
		reply(res, heard.length);
	});
	await new Promise((ok) => s.listen(0, '127.0.0.1', ok));
	return { heard, url: `http://127.0.0.1:${s.address().port}`, close: () => { s.closeAllConnections(); s.close(); } };
}

test('saving: a new row, one that exists, and a database that is away', async () => {
	const codes = [201, 409, 500, 401];
	const db = await database((res, n) => (codes[n - 1] ? res.writeHead(codes[n - 1]).end(codes[n - 1] === 409 ? '{"code":"23505"}' : '') : undefined)); // the fifth never gets an answer
	const errors = [], quiet = console.error;
	console.error = (...a) => errors.push(a.join(' '));
	try {
		const store = open({ url: db.url, key: 'secret-key', wait: 150 }), entry = { match: 'm', owner: 'o' };
		assert.equal(await store.enter(entry), 'ok');
		assert.deepEqual(db.heard[0], { method: 'POST', url: '/rest/v1/entries', key: 'secret-key', auth: undefined, body: entry });
		assert.equal(await store.enter(entry), 'already');
		for (let i = 0; i < 3; i++) assert.equal(await store.enter(entry), 'failed');
		db.close();
		assert.equal(await store.enter(entry), 'failed', 'paused or unreachable');
		assert.equal(errors.length, 4, 'every failure leaves a line in the log');
		assert.ok(!errors.join().includes('secret-key'), 'without the key');
	} finally { console.error = quiet; db.close(); }
});

test('a player can have everything removed, and only with their own code', async () => {
	const db = await database((res) => res.writeHead(200, { 'Content-Range': '*/3' }).end());
	const web = createServer((req, res) => answer(req, res, open({ url: db.url, key: 'k' })));
	const closed = createServer((req, res) => answer(req, res, null));
	for (const s of [web, closed]) await new Promise((ok) => s.listen(0, '127.0.0.1', ok));
	const ask = (s, body, method = 'POST') => fetch(`http://127.0.0.1:${s.address().port}/api/play`, { method, body });
	try {
		const r = await ask(web, JSON.stringify({ forget: ANA }));
		assert.deepEqual([r.status, await r.json()], [200, { forgotten: 3 }]);
		assert.equal(db.heard[0].method, 'DELETE');
		assert.equal(db.heard[0].url, `/rest/v1/entries?owner=eq.${fingerprint(ANA)}`);
		for (const bad of ['', '{', '{}', 'null', '{"forget":""}', '{"forget":"*"}', '{"forget":["' + ANA + '"]}', JSON.stringify({ forget: ANA + '&owner=neq.x' }), 'x'.repeat(5000)])
			assert.equal((await ask(web, bad)).status, 400, bad.slice(0, 40));
		assert.equal(db.heard.length, 1, 'nothing else ever reaches the database');
		assert.equal((await ask(web, undefined, 'GET')).status, 426);
		assert.equal((await ask(closed, JSON.stringify({ forget: ANA }))).status, 503, 'said honestly when there is no database');
	} finally { for (const s of [web, closed]) { s.closeAllConnections(); s.close(); } db.close(); }
});
