// node --test web/match. Ranks, RR and the hidden rating. The numbers are in data/ranked.json.
import assert from 'node:assert/strict';
import test from 'node:test';
import rules from '../../data/ranked.json' with { type: 'json' };
import { fresh, modeFor, move, rankOf, seasonAt, settle, turn } from './rating.mjs';

const ranked = (points, more = {}) => ({ ...fresh(1), games: 20, points, mmr: 1200 + points / 2, recent: [300, 300, 300, 300], ...more });
const result = (place, more = {}) => ({ place, total: 300, photos: [80, 80, 80, 60, 0], done: 3, ...more });
const change = (players, results) => settle(players.map((player, i) => ({ player, ...results[i] })));

test('one number is a rank: seven tiers, three divisions, the last one without', () => {
	assert.deepEqual(rankOf(0), { tier: 'bronze', division: 'III', rr: 0, next: { tier: 'bronze', division: 'II' } });
	assert.deepEqual(rankOf(778), { tier: 'gold', division: 'II', rr: 78, next: { tier: 'gold', division: 'I' } });
	assert.deepEqual(rankOf(1799), { tier: 'elite', division: 'I', rr: 99, next: { tier: 'apex', division: '' } });
	assert.deepEqual(rankOf(2145), { tier: 'apex', division: '', rr: 345, next: null });
});

test('promotion carries over, a loss stops at 0 once, the next one demotes', () => {
	assert.deepEqual(move(690, 25), { points: 715, step: 'promotion' });
	assert.deepEqual(move(650, 25), { points: 675, step: '' });
	assert.deepEqual(move(612, -20), { points: 600, step: 'shield' });
	assert.deepEqual(move(600, -20), { points: 580, step: 'demotion' });
	assert.deepEqual(move(0, -20), { points: 0, step: '' }, 'nobody falls out of Bronze III');
	assert.deepEqual(move(1795, 20), { points: 1815, step: 'promotion' }, 'into Apex');
	assert.deepEqual(move(1950, -20), { points: 1930, step: '' }, 'inside Apex there are no divisions');
	assert.deepEqual(move(1810, -20), { points: 1800, step: 'shield' });
});

test('five placements without RR, then a rank', () => {
	let me = fresh(1);
	for (let i = 1; i <= rules.placements; i++) {
		const [a] = change([me, fresh(1), fresh(1), fresh(1)], [result(1), result(2), result(3), result(4)]);
		assert.equal(a.placement, i);
		assert.equal(a.change, null, 'no RR during placement');
		assert.equal(a.before, null);
		me = a.player;
		assert.equal(me.points === null, i < rules.placements, `match ${i}`);
	}
	assert.ok(me.points > 600 && me.points <= rules.highest_placement, `five wins: ${me.points}`);
	assert.equal(me.season_peak, me.points);
	let low = fresh(1);
	for (let i = 0; i < rules.placements; i++) low = change([low, fresh(1), fresh(1), fresh(1)], [result(4, { photos: [38, 0, 0, 0, 0], total: 38, done: 0 }), result(1), result(2), result(3)])[0].player;
	assert.ok(low.points < 400 && low.points >= 0, `five times last: ${low.points}`);
	let star = { ...fresh(1), mmr: 2600 };
	for (let i = 0; i < rules.placements; i++) star = change([star, fresh(1), fresh(1)], [result(1), result(2), result(3)])[0].player;
	assert.equal(star.points, rules.highest_placement, 'nobody is placed above Platinum I');
});

test('photos count a little in placement, also for whoever does not win', () => {
	const of = (total) => change([fresh(1), fresh(1), fresh(1)], [result(2, { total }), result(1), result(3)])[0].player.mmr;
	assert.ok(of(440) > of(200) + 20, `${of(440)} and ${of(200)}`);
});

test('every part of a change is shown and they add up', () => {
	const all = change([ranked(750), ranked(700), ranked(800), ranked(760)], [result(1, { photos: [92, 90, 94, 88, 0], done: 4, total: 364 }), result(2), result(3), result(4)]);
	for (const r of all) {
		assert.deepEqual(Object.keys(r.parts), ['result', 'opponents', 'photos', 'objectives', 'consistency']);
		assert.equal(Object.values(r.parts).reduce((a, b) => a + b, 0), r.change);
		assert.ok(Object.values(r.parts).every(Number.isInteger));
	}
	assert.ok(all[0].change > all[1].change && all[1].change > all[2].change && all[2].change > all[3].change);
	assert.equal(all[0].parts.result, 20);
	assert.equal(all[3].parts.result, -20);
	assert.ok(all[0].parts.photos > 0 && all[0].parts.objectives === 1);
});

test('strong opponents are worth more, and losing to them costs less', () => {
	const strong = [ranked(1100), ranked(1100)], weak = [ranked(300), ranked(300)];
	const r = (others, place) => change([ranked(700), ...others], place === 1 ? [result(1), result(2), result(3)] : [result(3), result(1), result(2)])[0].change;
	assert.ok(r(strong, 1) > r(weak, 1), 'a win');
	assert.ok(r(strong, 3) > r(weak, 3), 'a loss');
	const behind = ranked(400, { mmr: 1550 }), level = ranked(700);
	const against = (me) => change([me, ranked(700), ranked(700)], [result(2), result(1), result(3)])[0].change;
	assert.ok(against(behind) > against(level), 'whoever is better than the rank says climbs faster');
});

test('winning never costs, coming last never pays, and nobody loses too much', () => {
	const poor = result(1, { photos: [20, 0, 0, 0, 0], total: 20, done: 0 }), good = { photos: [99, 99, 99, 99, 99], total: 495, done: 5 };
	assert.equal(change([ranked(1700, { mmr: 2050 }), ranked(200), ranked(200)], [poor, result(2), result(3)])[0].change, rules.change.win_least);
	assert.ok(change([ranked(300), ranked(1500), ranked(1500)], [result(3, good), result(1), result(2)])[0].change <= 0);
	assert.ok(change([ranked(1700), ranked(200), ranked(200)], [result(3, { photos: [], total: 0, done: 0 }), result(1), result(2)])[0].change >= rules.change.loss_most);
});

test('time alone earns nothing: the same places and photos, the same RR', () => {
	const with_time = (total) => change([ranked(700), ranked(700), ranked(700)], [result(1, { total }), result(2), result(3)])[0].change;
	assert.equal(with_time(300), with_time(310));
});

test('consistency needs five close totals and a match that went well', () => {
	const of = (recent, place) => change([ranked(700, { recent }), ranked(700), ranked(700)], [result(place), result(place === 1 ? 2 : 1), result(place === 3 ? 2 : 3)])[0].parts.consistency;
	assert.equal(of([310, 290, 305, 300], 1), rules.change.steady);
	assert.equal(of([100, 480, 200, 300], 1), 0);
	assert.equal(of([300, 300], 1), 0, 'too few matches');
	assert.equal(of([310, 290, 305, 300], 3), 0, 'steadily last is nothing to reward');
});

test('equal places share', () => {
	const all = change([ranked(700), ranked(700), ranked(700)], [result(1), result(1), result(3)]);
	assert.equal(all[0].change, all[1].change);
	assert.ok(all[0].change > 0 && all[2].change < 0);
});

test('the hidden rating never leaves with the news for a player', () => {
	const [r] = change([ranked(700), ranked(700), ranked(700)], [result(1), result(2), result(3)]);
	const { player, ...news } = r;
	assert.ok(player.mmr > 1550);
	assert.ok(!JSON.stringify(news).includes('mmr'));
});

test('seasons follow the calendar, keep what was, and start a little lower', () => {
	const day = (d) => Date.parse(`${d}T12:00:00Z`);
	assert.equal(seasonAt(day('2026-12-29')).number, 1);
	assert.equal(seasonAt(day('2026-01-01')).number, 1, 'before the first one it is the first one');
	assert.equal(seasonAt(day('2027-03-23')).number, 2);
	assert.equal(seasonAt(day('2027-03-21')).ends, Date.parse('2027-03-22T00:00:00Z'));
	const old = ranked(950, { season: 1, season_games: 30, season_peak: 1040, peak: 1040 });
	const { player, record } = turn(old, 2);
	assert.deepEqual(record, { season: 1, final: 950, peak: 1040, games: 30 });
	assert.equal(player.points, 750);
	assert.equal(player.season, 2);
	assert.equal(player.season_peak, 750);
	assert.equal(player.season_games, 0);
	assert.equal(player.peak, 1040, 'the best rank ever stays');
	assert.equal(player.mmr, old.mmr);
	assert.deepEqual(turn(old, 1), { player: old, record: null });
	assert.equal(turn({ ...fresh(1), games: 2, season_games: 2 }, 2).player.points, null, 'placements go on in the next season');
	assert.equal(turn(ranked(50), 3).player.points, 0);
});

test('a match is timed for the tier of its players, the same for all', () => {
	assert.equal(modeFor([{ ...ranked(700) }, { ...ranked(720) }, { ...ranked(640) }]), 'gold');
	assert.equal(modeFor([{ mmr: 900 }, { mmr: 1000 }]), 'bronze');
	assert.equal(modeFor([{ mmr: 2500 }, { mmr: 2300 }]), 'apex');
});

// Made-up players whose skill is known. This says that the arithmetic sorts them, nothing about
// how the game feels with real people.
test('300 simulated players end up in the order of their skill', () => {
	let seed = 7;
	const random = () => ((seed = (seed * 48271) % 2147483647) / 2147483647);
	const normal = () => Math.sqrt(-2 * Math.log(random())) * Math.cos(2 * Math.PI * random());
	const crowd = Array.from({ length: 300 }, () => ({ skill: 1500 + 220 * normal(), player: fresh(1) }));
	for (let round = 0; round < 60; round++) {
		crowd.sort((a, b) => a.player.mmr + 60 * normal() - b.player.mmr);
		for (let i = 0; i < crowd.length; i += 6) {
			const six = crowd.slice(i, i + 6).map((c) => ({ c, day: c.skill + 170 * normal() })).sort((a, b) => b.day - a.day);
			const total = (d) => Math.min(Math.max((d - 900) / 1.8, 0), 500);
			const out = settle(six.map(({ c, day }, k) => ({ player: c.player, place: k + 1, total: total(day), photos: [78, 80, 82, 80, 0], done: 3 })));
			six.forEach(({ c }, k) => { c.player = out[k].player; });
		}
	}
	const rank = (key) => { const s = [...crowd].sort((a, b) => key(a) - key(b)); return new Map(s.map((c, i) => [c, i])); };
	const together = (f, g) => { const a = rank(f), b = rank(g), n = crowd.length; return 1 - (6 * crowd.reduce((sum, c) => sum + (a.get(c) - b.get(c)) ** 2, 0)) / (n * (n * n - 1)); };
	const mmr = together((c) => c.skill, (c) => c.player.mmr), visible = together((c) => c.skill, (c) => c.player.points);
	const tiers = Object.fromEntries(rules.tiers.map((t) => [t, crowd.filter((c) => rankOf(c.player.points).tier === t).length]));
	const mean = crowd.reduce((s, c) => s + c.player.mmr, 0) / crowd.length;
	console.log(`rank order: hidden ${mmr.toFixed(3)}, visible ${visible.toFixed(3)}, mean MMR ${mean.toFixed(0)}`, JSON.stringify(tiers));
	assert.ok(mmr > 0.9, `hidden rating ${mmr}`);
	assert.ok(visible > 0.88, `visible rank ${visible}`);
	assert.ok(tiers.gold > 0 && tiers.bronze < 100 && tiers.apex < 45, 'most are in the middle');
	assert.ok(Math.abs(mean - 1500) < 80, 'ratings do not run away');
});
