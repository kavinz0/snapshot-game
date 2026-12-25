// node --test web/match. Bots in a room: when they come, who runs them, and what they may not do.
import assert from 'node:assert/strict';
import test from 'node:test';
import bots from '../../data/bots.json' with { type: 'json' };
import modes from '../../data/match_modes.json' with { type: 'json' };
import { cleanName, Room } from './room.mjs';

const fill = modes.modes.casual.bots;
function setup(n, { ranked, ...options } = {}) {
	let clock = 1000;
	const room = new Room('ABCD', { ...options, now: () => clock });
	if (ranked) room.config = { ...room.config, ranked }; // ranked modes are still closed
	const people = [];
	const add = (token) => {
		const got = [];
		const link = { send: (d) => got.push(typeof d === 'string' ? JSON.parse(d) : d), close() {} };
		const p = room.join(link, { name: `P${people.length + 1}`, token });
		const me = { p, link, got, last: (t) => got.filter((m) => m.t === t).at(-1), all: (t) => got.filter((m) => m.t === t) };
		people.push(me);
		return me;
	};
	for (let i = 0; i < n; i++) add();
	const wait = (s) => { for (let left = s; left > 0.0001; left -= 0.1) { clock += Math.min(0.1, left); room.tick(); } };
	return { room, people, add, wait, seats: () => people[0].last('room').players, bots: () => people[0].last('room').players.filter((p) => p.bot) };
}
const pose = (x = 0, z = 0) => {
	const b = Buffer.alloc(60);
	[1, 0, 0, 0, 1, 0, 0, 0, 1, x, 1.6, z, 1, 5, 0].forEach((v, i) => b.writeFloatLE(v, i * 4));
	return b.toString('base64');
};
const step = (slot, x, z) => { const b = Buffer.alloc(13); b[0] = slot; b.writeInt16LE(x * 100, 1); b.writeInt16LE(z * 100, 5); return b; };
const steps = (...of) => Buffer.concat([Buffer.from([5]), ...of]);
const small = (slot, n) => Buffer.concat([Buffer.from([6, slot, n]), Buffer.alloc(100, 7)]);
const into = (m) => { m.wait(fill.wait_seconds + fill.start_seconds + modes.theme_seconds + 3 + 1); assert.equal(m.room.phase, 'match'); };

test('a quick match looks for people first, then bots take the free seats, with a label', () => {
	const m = setup(1, { open: true });
	assert.ok(m.people[0].last('room').fill > 1000, 'the player is told when');
	m.wait(fill.wait_seconds - 1);
	assert.equal(m.seats().length, 1, 'nobody but the player while it is still looking');
	m.wait(1.5);
	assert.equal(m.seats().length, fill.seats);
	assert.ok(m.bots().length === fill.seats - 1 && m.bots().every((b) => bots.tiers[b.bot.tier] && bots.styles[b.bot.style]), 'each says that it is a bot, and which');
	assert.ok(!m.seats()[0].bot, 'and the player is none');
	assert.equal(new Set(m.seats().map((p) => p.name)).size, fill.seats, 'no name twice');
	assert.equal(m.room.phase, 'lobby', 'there is time to see who is there');
	m.wait(fill.start_seconds);
	assert.equal(m.room.phase, 'match');
	assert.equal(m.people[0].all('take').length, fill.seats - 1, 'the only browser runs them all');
});

test('people who come later get the seat of a bot', () => {
	const m = setup(1, { open: true });
	m.wait(fill.wait_seconds + 1);
	m.add();
	assert.equal(m.seats().length, fill.seats);
	assert.equal(m.bots().length, fill.seats - 2);
	for (let i = 0; i < 6; i++) m.add();
	assert.equal(m.seats().length, 8);
	assert.equal(m.bots().length, 0);
});

test('after a match with bots alone, the next one starts when the player wants it', () => {
	const m = setup(1, { open: true });
	into(m);
	m.wait(400);
	assert.equal(m.room.phase, 'lobby', 'an empty chair in front of the screen plays no matches');
	m.room.hear(m.people[0].p, { t: 'ready', on: true });
	m.wait(0.1);
	assert.equal(m.room.phase, 'match');
	assert.equal(m.bots().length, fill.seats - 1);
});

test('an empty room forgets its bots', () => {
	const m = setup(1, { open: true });
	m.wait(fill.wait_seconds + 1);
	m.room.leave(m.people[0].p);
	m.wait(1);
	const next = m.add();
	assert.equal(next.last('room').players.length, 1);
	assert.ok(next.last('room').fill > 0);
});

test('no bots where nobody asked for them: private matches, and never in ranked play', () => {
	const m = setup(1);
	m.wait(120);
	assert.equal(m.seats().length, 1);
	const r = setup(1, { open: true, ranked: true });
	r.wait(600);
	assert.equal(r.seats().length, 1);
	assert.equal(r.people[0].last('room').fill, 0, 'and no promise either');
	r.room.hear(r.people[0].p, { t: 'bots', of: ['casual'] });
	assert.equal(r.seats().length, 1);
	assert.ok(Object.values(modes.modes).every((mode) => !(mode.ranked && mode.bots)));
});

test('the host of a private match can invite bots, nobody else', () => {
	const m = setup(2);
	m.room.hear(m.people[1].p, { t: 'bots', of: ['expert'] });
	assert.equal(m.bots().length, 0);
	m.room.hear(m.people[0].p, { t: 'bots', of: ['expert', 'casual', 'nonsense', 'skilled'] });
	assert.deepEqual(m.bots().map((b) => b.bot.tier), ['expert', 'casual', 'skilled']);
	const before = m.bots().map((b) => b.name);
	m.room.hear(m.people[0].p, { t: 'bots', of: ['expert', 'skilled'] });
	assert.deepEqual(m.bots().map((b) => b.name), [before[0], before[2]], 'the others stay who they are');
	m.room.hear(m.people[0].p, { t: 'bots', of: Array(20).fill('casual') });
	assert.equal(m.seats().length, 8);
	const late = m.add();
	assert.ok(late.p && m.seats().length === 8, 'a friend still gets in');
});

test('one player and a bot are enough for a match', () => {
	const m = setup(1);
	m.room.hear(m.people[0].p, { t: 'bots', of: ['casual'] });
	m.room.hear(m.people[0].p, { t: 'ready', on: true });
	m.wait(0.1);
	assert.equal(m.room.phase, 'match');
});

test('the work is spread over the browsers, and nobody can speak for a bot of somebody else', () => {
	const m = setup(2, { open: true });
	into(m);
	const mine = m.people.map((q) => q.all('take').map((t) => t.slot));
	assert.deepEqual(mine.map((l) => l.length), [1, 1]);
	const bot = [...m.room.players.values()].find((p) => p.slot === mine[0][0]);
	m.room.hear(m.people[1].p, { t: 'shot', as: bot.slot, n: 1, at: m.room.time(), pose: pose() });
	m.room.hear(m.people[1].p, { t: 'shot', as: m.people[0].p.slot, n: 1, at: m.room.time(), pose: pose() });
	assert.equal(bot.shots.length + m.people[0].p.shots.length, 0);
	m.room.hear(m.people[0].p, { t: 'shot', as: bot.slot, n: 1, at: m.room.time(), pose: pose() });
	assert.equal(bot.shots.length, 1);
	m.room.hearBinary(m.people[0].p, steps(step(bot.slot, 1, 1), step(m.people[1].p.slot, 2, 2)));
	assert.ok(bot.move && !m.people[1].p.move, 'only its own bots move');
});

test('a bot keeps to the rules of a player', () => {
	const m = setup(1, { open: true });
	into(m);
	const me = m.people[0], slot = me.all('take')[0].slot;
	const bot = [...m.room.players.values()].find((p) => p.slot === slot);
	const shoot = (n, more = {}) => m.room.hear(me.p, { t: 'shot', as: slot, n, at: m.room.time(), pose: pose(), ...more });
	m.room.hearBinary(me.p, steps(step(slot, 0, 0)));
	shoot(1, { pose: pose(80, 0) });
	assert.equal(me.last('refused').why, 'too far away');
	assert.equal(me.last('refused').as, slot, 'its browser learns which bot was refused');
	m.wait(1);
	m.room.hearBinary(me.p, steps(step(slot, 60, 0)));
	assert.equal(bot.at.x, 0, 'nobody is that fast');
	for (let n = 1; n <= 11; n++) { shoot(n); m.wait(0.4); }
	assert.equal(bot.shots.length, 10);
	assert.equal(me.last('refused').why, 'no camera uses left');
});

test('a bot enters no photo, counts no points and starts nothing', async () => {
	const saved = [];
	const m = setup(1, { open: true, entries: async (e) => (saved.push(e), 'ok') });
	into(m);
	const me = m.people[0], slot = me.all('take')[0].slot;
	m.room.hear(me.p, { t: 'shot', as: slot, n: 1, at: m.room.time(), pose: pose() });
	const bot = [...m.room.players.values()].find((p) => p.slot === slot);
	m.wait(modes.modes.casual.photo_seconds);
	m.room.hear(me.p, { t: 'submit', as: slot, left: 5, edits: {} });
	assert.ok(bot.done);
	await m.room.hear(me.p, { t: 'enter', as: slot, n: 1, for: 'duck', by: 'x'.repeat(32) });
	m.room.hear(me.p, { t: 'scores', as: slot, of: [] });
	assert.equal(saved.length, 0);
	assert.equal(bot.votes, null);
});

test('its photos reach everybody and its result says that it is a bot', () => {
	const m = setup(1, { open: true });
	into(m);
	const me = m.people[0], slot = me.all('take')[0].slot;
	m.room.hear(me.p, { t: 'shot', as: slot, n: 1, at: m.room.time(), pose: pose() });
	m.wait(modes.modes.casual.photo_seconds);
	m.room.hearBinary(me.p, small(slot, 1));
	m.wait(0.3);
	assert.deepEqual([...me.got.filter((b) => Buffer.isBuffer(b) && b[0] === 4)[0].subarray(0, 3)], [4, slot, 1]);
	for (const p of [undefined, ...me.all('take').map((t) => t.slot)]) m.room.hear(me.p, { t: 'submit', as: p, left: 1, edits: {} });
	m.wait(0.1);
	assert.equal(m.room.phase, 'scoring', 'nobody waits when all are done');
	assert.equal(me.last('locked').players.find((p) => p.slot === slot).shots.length, 1);
	m.room.hear(me.p, { t: 'scores', of: m.seats().map((p) => ({ slot: p.slot, total: 100 + p.slot, exact: 100, photos: [] })) });
	m.wait(0.1);
	const list = me.last('results').list;
	assert.equal(list.length, fill.seats);
	assert.ok(list.every((e) => Boolean(e.bot) === (e.slot !== me.p.slot)));
});

test('when a browser goes away, another one takes over its bots', () => {
	const m = setup(2, { open: true });
	into(m);
	const [a, b] = m.people, slot = a.all('take')[0].slot;
	m.room.hearBinary(a.p, steps(step(slot, 3, 4)));
	m.room.hear(a.p, { t: 'shot', as: slot, n: 1, at: m.room.time(), pose: pose(3, 4) });
	m.room.drop(a.p, a.link);
	const t = b.last('take');
	assert.equal(t.slot, slot);
	assert.deepEqual([t.shots.length, t.shots[0].n, t.at.x, t.at.z], [1, 1, 3, 4], 'it knows what the bot has done');
	m.wait(1);
	m.room.hear(b.p, { t: 'shot', as: slot, n: 2, at: m.room.time(), pose: pose(3, 4) });
	m.room.hear(a.p, { t: 'shot', as: slot, n: 3, at: m.room.time(), pose: pose(3, 4) });
	assert.equal([...m.room.players.values()].find((p) => p.slot === slot).shots.length, 2);
});

test('alone and offline for a moment: the bots wait for their browser', () => {
	const m = setup(1, { open: true });
	into(m);
	const a = m.people[0], slot = a.all('take')[0].slot;
	m.room.hear(a.p, { t: 'shot', as: slot, n: 1, at: m.room.time(), pose: pose() });
	m.room.drop(a.p, a.link);
	m.wait(4);
	const taken = m.room.time() - 2;
	const back = m.add(a.p.token);
	assert.deepEqual(back.all('take').map((t) => t.slot).sort(), a.all('take').map((t) => t.slot).sort());
	m.room.hear(back.p, { t: 'shot', as: slot, n: 2, at: taken, pose: pose() });
	assert.equal([...m.room.players.values()].find((p) => p.slot === slot).shots.length, 2, 'what it did meanwhile still counts');
});

test('a bot can be disrupted, for as long as anybody', () => {
	const m = setup(1, { open: true });
	into(m);
	const me = m.people[0], slot = me.all('take')[0].slot;
	const b = Buffer.alloc(13); b[0] = 1;
	m.room.hearBinary(me.p, b);
	m.room.hearBinary(me.p, steps(step(slot, 2, 0)));
	m.room.hear(me.p, { t: 'flash', slot });
	assert.equal(me.last('flashed').slot, slot);
	m.wait(0.6);
	m.room.hear(me.p, { t: 'shot', as: slot, n: 1, at: m.room.time(), pose: pose() });
	assert.equal(me.last('refused').why, 'disrupted');
});

test('nobody can call themselves a bot, or a bot a person', () => {
	assert.equal(cleanName('Pixel (bot)'), 'Pixel bot');
	const m = setup(1, { open: true });
	m.wait(fill.wait_seconds + 1);
	assert.ok(m.bots().every((b) => bots.names.includes(b.name)));
});
