// Ranks, results and the queue of ranked play in the Supabase database. The functions live there
// (supabase/migrations/20261225120000_ranked.sql), so that one call does all or nothing. Only this
// server knows the key. Without it there is no ranked play and the game does not mention it.
import { randomUUID } from 'node:crypto';
import rules from '../../data/ranked.json' with { type: 'json' };
import { fingerprint } from './entries.mjs';
import { fresh, seasonAt, settle, turn } from './rating.mjs';

const LATEST = 20; // matches in a profile

// Every method answers undefined when the database could not be reached or said no.
export function open({ url = process.env.SUPABASE_URL, key = process.env.SUPABASE_SECRET_KEY, wait = 6000 } = {}) {
	if (!url || !key) return null;
	const call = async (name, body) => {
		try {
			const r = await fetch(`${url}/rest/v1/rpc/ranked_${name}`, { method: 'POST', headers: { apikey: key, 'Content-Type': 'application/json' }, body: JSON.stringify(body), signal: AbortSignal.timeout(wait) });
			if (r.ok) return r.status === 204 ? null : await r.json();
			console.error('ranked', name, r.status);
		} catch (e) { console.error('ranked', name, e.name); }
	};
	return {
		wait: (server, waiting) => call('wait', { server, waiting }),
		claim: (owners, code) => call('claim', { owners, code }),
		release: (code) => call('release', { code }),
		rows: (owners) => call('rows', { owners }),
		save: (match, results) => call('save', { match, results }),
		profile: (who) => call('profile', { who, latest: LATEST }),
		forget: (who) => call('forget', { who }), // how many matches are gone, -1 during a match
	};
}

// Everybody of `owners` as they stand in this season, with what to remember of the last one.
export async function load(store, owners, season = seasonAt(Date.now()).number) {
	const rows = await store.rows(owners);
	return rows && new Map(owners.map((owner) => {
		const { owner: _, ...row } = rows.find((r) => r.owner === owner) ?? fresh(season);
		return [owner, turn(row, season)];
	}));
}

// What a player may see about themselves. The hidden rating stays here.
export async function profile(store, code) {
	if (!store) return { offered: false };
	const season = seasonAt(Date.now()), owner = fingerprint(code), out = { offered: true, season, placements: rules.placements, player: null, matches: [], seasons: [] };
	if (!owner) return out;
	const p = await store.profile(owner);
	if (!p) return { offered: false };
	if (p.player) {
		const { player, record } = turn(p.player, season.number), { mmr, recent, ...seen } = player;
		out.player = seen;
		if (record) p.seasons.unshift(record); // over, but only written down with the next match
	}
	return { ...out, matches: p.matches, seasons: p.seasons };
}

// The new ranks after a match: worked out once, then saved until the database has said yes. Answers
// what each player may hear, or undefined when nothing was saved. The database knows the match by a
// number of its own, so that nothing leads from a photo for the judges to a rank.
export async function rate(store, { list, ...match }, pause = 2000) {
	const id = randomUUID(), season = seasonAt(Date.now()).number;
	const often = async (ask) => { // a lost answer is asked for again
		for (let i = 0; i < 4; i++) {
			if (i) await new Promise((ok) => setTimeout(ok, pause));
			const said = await ask();
			if (said !== undefined) return said;
		}
	};
	const before = await often(() => load(store, list.map((r) => r.owner), season));
	if (!before) return;
	const all = settle(list.map((r) => ({ ...r, player: before.get(r.owner).player })));
	const results = all.map((r, i) => { const { seat, owner, photos, done } = list[i]; return { ...r, seat, owner, photos, done, record: before.get(owner).record }; });
	if (!await often(() => store.save({ id, season, ...match }, results))) return;
	return all.map(({ player, ...news }, i) => ({ seat: list[i].seat, ...news, peak: player.peak, season_peak: player.season_peak }));
}
