// node --test web/match. A ranked match from the arrival of its players to their new ranks.
import assert from 'node:assert/strict';
import test from 'node:test';
import modes from '../../data/match_modes.json' with { type: 'json' };
import rules from '../../data/ranked.json' with { type: 'json' };
import themes from '../../data/themes.json' with { type: 'json' };
import { start } from '../../tools/stand_in_database.mjs';
import { answer, fingerprint } from './entries.mjs';
import { open, profile, rate } from './ranks.mjs';
import { Room } from './room.mjs';

const code = (n) => String(n).repeat(32), id = (n) => fingerprint(code(n));
const settle = () => new Promise((ok) => setImmediate(ok));

function setup(n, { points = 700, mode = 'gold', rated = async () => null } = {}) {
	let clock = 1000;
	const reports = [], guests = new Map(Array.from({ length: n }, (_, i) => [id(i + 1), { points, mmr: 1550 }]));
	const room = new Room('ABCDEFGH', { mode, guests, now: () => clock, rated: async (r) => { reports.push(r); return rated(r); } });
	const join = (i, more = {}) => {
		const got = [], link = { send: (d) => got.push(typeof d === 'string' ? JSON.parse(d) : d), close() { link.closed = true; } };
		const p = room.join(link, { name: `P${i}`, owner: id(i), ...more });
		return { p, link, got, last: (t) => got.filter((m) => m.t === t).at(-1), all: (t) => got.filter((m) => m.t === t) };
	};
	const wait = (s) => { for (let left = s; left > 0.0001; left -= 0.1) { clock += Math.min(0.1, left); room.tick(); } };
	const totals = (list) => list.map((total, slot) => ({ slot, total, exact: total + 0.25, photos: [total > 80 ? 80 : 0, 70, 0, 0, 0] }));
	const play = (people, list, votes = () => totals(list)) => {
		wait(rules.queue.start_seconds + modes.theme_seconds + 1);
		assert.equal(room.phase, 'match');
		wait(room.photoEnd() - room.time() + 1);
		for (const q of people) if (!q.p.gone) room.hear(q.p, { t: 'submit', left: 5, edits: {} });
		wait(0.2);
		assert.equal(room.phase, 'scoring');
		people.forEach((q, i) => { if (q.p.link) room.hear(q.p, { t: 'scores', of: votes(i) }); });
		wait(25);
	};
	return { room, join, wait, play, totals, reports, guests };
}

test('it starts by itself when everybody has arrived, timed for the tier, without anybody\'s wishes', () => {
	const m = setup(3), people = [1, 2, 3].map((i) => m.join(i));
	const said = people[0].last('room');
	assert.equal(said.mode, 'gold');
	assert.equal(said.guests, 3);
	assert.deepEqual(said.players.map((p) => p.points), [700, 700, 700]);
	assert.ok(!JSON.stringify(people[0].got).includes('mmr') && !JSON.stringify(people[0].got).includes('1550'), 'the hidden rating is not in any message');
	for (const t of ['start', 'bots', 'theme', 'ready']) m.room.hear(people[0].p, { t, on: true, of: ['expert'], id: 'quiet_moments' });
	m.wait(1);
	assert.equal(m.room.phase, 'lobby', 'the host has no say');
	assert.equal(m.room.players.size, 3, 'and gets no bots');
	assert.equal(m.room.wish, '');
	m.wait(rules.queue.start_seconds);
	assert.equal(m.room.phase, 'match');
	assert.ok(themes.themes[m.room.theme].ranked);
	assert.equal(m.room.config.photo_seconds, modes.modes.gold.photo_seconds);
});

test('nobody else gets in, and one player has one place', () => {
	const m = setup(3), ana = m.join(1);
	assert.equal(m.join(7).p, null);
	assert.equal(m.join(7, { owner: undefined }).p, null);
	const again = m.join(1);
	assert.equal(again.p, ana.p);
	assert.ok(ana.link.closed);
	assert.equal(m.room.players.size, 1);
});

test('it goes on without someone who does not come, but never with two', () => {
	const m = setup(4);
	[1, 2, 3].forEach((i) => m.join(i));
	m.wait(rules.queue.arrive_seconds - 1);
	assert.equal(m.room.phase, 'lobby');
	m.wait(rules.queue.start_seconds + 2);
	assert.equal(m.room.phase, 'match');
	const few = setup(3), two = [1, 2].map((i) => few.join(i));
	few.wait(rules.queue.arrive_seconds + rules.queue.start_seconds + 1);
	assert.ok(two.every((p) => p.last('cancelled')));
	assert.deepEqual(few.reports, [null], 'their places in the queue are free again');
	assert.equal(few.room.phase, 'lobby');
	few.wait(60);
	assert.deepEqual(few.reports, [null]);
});

test('the result goes to the ratings once, and everybody hears their own news', async () => {
	const news = (r) => r.list.map((e) => ({ seat: e.seat, change: 10 - e.place }));
	const m = setup(3, { rated: async (r) => news(r) }), people = [1, 2, 3].map((i) => m.join(i));
	m.play(people, [200, 400, 300]);
	await settle();
	assert.equal(m.reports.length, 1);
	const [r] = m.reports;
	assert.deepEqual(r.list.map((e) => [e.seat, e.owner, e.place, e.total, e.done]), [[1, id(2), 1, 400, 2], [2, id(3), 2, 300, 2], [0, id(1), 3, 200, 2]]);
	assert.equal(r.mode, 'gold');
	assert.equal(r.map, 'evergreen');
	assert.equal(r.theme, m.room.theme);
	assert.ok(!('id' in r) && !JSON.stringify(r).includes(m.room.matchId), 'nothing that would lead from a photo for the judges to a rank');
	assert.equal(people[0].last('results').rated, true);
	assert.deepEqual(people.map((p) => p.all('rank')), [[{ t: 'rank', change: 7 }], [{ t: 'rank', change: 9 }], [{ t: 'rank', change: 8 }]]);
	assert.ok(!JSON.stringify(people.map((p) => p.got)).includes(id(1)), 'no fingerprint in any message');
	m.wait(100);
	assert.equal(m.room.phase, 'lobby', 'one room, one match');
	assert.equal(m.reports.length, 1);
	const back = m.join(1);
	assert.equal(back.last('results').list.length, 3);
	assert.equal(back.last('rank').change, 7, 'whoever lost the line just then hears it when they are back');
});

test('two devices have to agree on every result, and most of them', async () => {
	const m = setup(3), people = [1, 2, 3].map((i) => m.join(i));
	const liar = (i) => (i === 0 ? m.totals([510, 0, 0]) : m.totals([200, 400, 300]));
	m.play(people, null, liar);
	assert.deepEqual(m.reports[0].list.map((e) => e.seat), [1, 2, 0], 'one that lies changes nothing');
	const n = setup(3), three = [1, 2, 3].map((i) => n.join(i));
	n.play(three, null, (i) => n.totals([200 + i, 400, 300]));
	await settle();
	assert.deepEqual(n.reports, [null], 'nobody\'s rank changes when one result stays open');
	assert.equal(three[0].last('results').rated, false);
	assert.deepEqual(three[0].last('rank'), { t: 'rank', why: 'open' });
	const o = setup(3), all = [1, 2, 3].map((i) => o.join(i));
	o.wait(20);
	o.room.drop(all[1].p, all[1].link);
	o.room.drop(all[2].p, all[2].link);
	o.wait(o.room.editEnd() - o.room.time() + 3);
	o.room.hear(all[0].p, { t: 'scores', of: o.totals([510, 0, 0]) });
	o.wait(25);
	assert.deepEqual(o.reports, [null], 'one device alone decides nothing');
});

test('whoever leaves is last and cannot come back, a lost line can', () => {
	const m = setup(4), people = [1, 2, 3, 4].map((i) => m.join(i));
	m.wait(rules.queue.start_seconds + modes.theme_seconds + 5);
	m.room.hear(people[0].p, { t: 'leave' });
	assert.equal(m.join(1).p, null);
	m.room.drop(people[1].p, people[1].link);
	m.wait(5);
	people[1] = m.join(2);
	assert.ok(people[1].p.in);
	m.wait(m.room.photoEnd() - m.room.time() + 1);
	for (const q of people.slice(1)) m.room.hear(q.p, { t: 'submit', left: 5, edits: {} });
	m.wait(0.2);
	for (const q of people.slice(1)) m.room.hear(q.p, { t: 'scores', of: m.totals([500, 200, 300, 100]) });
	m.wait(1);
	assert.deepEqual(m.reports[0].list.map((e) => [e.seat, e.place]), [[2, 1], [1, 2], [3, 3], [0, 4]]);
	assert.equal(people[1].last('results').list.at(-1).gone, true);
});

test('leaving before it starts is allowed and frees the place', () => {
	const m = setup(4), people = [1, 2, 3, 4].map((i) => m.join(i));
	m.room.hear(people[3].p, { t: 'leave' });
	m.wait(rules.queue.start_seconds + 0.5);
	assert.equal(m.room.phase, 'match');
	assert.equal(m.room.playing().length, 3);
	assert.equal(m.join(4).p, null);
});

test('when the database does not answer the player is told that nothing changed', async () => {
	const m = setup(3, { rated: async () => undefined }), people = [1, 2, 3].map((i) => m.join(i));
	m.play(people, [200, 400, 300]);
	await settle();
	assert.deepEqual(people[0].last('rank'), { t: 'rank', why: 'failed' });
});

// --- with the database -----------------------------------------------------------------------------

const report = (...totals) => ({ mode: 'gold', map: 'evergreen', theme: 'golden_hour', list: totals.map((total, i) => ({ seat: i, owner: id(i + 1), place: i + 1, total, photos: [80, 80, 80, 0, 0], done: 3 })) });

test('ranks are saved together, counted from what the database knows', async (t) => {
	const db = await start(0), store = open({ url: db.url, key: 'k' });
	t.after(db.close);
	for (let i = 1; i <= rules.placements; i++) {
		const news = await rate(store, report(400, 300, 200));
		assert.equal(news[0].placement, i);
		assert.ok(!JSON.stringify(news).includes('mmr') && !JSON.stringify(news).includes(id(1)));
	}
	const [first] = await rate(store, report(400, 300, 200));
	assert.ok(first.change > 0 && first.after === first.before + first.change);
	assert.equal(first.season_peak, first.after);
	const mine = await profile(store, code(1));
	assert.equal(mine.offered, true);
	assert.equal(mine.player.points, first.after);
	assert.equal(mine.matches.length, 6);
	assert.equal(mine.matches[0].change, first.change);
	assert.ok(!/mmr|recent/.test(JSON.stringify(mine)), 'the hidden rating does not leave the server');
	assert.deepEqual((await profile(store, code(8))).player, null);
	assert.equal(db.calls.every(([, key]) => key === 'k'), true);
});

test('saving is tried again, and never counts twice', async (t) => {
	const db = await start(0), store = open({ url: db.url, key: 'k' }), log = console.error;
	t.after(() => { db.close(); console.error = log; });
	console.error = () => {};
	let calls = 0;
	const lossy = { ...store, save: async (...a) => { const said = await store.save(...a); return ++calls === 1 ? undefined : said; } }; // saved, but the answer got lost
	const news = await rate(lossy, report(400, 300, 200), 1);
	assert.equal(calls, 2);
	assert.equal(news[0].placement, 1);
	assert.equal(db.ranks.players.get(id(1)).games, 1);
	assert.equal(await rate({ ...store, save: async () => undefined }, report(1, 1, 1), 1), undefined);
	assert.equal(await rate({ ...store, rows: async () => undefined }, report(1, 1, 1), 1), undefined);
});

test('plain requests: the profile, and deleting it', async (t) => {
	const db = await start(0), store = open({ url: db.url, key: 'k' });
	t.after(db.close);
	await rate(store, report(400, 300, 200));
	const ask = async (body, ranks = store) => {
		let out;
		const res = { writeHead(status) { out = { status }; return res; }, end(text) { Object.assign(out, JSON.parse(text)); } };
		await answer(Object.assign([JSON.stringify(body)], { method: 'POST' }), res, null, ranks);
		return out;
	};
	assert.equal((await ask({ rank: code(1) })).player.games, 1);
	assert.equal((await ask({ rank: '' })).offered, true, 'somebody new hears that there is ranked play');
	assert.deepEqual(await ask({ rank: code(1) }, null), { status: 200, offered: false });
	assert.deepEqual(await ask({ forget_rank: code(1) }), { status: 200, forgotten: 1 });
	assert.equal((await ask({ rank: code(1) })).player, null);
	assert.equal((await ask({ forget_rank: 'Ana' })).status, 400);
	db.queue.push({ owner: id(2), room: 'ABCDEFGH', seen: Date.now() / 1000 });
	assert.deepEqual(await ask({ forget_rank: code(2) }), { status: 409, why: 'in a match' });
	assert.equal(open({ url: '', key: 'k' }), null);
	assert.equal(open({ url: 'http://x', key: '' }), null);
});
