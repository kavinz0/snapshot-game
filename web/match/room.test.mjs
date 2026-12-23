// node --test web/match. Whole matches on a clock that the test moves.
import { readFileSync } from 'node:fs';
import assert from 'node:assert/strict';
import test from 'node:test';
import modes from '../../data/match_modes.json' with { type: 'json' };
import catalog from '../../data/objectives.json' with { type: 'json' };
import themes from '../../data/themes.json' with { type: 'json' };
import { cleanName, Room } from './room.mjs';

function setup(n, options = {}) {
	let clock = 1000;
	const room = new Room('ABCD', { ...options, now: () => clock });
	const people = [];
	const add = (name = `P${people.length + 1}`, token, more = {}) => {
		const got = [];
		const link = { send: (d) => got.push(typeof d === 'string' ? JSON.parse(d) : d), close() { link.closed = true; } };
		const p = room.join(link, { name, token, ...more });
		const me = { p, link, got, last: (t) => got.filter((m) => m.t === t).at(-1), bytes: (k) => got.filter((m) => Buffer.isBuffer(m) && m[0] === k) };
		if (!token) people.push(me);
		return me;
	};
	for (let i = 0; i < n; i++) add();
	const wait = (s) => { for (let left = s; left > 0.0001; left -= 0.1) { clock += Math.min(0.1, left); room.tick(); } };
	const jump = (s) => { clock += s; room.tick(); };
	return { room, people, add, wait, jump, get clock() { return clock; } };
}

const pose = (x = 0, z = 0, zoom = 1) => {
	const b = Buffer.alloc(60);
	[1, 0, 0, 0, 1, 0, 0, 0, 1, x, 1.6, z, zoom, 5, 0].forEach((v, i) => b.writeFloatLE(v, i * 4));
	return b.toString('base64');
};
const move = (x, z) => { const b = Buffer.alloc(13); b[0] = 1; b.writeInt16LE(x * 100, 1); b.writeInt16LE(z * 100, 5); return b; };
const small = (n) => Buffer.concat([Buffer.from([3, n]), Buffer.alloc(100, 7)]);
const shoot = (m, me, n, at = m.room.time()) => m.room.hear(me.p, { t: 'shot', n, at, pose: pose() });
const ready = (m) => { for (const q of m.people) m.room.hear(q.p, { t: 'ready', on: true }); m.wait(0.1); };
const start = (m) => { ready(m); m.wait(modes.theme_seconds - 1.5); }; // everybody has read the theme, the countdown is near

test('eight players, one whole casual match', () => {
	const m = setup(8);
	assert.equal(m.people[7].last('room').players.length, 8);
	assert.equal(m.room.join({ send() {} }, { name: 'ninth' }), null, 'there are eight places');
	start(m);
	const told = m.people.map((q) => q.last('room'));
	assert.ok(told.every((r) => r.phase === 'match' && r.start === told[0].start && r.seed === told[0].seed), 'same start and same objectives for all');
	m.wait(1.5 + 3 + 2);
	for (const [i, q] of m.people.entries()) { shoot(m, q, 1); m.room.hearBinary(q.p, small(1)); m.room.hearBinary(q.p, move(i, 0)); }
	m.wait(0.2);
	assert.equal(m.people[0].bytes(2).length, 1, 'one packet for everybody\'s movement');
	assert.equal(m.people[0].bytes(2)[0].length, 5 + 8 * 13);
	assert.equal(m.people[0].bytes(4).length, 0, 'no pictures while people are running');
	m.wait(modes.modes.casual.photo_seconds);
	assert.equal(m.people[0].bytes(4).length, 7, 'then everyone else\'s picture');
	m.room.hear(m.people[0].p, { t: 'submit', left: 9999, edits: { 1: { look: { contrast: 12, 'BAD KEY': 3, tint: 'x' }, crop: [0, 0, 1], angle: 900 } } });
	const left = m.people[0].p.left;
	assert.ok(left > 100 && left <= m.room.editEnd() - m.room.time() + 0.75, 'nobody can claim more time than there is');
	assert.deepEqual(m.people[0].p.edits, { 1: { look: { contrast: 12 }, crop: [0, 0, 1, 1], aspect: 0, angle: 45 } });
	m.room.hear(m.people[0].p, { t: 'edit', edits: {} });
	assert.equal(m.people[0].p.edits[1].look.contrast, 12, 'locked means locked');
	m.room.hear(m.people[1].p, { t: 'edit', edits: { 1: { look: { exposure: 0.5 } } } });
	m.wait(m.room.editEnd() + 1.4 - m.room.time());
	assert.equal(m.room.phase, 'match');
	m.wait(0.3);
	assert.equal(m.room.phase, 'scoring', 'locked by the clock');
	const locked = m.people[7].last('locked');
	assert.equal(locked.players[1].edits[1].look.exposure, 0.5, 'the last edits count without pressing anything');
	assert.equal(locked.players[1].left, 0);
	const of = m.people.map((q, i) => ({ slot: i, total: 100 + i, exact: 100.5 + i, photos: [20] }));
	for (const [i, q] of m.people.entries()) m.room.hear(q.p, { t: 'scores', of: i === 0 ? of.map((v) => (v.slot === 0 ? { ...v, total: 510 } : v)) : of });
	m.wait(0.1);
	const r = m.people[3].last('results').list;
	assert.deepEqual(r.map((e) => e.slot), [7, 6, 5, 4, 3, 2, 1, 0], 'ranked');
	assert.equal(r[7].total, 100, 'one browser cannot raise its own score');
	assert.equal(m.room.phase, 'lobby');
	start(m);
	assert.equal(m.room.phase, 'match', 'and again');
	assert.notEqual(m.room.seed, told[0].seed);
	assert.ok(m.people.every((q) => !q.p.shots.length && !q.p.done));
});

test('the server draws one animal and one landmark for everybody', () => {
	const drawn = new Set();
	for (let i = 0; i < 40; i++) {
		const m = setup(3);
		start(m);
		const all = m.people.map((q) => q.last('room').shared);
		assert.deepEqual(all[0], all[2], 'the same for everybody');
		const found = all[0].map((id) => catalog.objectives.find((o) => o.id === id));
		assert.deepEqual(found.map((o) => o.family), ['animal', 'landmark']);
		assert.ok(found.every((o) => !o.alone), 'none that is only fair for one player');
		drawn.add(all[0].join());
	}
	assert.ok(drawn.size > 10, 'and not always the same two');
});

test('every match has a theme, the same for everybody, and asks only for what belongs to it', () => {
	for (let i = 0; i < 40; i++) {
		const m = setup(3);
		start(m);
		const told = m.people.map((q) => q.last('room'));
		assert.ok(told.every((r) => r.theme === told[0].theme && r.match === 1));
		const theme = themes.themes[told[0].theme];
		assert.ok(theme.casual, 'one that can be played');
		assert.ok(told[0].shared.every((id) => theme.objectives.includes(id)), 'the shared objectives are from its list');
	}
});

const again = (m) => { m.room.phase = 'lobby'; ready(m); return m.people[0].last('room').theme; };

test('themes rotate: the same one again is rare, but not forbidden', () => {
	const m = setup(2);
	start(m);
	const seen = Array.from({ length: 1500 }, () => again(m));
	const times = Object.fromEntries(Object.keys(themes.themes).map((id) => [id, seen.filter((s) => s === id).length]));
	const repeats = seen.filter((s, i) => i && s === seen[i - 1]).length;
	assert.equal(times.life_in_motion, 0, 'never one that the park cannot offer');
	assert.ok(Object.entries(times).every(([id, n]) => id === 'life_in_motion' || n > 220), JSON.stringify(times));
	assert.ok(repeats > 3 && repeats < 100, `${repeats} of 1500`);
});

test('what a player has just played elsewhere counts too', () => {
	let same = 0;
	for (let i = 0; i < 400; i++) {
		const m = setup(1);
		m.add('B', undefined, { recent: ['golden_hour', 'no such theme', { toString: 3 }] });
		start(m);
		if (m.people[0].last('room').theme === 'golden_hour') same++;
	}
	assert.ok(same > 0 && same < 30, `${same} of 400`);
	const m = setup(1);
	m.add('C', undefined, { recent: 'golden_hour' });
	start(m);
	assert.equal(m.room.phase, 'match', 'nonsense does no harm');
});

test('the host of a private match may choose the theme, nobody else', () => {
	const m = setup(2);
	const [host, guest] = m.people;
	const wish = (q, id) => { m.room.hear(q.p, { t: 'theme', id }); return guest.last('room').wish; };
	assert.equal(guest.last('room').wish, '', 'a surprise at first');
	assert.equal(wish(host, 'golden_hour'), 'golden_hour', 'everybody sees the choice');
	assert.equal(wish(guest, 'the_other_side'), 'golden_hour', 'a guest cannot change it');
	assert.equal(wish(host, 'life_in_motion'), 'golden_hour', 'nor can it be one that does not work yet');
	assert.equal(wish(host, '__proto__'), 'golden_hour');
	start(m);
	assert.equal(guest.last('room').theme, 'golden_hour');
	assert.equal(guest.last('room').wish, '', 'the choice is for one match');
	assert.equal(wish(host, 'the_other_side'), '', 'and cannot change while one is running');
	const open = setup(2, { open: true });
	open.room.hear(open.people[0].p, { t: 'theme', id: 'golden_hour' });
	assert.equal(open.people[1].last('room').wish, '', 'strangers get what is drawn');
});

test('there is time to read the theme before the countdown', () => {
	const m = setup(2);
	ready(m);
	const r = m.people[0].last('room');
	assert.ok(modes.theme_seconds >= 6 && modes.theme_seconds <= 10);
	assert.ok(Math.abs(r.start - r.now - modes.theme_seconds) < 0.2);
});

test('phases only go forward, whatever the server\'s own pace', () => {
	for (const step of [0.1, 1.7, 60, 500]) {
		const m = setup(2);
		start(m);
		const seen = [];
		for (let i = 0; i < 260 / step + 30; i++) { m.jump(step); if (seen.at(-1) !== m.room.phase) seen.push(m.room.phase); }
		assert.deepEqual(seen, ['match', 'scoring', 'lobby'].slice(seen[0] === 'match' ? 0 : 1), `steps of ${step} s`);
		assert.equal(m.people[0].got.filter((g) => g.t === 'locked').length, 1);
		assert.equal(m.people[0].got.filter((g) => g.t === 'results').length, 1);
	}
});

test('everyone finished early: no waiting', () => {
	const m = setup(2);
	start(m);
	m.wait(modes.modes.casual.photo_seconds + 6);
	for (const q of m.people) m.room.hear(q.p, { t: 'submit', left: 50, edits: {} });
	m.wait(0.1);
	assert.equal(m.room.phase, 'scoring');
});

test('photos that cannot be true are refused', () => {
	const m = setup(2);
	const [a, b] = m.people;
	shoot(m, a, 1);
	assert.equal(a.last('refused').why, 'no match');
	start(m);
	m.wait(3);
	shoot(m, a, 1);
	assert.equal(a.last('refused').why, 'wrong time', 'not during the countdown');
	m.wait(3);
	shoot(m, a, 1, m.room.time() + 5);
	assert.equal(a.last('refused').why, 'wrong time', 'not from the future');
	m.room.hearBinary(a.p, move(0, 0));
	m.room.hear(a.p, { t: 'shot', n: 1, at: m.room.time(), pose: pose(80, 0) });
	assert.equal(a.last('refused').why, 'too far away');
	for (const bad of ['', 'zzz', pose(0, 0, 40), pose(NaN)]) { m.room.hear(a.p, { t: 'shot', n: 1, at: m.room.time(), pose: bad }); assert.equal(a.last('refused').why, 'wrong pose'); }
	for (let n = 1; n <= 10; n++) { shoot(m, a, n); m.wait(0.4); }
	assert.equal(a.p.shots.length, 10);
	shoot(m, a, 11);
	assert.equal(a.last('refused').why, 'no camera uses left');
	shoot(m, b, 1); shoot(m, b, 2);
	assert.equal(b.last('refused').why, 'too fast');
	m.room.hearBinary(b.p, small(2));
	assert.ok(!b.p.shots[0].small, 'no picture without a photo');
	m.wait(90);
	shoot(m, b, 3);
	assert.equal(b.last('refused').why, 'wrong time', 'not after the end');
});

test('every zoom the game offers is accepted', () => {
	const longest = Number(/ZOOM_MAX := ([\d.]+)/.exec(readFileSync(new URL('../../scripts/photography/framing.gd', import.meta.url), 'utf8'))[1]);
	const m = setup(2);
	start(m);
	m.wait(6);
	const [a] = m.people;
	m.room.hear(a.p, { t: 'shot', n: 1, at: m.room.time(), pose: pose(0, 0, longest) });
	assert.equal(a.last('refused'), undefined);
	assert.equal(a.p.shots.length, 1);
	m.wait(1);
	m.room.hear(a.p, { t: 'shot', n: 2, at: m.room.time(), pose: pose(0, 0, longest + 0.1) });
	assert.equal(a.last('refused').why, 'wrong pose');
});

test('nobody can teleport', () => {
	const m = setup(2);
	start(m);
	m.wait(5);
	const a = m.people[0].p;
	m.room.hearBinary(a, move(0, 0));
	m.wait(0.1);
	m.room.hearBinary(a, move(60, 0));
	assert.equal(a.at.x, 0);
	m.wait(1);
	m.room.hearBinary(a, move(9, 0));
	assert.equal(a.at.x, 9, 'a second of running is fine');
});

test('a lost connection keeps its place, its photos and its edits', () => {
	const m = setup(3);
	start(m);
	m.wait(8);
	const [a, b] = m.people;
	shoot(m, a, 1);
	m.room.hearBinary(a.p, small(1));
	m.room.drop(a.p, a.link);
	assert.equal(m.room.host, b.p.id, 'someone else can start the next match');
	assert.equal(b.last('room').players[0].on, false);
	m.wait(40);
	shoot(m, b, 1);
	m.room.hearBinary(b.p, small(1));
	m.wait(60);
	const back = m.add('a', a.p.token);
	assert.equal(back.p, a.p);
	assert.equal(m.room.players.size, 3);
	const r = back.last('room');
	assert.ok(r.start === m.room.start && r.players[0].on);
	m.wait(1);
	assert.equal(back.bytes(4).length, 1, 'pictures that were missed come again');
	m.room.drop(a.p, back.link);
	m.wait(130);
	assert.equal(b.last('locked').players.length, 3, 'whoever dropped out is still ranked');
	for (const q of [m.people[1], m.people[2]]) m.room.hear(q.p, { t: 'scores', of: [0, 1, 2].map((slot) => ({ slot, total: 50, exact: 50, photos: [] })) });
	m.wait(0.1);
	assert.deepEqual(b.last('results').list.map((e) => e.place), [1, 1, 1], 'a tie is a tie');
	m.wait(15);
	assert.equal(m.room.players.size, 2, 'and leaves the lobby afterwards');
});

test('photos taken during a short drop still count', () => {
	const m = setup(2);
	start(m);
	m.wait(8);
	const a = m.people[0];
	m.room.drop(a.p, a.link);
	const taken = m.room.time() + 4;
	m.wait(9);
	const back = m.add('a', a.p.token);
	shoot(m, back, 1, taken);
	assert.equal(a.p.shots.length, 1);
	m.wait(6);
	shoot(m, back, 2, taken + 1);
	assert.equal(back.last('refused').why, 'wrong time', 'but not long afterwards');
});

// Three players in photography: 0 and 1 are 10 m apart, 2 is far away unless told otherwise.
const near = (third = 60) => {
	const m = setup(3);
	start(m);
	m.wait(5);
	for (const [i, x] of [0, 10, third].entries()) m.room.hearBinary(m.people[i].p, move(x, 0));
	return m;
};
const flash = (m, me, who) => m.room.hear(me.p, { t: 'flash', slot: who.p.slot });
const refusal = (me) => { const r = me.got.findLast((g) => g.t === 'refused' || g.t === 'flashed'); return r.t === 'refused' ? r.why : ''; };

test('a disruption costs a camera use, lasts two seconds, and then the target is safe for six', () => {
	const m = near(12);
	const [a, b, c] = m.people;
	const at = m.room.time();
	flash(m, a, b);
	assert.deepEqual(c.last('flashed'), { t: 'flashed', by: 0, slot: 1, until: at + 2, safe: at + 8, ready: at + 8 }, 'everybody hears of it');
	assert.equal(a.p.flashes, 1);
	flash(m, c, b);
	assert.equal(refusal(c), 'still safe', 'nobody can add to it');
	m.wait(7.9);
	flash(m, c, b);
	assert.equal(refusal(c), 'still safe', 'nor right afterwards');
	m.wait(0.2);
	flash(m, c, b);
	assert.equal(refusal(c), '', 'safe for 2 + 6 seconds');
});

test('one player cannot disrupt others again and again', () => {
	const m = near(5);
	const [a, b, c] = m.people;
	flash(m, a, b);
	m.wait(7.8);
	flash(m, a, c);
	assert.equal(refusal(a), 'not ready yet', 'eight seconds between two of them, whoever the target is');
	assert.equal(a.p.flashes, 1, 'a refused one costs nothing');
	m.wait(0.3);
	flash(m, a, c);
	assert.equal(refusal(a), '');
	a.p.flashes = 10;
	m.wait(9);
	flash(m, a, b);
	assert.equal(refusal(a), 'no camera uses left');
});

test('nobody can be disrupted from far away, by themselves, or before anybody knows where they are', () => {
	const m = near();
	const [a, , c] = m.people;
	flash(m, a, c);
	assert.equal(refusal(a), 'too far away');
	flash(m, a, a);
	assert.equal(refusal(a), 'nobody there', 'not oneself');
	c.p.at = null;
	flash(m, a, c);
	assert.equal(refusal(a), 'nobody there');
	assert.equal(a.p.flashes, 0);
});

test('two players who disrupt each other in the same moment are both disrupted', () => {
	const m = near();
	const [a, b] = m.people;
	flash(m, a, b);
	m.wait(0.05);
	flash(m, b, a);
	assert.deepEqual([refusal(a), refusal(b)], ['', ''], 'both had pressed before either could know');
	assert.deepEqual([a.p.flashes, b.p.flashes], [1, 1]);
	m.wait(0.6);
	const d = near();
	flash(d, d.people[0], d.people[1]);
	d.wait(0.6);
	flash(d, d.people[1], d.people[0]);
	assert.equal(refusal(d.people[1]), 'disrupted', 'later the locked camera cannot answer');
});

test('a disrupted camera takes no photo, and nothing is lost', () => {
	const m = near();
	const [a, b] = m.people;
	const shotAt = (n, at) => m.room.hear(b.p, { t: 'shot', n, at, pose: pose(10, 0) });
	flash(m, a, b);
	const hit = m.room.time();
	shotAt(1, hit - 0.1);
	assert.equal(refusal(b), '', 'a photo from just before still counts');
	m.wait(1.5);
	shotAt(2, m.room.time());
	assert.equal(refusal(b), 'disrupted');
	assert.equal(b.p.shots.length, 1);
	m.wait(0.6);
	shotAt(3, m.room.time());
	assert.equal(b.p.shots.length, 2, 'after two seconds it works again');
});

test('a disruption in the last second ends with photography', () => {
	const m = near();
	const [a, b] = m.people;
	m.wait(m.room.photoEnd() - m.room.time() - 0.5);
	for (const q of m.people.slice(0, 2)) m.room.hearBinary(q.p, small(q.p.shots.length + 1));
	flash(m, a, b);
	assert.equal(refusal(a), '');
	m.wait(1);
	flash(m, b, a);
	assert.equal(refusal(b), 'no match', 'not during editing');
	for (const q of m.people) m.room.hear(q.p, { t: 'submit', left: 90, edits: {} });
	m.wait(0.1);
	assert.ok(b.last('locked'), 'editing and handing in go on as always');
	for (const q of m.people) m.room.hear(q.p, { t: 'scores', of: [] });
	m.wait(0.1);
	start(m);
	assert.deepEqual([a.p.rested, a.p.safe, a.p.jammed], [0, 0, 0], 'the next match starts clean');
});

// A match in which ducks are contested, already in photography.
const contest = (n = 3) => {
	const m = setup(n);
	start(m);
	m.room.shared = ['duck', 'fountain'];
	m.wait(1.5 + 3 + 2);
	for (const q of m.people) m.room.hearBinary(q.p, move(4, 14));
	return m;
};
const claim = (m, me, n, on, at = m.room.time()) => m.room.hear(me.p, { t: 'shot', n, at, on, pose: pose(4, 14) });
const uses = (me) => me.p.shots.length + me.p.flashes;

test('a photo takes one animal from everybody for twelve seconds, and only that one', () => {
	const m = contest();
	const [a, b] = m.people;
	const at = m.room.time();
	claim(m, a, 1, 'duck_0');
	m.wait(0.2);
	const told = m.people.map((q) => q.last('taken'));
	assert.deepEqual(told[2], { t: 'taken', id: 'duck_0', by: 0, n: 1, at, until: at + 12 });
	assert.deepEqual(told[0], told[2], 'everybody hears the same');
	m.wait(5);
	claim(m, b, 1, 'duck_0');
	assert.deepEqual(b.last('lost'), { t: 'lost', n: 1, id: 'duck_0', by: 0, until: at + 12 });
	assert.equal(uses(b), 0, 'and it costs no camera use');
	claim(m, b, 2, 'duck_1');
	m.wait(0.2);
	assert.equal(m.people[2].last('taken').id, 'duck_1', 'another duck is free');
	m.wait(at + 12 - m.room.time() + 0.01);
	claim(m, b, 3, 'duck_0');
	m.wait(0.2);
	assert.deepEqual([m.people[2].last('taken').id, m.people[2].last('taken').by], ['duck_0', 1], 'free again after twelve seconds');
});

test('two photos of one animal at nearly the same moment: the earlier shutter wins', () => {
	const m = contest();
	const [a, b] = m.people;
	const at = m.room.time();
	claim(m, a, 1, 'duck_0', at);
	claim(m, b, 1, 'duck_0', at - 0.03); // pressed first, arrived second
	assert.equal(a.last('taken'), undefined, 'the server waits a moment before it decides');
	m.wait(0.2);
	assert.equal(a.last('taken').by, 1);
	assert.equal(a.last('lost').by, 1);
	assert.equal(b.last('lost'), undefined);
	assert.deepEqual([uses(a), uses(b)], [0, 1], 'the loser gets the camera use back');
	m.wait(0.3);
	const again = m.room.time();
	claim(m, b, 2, 'duck_1', again);
	claim(m, a, 2, 'duck_1', again);
	m.wait(0.2);
	assert.equal(a.last('taken').by, 0, 'an exact tie goes to the lower place, whoever arrives first');
});

test('nobody wins by claiming an earlier time than the connection explains', () => {
	const m = contest();
	const [a, b] = m.people;
	const at = m.room.time();
	claim(m, a, 1, 'duck_0', at - 0.5);
	claim(m, b, 1, 'duck_0', at - 2.4);
	m.wait(0.2);
	assert.equal(a.last('taken').by, 0, 'more than 0.4 s back counts as 0.4 s, so this is a tie');
});

test('what is not contested, not in the park or far away takes nothing', () => {
	const m = contest();
	const [a] = m.people;
	for (const [i, on] of ['deer_0', 'fountain', 'duck_99', 'duck_', '__proto__', 7].entries()) {
		claim(m, a, i + 1, on);
		assert.equal(a.got.filter((g) => g.t === 'refused').length, i + 1, `refused: ${on}`);
		m.wait(0.4);
	}
	for (const q of m.people) q.p.at = null;
	m.room.hear(a.p, { t: 'shot', n: 9, at: m.room.time(), on: 'duck_0', pose: pose(-50, -50) });
	assert.equal(a.last('refused').why, 'wrong subject', 'the duck is 80 m away');
	m.wait(0.2);
	assert.equal(a.last('taken'), undefined);
	assert.equal(uses(a), 0);
	claim(m, a, 10, undefined);
	assert.equal(uses(a), 1, 'an ordinary photo needs no claim');
});

test('a player who leaves keeps nothing locked and unlocks nothing', () => {
	const m = contest();
	const [a, b, c] = m.people;
	claim(m, a, 1, 'duck_0');
	m.room.drop(a.p, a.link); // gone before the server has decided
	m.wait(0.2);
	const until = b.last('taken').until;
	const late = m.add('back', a.p.token);
	assert.deepEqual(b.last('room').taken, { duck_0: { by: 0, until } }, 'the photo counted');
	assert.deepEqual(late.last('welcome').kept, [1], 'whoever comes back hears which photos arrived');
	assert.deepEqual(late.last('welcome').lost, []);
	m.wait(until - m.room.time() + 0.01);
	claim(m, c, 1, 'duck_0');
	m.wait(0.2);
	assert.equal(b.last('taken').by, 2);
});

test('whoever lost an animal while away hears it on coming back', () => {
	const m = contest();
	const [a, b] = m.people;
	const at = m.room.time();
	claim(m, a, 1, 'duck_0', at);
	claim(m, b, 1, 'duck_0', at + 0.01);
	m.room.drop(b.p, b.link);
	m.wait(0.2);
	const back = m.add('back', b.p.token);
	assert.deepEqual([back.last('welcome').kept, back.last('welcome').lost], [[], [{ n: 1, id: 'duck_0', by: 0 }]]);
});

test('photography ends while an animal is out of reach: the photos go on, the next match starts clean', () => {
	const m = contest();
	const [a, b] = m.people;
	m.wait(m.room.photoEnd() - m.room.time() - 0.02);
	claim(m, a, 1, 'duck_0');
	claim(m, b, 1, 'duck_0', m.room.time() + 0.01);
	for (const q of m.people) m.room.hearBinary(q.p, small(1));
	m.wait(1);
	assert.deepEqual([uses(a), uses(b)], [1, 0]);
	for (const q of m.people) m.room.hear(q.p, { t: 'submit', left: 100, edits: {} });
	m.wait(0.1);
	const shots = b.last('locked').players.map((p) => p.shots);
	assert.equal(shots[0][0].on, 'duck_0', 'everybody who counts points knows whose duck it was');
	assert.equal(shots[1].length, 0, 'the lost photo is not counted by anybody');
	for (const q of m.people) m.room.hear(q.p, { t: 'scores', of: [] });
	m.wait(0.1);
	start(m);
	assert.deepEqual(a.last('room').taken, {});
});

test('a match that locks early decides every waiting photo first', () => {
	const m = contest();
	const [a, b, c] = m.people;
	m.wait(m.room.photoEnd() - m.room.time() - 0.05);
	const at = m.room.time();
	m.room.hear(c.p, { t: 'submit', left: 100, edits: {} });
	m.wait(0.3);
	claim(m, a, 1, 'duck_0', at);
	claim(m, b, 1, 'duck_0', at + 0.01);
	for (const q of [a, b]) m.room.hearBinary(q.p, small(1));
	for (const q of m.people) m.room.hear(q.p, { t: 'submit', left: 100, edits: {} });
	m.room.tick(); // no time has passed since the photos arrived
	assert.deepEqual(c.last('locked').players.map((p) => p.shots.length), [1, 0, 0]);
	assert.equal(b.last('lost').by, 0);
});

test('a photo from a dead line cannot take an animal that was out of reach when it was taken', () => {
	const m = contest();
	const [a, b] = m.people;
	claim(m, a, 1, 'duck_0');
	m.wait(5);
	const at = m.room.time();
	m.room.drop(b.p, b.link);
	m.wait(8); // free again by now
	const back = m.add('back', b.p.token);
	claim(m, back, 1, 'duck_0', at);
	m.wait(0.2);
	assert.equal(back.last('lost')?.by, 0);
	assert.equal(uses(back), 0);
	claim(m, back, 2, 'duck_0');
	m.wait(0.2);
	assert.equal(a.last('taken').by, 1, 'a photo taken now is fine');
});

test('a Time Fragment allows photos for three more seconds, for that player only', () => {
	const m = setup(2);
	start(m);
	m.wait(80);
	const [a, b] = m.people;
	m.room.hear(a.p, { t: 'extra' });
	m.room.hear(a.p, { t: 'extra' });
	m.wait(16);
	assert.ok(m.room.time() > m.room.photoEnd() + 1 && m.room.time() < m.room.photoEnd() + 3, String(m.room.time()));
	shoot(m, a, 1);
	shoot(m, b, 1);
	assert.equal(a.p.shots.length, 1);
	assert.equal(b.last('refused').why, 'wrong time');
	m.wait(2);
	shoot(m, a, 2);
	assert.equal(a.last('refused').why, 'wrong time', 'and only once');
});

test('late joins', () => {
	const m = setup(2);
	start(m);
	m.wait(10);
	assert.equal(m.add().p.in, true, 'early enough to play');
	m.wait(10);
	const late = m.add();
	assert.equal(late.p.in, false, 'too late: waits for the next one');
	shoot(m, late, 1);
	assert.equal(late.last('refused').why, 'no match');
	const n = late.bytes(2).length;
	m.wait(220);
	assert.equal(late.bytes(2).length, n);
	assert.equal(late.last('locked').players.length, 3);
	m.wait(20);
	start(m);
	assert.equal(late.p.in, true);
});

test('two browsers that disagree: the lower score, marked', () => {
	const m = setup(2);
	start(m);
	m.wait(100);
	for (const q of m.people) m.room.hear(q.p, { t: 'submit', left: 1, edits: {} });
	m.wait(0.1);
	m.room.hear(m.people[0].p, { t: 'scores', of: [{ slot: 0, total: 400, exact: 400 }, { slot: 1, total: 200, exact: 200 }] });
	m.room.hear(m.people[1].p, { t: 'scores', of: [{ slot: 0, total: 300, exact: 300 }, { slot: 1, total: 200, exact: 200 }] });
	m.wait(0.1);
	const [first, second] = m.people[0].last('results').list;
	assert.deepEqual([first.total, first.sure, second.sure], [300, false, true]);
});

test('quick matches start by themselves, private ones do not', () => {
	const open = setup(2, { open: true });
	open.wait(19);
	assert.equal(open.room.phase, 'lobby');
	open.wait(2);
	assert.equal(open.room.phase, 'match');
	const closed = setup(2);
	closed.wait(100);
	assert.equal(closed.room.phase, 'lobby');
	closed.room.hear(closed.people[1].p, { t: 'start' });
	assert.equal(closed.room.phase, 'lobby', 'only the host may skip the wait');
	closed.room.hear(closed.people[0].p, { t: 'start' });
	assert.equal(closed.room.phase, 'match');
});

test('names and closed modes', () => {
	assert.equal(cleanName('  <b>Zoë</b>  \n 雪 '), 'bZoëb 雪');
	assert.equal(cleanName(''), 'Photographer');
	const m = setup(0, { mode: 'elite' });
	assert.equal(m.room.config.id, 'casual', 'ranked is closed');
	m.add('Ana'); m.add('ana');
	assert.equal(m.people[1].p.name, 'ana 2');
});
