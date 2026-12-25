// node --test web/match. Who meets whom in ranked play, and several server copies with one queue.
import assert from 'node:assert/strict';
import test from 'node:test';
import rules from '../../data/ranked.json' with { type: 'json' };
import { start } from '../../tools/stand_in_database.mjs';
import { groups, outlook, Queue } from './queue.mjs';
import { open } from './ranks.mjs';

const id = (n) => n.toString(16).padStart(64, '0');
const one = (n, more = {}) => ({ owner: id(n), mmr: 1500, points: 600, trip: 0.05, waited: 0, ...more });
const many = (n, more = () => ({})) => Array.from({ length: n }, (_, i) => one(i + 1, more(i)));
const sizes = (list) => groups(list).map((g) => g.length);

test('eight alike start at once, fewer only after a while, never two', () => {
	assert.deepEqual(sizes(many(8)), [8]);
	assert.deepEqual(sizes(many(7)), []);
	assert.deepEqual(sizes(many(6, () => ({ waited: 16 }))), [6]);
	assert.deepEqual(sizes(many(4, () => ({ waited: 16 }))), []);
	assert.deepEqual(sizes(many(4, () => ({ waited: 31 }))), [4]);
	assert.deepEqual(sizes(many(3, () => ({ waited: 31 }))), []);
	assert.deepEqual(sizes(many(3, () => ({ waited: 61 }))), [3]);
	assert.deepEqual(sizes(many(2, () => ({ waited: 9999 }))), []);
	assert.deepEqual(sizes(many(19)), [8, 8]);
});

test('similar skill first, wider with time, and both sides have to accept it', () => {
	const with_star = (mmr, waited) => [...many(3, () => ({ waited: 61 })), one(9, { mmr, waited })];
	assert.equal(groups(with_star(1590, 0))[0].length, 4);
	assert.equal(groups(with_star(1750, 0))[0].length, 3, 'whoever has just come waits for somebody alike');
	assert.equal(groups(with_star(1750, 45))[0].length, 4, 'and accepts more after a while');
	assert.deepEqual(sizes(many(3, (i) => ({ mmr: 1000 + i * 600, points: null, waited: 9999 }))), [], 'some matches would never be fair');
});

test('everybody in a match is close to everybody else', () => {
	const list = many(12, (i) => ({ mmr: 1200 + i * 50, waited: i === 6 ? 40 : 39 })); // the first one to be served is in the middle
	assert.ok(groups(list).length);
	for (const g of groups(list)) {
		const mmrs = g.map((o) => list.find((q) => q.owner === o).mmr);
		assert.ok(Math.max(...mmrs) - Math.min(...mmrs) <= rules.queue.width.start + 40 * rules.queue.width.per_second);
	}
});

test('visible ranks stay within two tiers, and slow lines meet fast ones later', () => {
	const last = (more) => groups([...many(3, () => ({ waited: 61 })), one(9, { waited: 61, ...more })])[0].length;
	assert.equal(last({ points: 1300 }), 3);
	assert.equal(last({ points: 1100 }), 4);
	assert.equal(last({ points: null }), 4, 'a player without a rank only has a rating');
	assert.equal(last({ trip: 0.4 }), 4, 'after a minute the line does not matter');
	assert.equal(groups([...many(8), one(9, { trip: 0.4 })])[0].length, 8);
	assert.equal(groups([...many(7), one(9, { trip: 0.4 })]).length, 0);
});

test('whoever waits longest is served first, and nobody is in two matches', () => {
	const list = many(11, (i) => ({ waited: i === 10 ? 14 : 1 }));
	const all = groups(list).flat();
	assert.ok(all.includes(id(11)));
	assert.equal(new Set(all).size, all.length);
});

test('the player hears how many are looking, never a guess about the time', () => {
	const list = [...many(3), one(9, { mmr: 2400 })];
	assert.deepEqual(outlook(list[0], list), { looking: 4, near: 3, need: 8 });
	assert.deepEqual(outlook(list[3], list), { looking: 4, near: 1, need: 8 });
	assert.deepEqual(outlook({ ...list[3], waited: 70 }, list), { looking: 4, near: 1, need: 3 });
});

// --- with the database -----------------------------------------------------------------------------

// Two copies of the server. Each step() is what a copy does every two seconds.
async function copies(t) {
	const db = await start(0);
	t.after(db.close);
	const store = open({ url: db.url, key: 'k' }), rooms = [];
	const copy = (name) => {
		return new Queue({ store, server: name, every: 0, host: (code, guests) => { const room = { code, guests, in: [] }; rooms.push(room); return { room, close: () => rooms.splice(rooms.indexOf(room), 1) }; } });
	};
	const add = async (queue, n) => {
		const heard = [];
		const p = { owner: id(n), say: (m) => heard.push(m), trip: () => 0.05, enter: (room) => { room.in.push(id(n)); heard.push({ t: 'in', room: room.code }); } };
		await queue.add(p);
		return { ...p, heard, last: (type) => heard.filter((m) => m.t === type).at(-1) };
	};
	return { db, store, rooms, one: copy('one'), two: copy('two'), add };
}

test('players on two copies of the server find each other', async (t) => {
	const m = await copies(t), here = [], there = [];
	for (let n = 1; n <= 5; n++) here.push(await m.add(m.one, n));
	await m.one.step();
	assert.deepEqual(here[0].last('queue'), { t: 'queue', waited: 0, looking: 5, near: 5, need: 8 });
	for (let n = 6; n <= 8; n++) there.push(await m.add(m.two, n));
	await m.two.step();
	assert.equal(m.rooms.length, 1);
	const [room] = m.rooms;
	assert.match(room.code, /^[A-Z]{8}$/);
	assert.deepEqual([...room.guests.keys()].sort(), Array.from({ length: 8 }, (_, i) => id(i + 1)));
	assert.equal(room.in.length, 3, 'those of the same copy are in');
	assert.equal(here[0].last('go'), undefined);
	await m.one.step();
	assert.deepEqual(here.map((p) => p.last('go')), here.map(() => ({ t: 'go', room: room.code })), 'the others are told where');
	assert.equal(m.rooms.length, 1);
	assert.equal(m.one.size + m.two.size, 0);
});

test('two copies that act at the same moment never place anybody twice', async (t) => {
	const m = await copies(t);
	for (let n = 1; n <= 4; n++) { await m.add(m.one, n); await m.add(m.two, n + 4); }
	let open, here = 0;
	const both = new Promise((ok) => { open = ok; }); // each looks only when the other one's players are there too
	const wait = async (...a) => { await m.store.wait(...a); if (++here === 2) open(); await both; return m.store.wait(...a); };
	m.one.store = m.two.store = { ...m.store, wait };
	await Promise.all([m.one.step(), m.two.step()]);
	assert.equal(m.db.calls.length, 2 + 4 + 2, 'both tried');
	assert.equal(m.rooms.length, 1);
	assert.equal(m.db.queue.filter((q) => q.room === m.rooms[0].code).length, 8);
});

test('leaving the queue takes effect, also for the other copies', async (t) => {
	const m = await copies(t);
	const p = await m.add(m.one, 1);
	await m.one.step();
	m.one.remove(p.owner);
	await m.one.step();
	assert.equal(m.db.queue.length, 0);
});

test('while the last match runs there is no second one', async (t) => {
	const m = await copies(t);
	for (let n = 1; n <= 8; n++) await m.add(m.one, n);
	await m.one.step();
	const p = await m.add(m.two, 3);
	await m.two.step();
	assert.deepEqual(p.last('go'), { t: 'go', room: m.rooms[0].code }, 'a closed page finds back');
	const left = await m.add(m.two, 4);
	left.left = true;
	m.two.waiting.get(id(4)).left = true;
	await m.two.step();
	assert.deepEqual(left.last('queue'), { t: 'queue', busy: true }, 'whoever has left waits until it is over');
	await m.store.release(m.rooms[0].code);
	await m.two.step();
	assert.equal(left.last('queue').looking, 1);
	for (let n = 11; n <= 17; n++) await m.add(m.one, n);
	await m.one.step(); // the other copy finds the next match for them
	assert.equal(m.rooms.length, 2);
	await m.two.step();
	assert.deepEqual(left.last('go'), { t: 'go', room: m.rooms[1].code }, 'and gets into the next one, wherever it is');
});

test('without the database everybody hears that ranked play is away', async (t) => {
	const m = await copies(t), p = await m.add(m.one, 1);
	m.db.close();
	const log = console.error;
	console.error = () => {};
	await m.one.step();
	console.error = log;
	assert.deepEqual(p.last('queue'), { t: 'queue', away: true });
});
