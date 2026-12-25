// What a ranked match does to the ranks of its players: arithmetic only, no network and no database.
// Every number comes from data/ranked.json; documentation/RANKED.md says why. A rank is one number,
// `points`: 0 is Bronze III with 0 RR. `mmr` is the hidden rating and must never be sent to a player.
import rules from '../../data/ranked.json' with { type: 'json' };

const { tiers, divisions, division_points: STEP, placements, mmr: M, change: C, season: S } = rules;
const TOP = (tiers.length - 1) * divisions.length * STEP; // from here on the last tier, without divisions
const DAY = 86400000;
const clamp = (v, low, high) => Math.min(Math.max(v, low), high);
const mean = (list) => (list.length ? list.reduce((a, b) => a + b, 0) / list.length : 0);
const chance = (me, other) => 1 / (1 + 10 ** ((other - me) / 400)); // Elo
const worth = (points) => M.at_bronze + points * M.per_point; // the MMR that a visible rank stands for
const fits = (mmr) => Math.max(Math.round((mmr - M.at_bronze) / M.per_point), 0); // and the other way round

export const fresh = (season) => ({ mmr: M.start, games: 0, points: null, peak: null, season, season_games: 0, season_peak: null, recent: [] });

const step = (points) => Math.floor(Math.min(points, TOP) / STEP);
const named = (n) => ({ tier: tiers[Math.floor(n / divisions.length)], division: n * STEP >= TOP ? '' : divisions[n % divisions.length] });

export function rankOf(points) {
	const n = step(points);
	return { ...named(n), rr: points - n * STEP, next: n * STEP >= TOP ? null : named(n + 1) };
}

// A loss stops at the start of the division once; whoever loses again from there goes down.
export function move(points, change) {
	const start = step(points) * STEP, to = Math.max(points + change, 0);
	if (points > start && to < start) return { points: start, step: 'shield' };
	return { points: to, step: step(to) > step(points) ? 'promotion' : step(to) < step(points) ? 'demotion' : '' };
}

export function seasonAt(time) {
	const first = Date.parse(`${S.first}T00:00:00Z`), long = S.weeks * 7 * DAY;
	const number = Math.max(Math.floor((time - first) / long) + 1, 1);
	return { number, ends: first + number * long };
}

// Takes a player into the current season. `record` is what to remember of the old one.
export function turn(player, season) {
	if (player.season >= season) return { player, record: null };
	const points = player.points === null ? null : Math.max(player.points - S.drop, 0);
	const record = player.season_games ? { season: player.season, final: player.points, peak: player.season_peak, games: player.season_games } : null;
	return { player: { ...player, points, season, season_games: 0, season_peak: points }, record };
}

// The timing of a match: that of the tier its players have on average.
export const modeFor = (players) => rankOf(Math.round(mean(players.map((p) => p.points ?? fits(p.mmr))))).tier;

// `list` holds one { player, place, total, photos, done } for everybody in the match. Back comes, in
// the same order, the player as they are now, and beside it only what they may be told.
export function settle(list) {
	return list.map((me) => {
		const others = list.filter((o) => o !== me), p = me.player;
		const behind = mean(others.map((o) => (o.place > me.place ? 1 : o.place === me.place ? 0.5 : 0)));
		const placing = p.games < placements;

		const k = M.k + (M.k_new - M.k) * M.settling ** p.games;
		let mmr = p.mmr + k * (behind - mean(others.map((o) => chance(p.mmr, o.player.mmr))));
		if (placing) mmr += M.photo_weight * (M.photo_zero + M.photo_point * me.total - p.mmr);

		const games = p.games + 1, last = [...p.recent, me.total].slice(-5);
		const now = { ...p, mmr, games, season_games: p.season_games + 1, recent: last };
		const news = { place: me.place, total: me.total, placement: placing ? games : 0, before: p.points, change: null, parts: null, step: '' };
		if (!placing) {
			const parts = partsOf(me, behind, mean(others.map((o) => o.player.mmr)), last);
			news.parts = parts;
			news.change = Object.values(parts).reduce((a, b) => a + b, 0);
			const to = move(p.points, news.change);
			now.points = to.points;
			news.step = to.step;
		} else if (games >= placements) {
			now.points = Math.min(fits(mmr), rules.highest_placement);
			news.step = 'placed';
		}
		if (now.points !== null) {
			now.peak = Math.max(p.peak ?? 0, now.points);
			now.season_peak = Math.max(p.season_peak ?? 0, now.points);
		}
		return { player: now, ...news, after: now.points };
	});
}

function partsOf(me, behind, opponents, last) {
	const taken = me.photos.filter((v) => v > 0);
	const parts = {
		result: Math.round(C.result * (behind - 0.5)),
		opponents: Math.round(C.opponents * (2 * chance(opponents, worth(me.player.points)) - 1)),
		photos: clamp(Math.round((mean(taken) - C.photos_par) / C.photos_step), -C.photos, C.photos),
		objectives: me.done - C.objectives_par,
		consistency: behind >= 0.5 && last.length === 5 && Math.max(...last) - Math.min(...last) <= C.steady_spread ? C.steady : 0,
	};
	// The limits move the part about the opponents, so that what is shown always adds up.
	const sum = Object.values(parts).reduce((a, b) => a + b, 0);
	const least = me.place === 1 && behind > 0.5 ? C.win_least : C.loss_most;
	parts.opponents += clamp(sum, least, behind === 0 ? 0 : Infinity) - sum;
	for (const key in parts) parts[key] += 0; // no -0
	return parts;
}
