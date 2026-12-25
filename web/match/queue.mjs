// Who meets whom in ranked play. Everybody who is looking waits on one copy of the server; the copies
// share one queue in the database. The numbers are in data/ranked.json, under "queue".
import { randomInt } from 'node:crypto';
import rules from '../../data/ranked.json' with { type: 'json' };
import { load } from './ranks.mjs';

const Q = rules.queue, MOST = Q.players[0][1];
const LETTERS = 'ABCDEFGHJKMNPQRSTUVWXYZ';

const width = (p) => Math.min(Q.width.start + Q.width.per_second * p.waited, Q.width.most);
const needed = (waited) => Q.players.findLast(([after]) => waited >= after)[1];

function suits(a, b) {
	if (Math.abs(a.mmr - b.mmr) > Math.min(width(a), width(b))) return false;
	if (a.points !== null && b.points !== null && Math.abs(a.points - b.points) > Q.rank_apart) return false;
	return Math.abs(a.trip - b.trip) <= Q.trip_apart || Math.min(a.waited, b.waited) >= Q.trip_patience;
}

// Matches that can start now, each a list of owners in which everybody suits everybody else.
export function groups(waiting) {
	const out = [], left = [...waiting].sort((a, b) => b.waited - a.waited);
	for (let first; (first = left.shift());) {
		const group = [first], closest = left.filter((p) => suits(first, p)).sort((a, b) => Math.abs(a.mmr - first.mmr) - Math.abs(b.mmr - first.mmr));
		for (const p of closest) if (group.length < MOST && group.every((q) => suits(p, q))) group.push(p);
		if (group.length < needed(first.waited)) continue;
		for (const p of group.slice(1)) left.splice(left.indexOf(p), 1);
		out.push(group.map((p) => p.owner));
	}
	return out;
}

// What the player is told while waiting: how many look, how many of them suit (with the player), and
// how many it takes by now.
export const outlook = (me, waiting) => ({ looking: waiting.length, near: 1 + waiting.filter((p) => p.owner !== me.owner && suits(me, p)).length, need: needed(me.waited) });

export class Queue {
	// `host(code, guests)` opens a room on this copy and answers { room, close }.
	constructor({ store, server, host, speed = 1, every = Q.poll_seconds * 1000 / speed }) {
		Object.assign(this, { store, server, host, speed, every });
		this.waiting = new Map(); // owner -> { owner, say(m), trip(), enter(room), close(), left }
	}

	get size() { return this.waiting.size; }

	add(p) {
		this.waiting.get(p.owner)?.close?.(); // the same player in another window
		this.waiting.set(p.owner, p);
		if (this.every) this.timer ??= setInterval(() => this.step(), this.every);
	}

	remove(owner, p = this.waiting.get(owner)) { if (this.waiting.get(owner) === p) this.waiting.delete(owner); }

	async step() {
		if (this.busy) return;
		this.busy = true;
		try { await this.look(); } catch (e) { console.error('queue', e); }
		this.busy = false;
	}

	async look() {
		const mine = [...this.waiting.values()], isNew = mine.filter((p) => p.mmr === undefined);
		if (isNew.length) for (const [owner, { player }] of await load(this.store, isNew.map((p) => p.owner)) ?? []) Object.assign(isNew.find((p) => p.owner === owner), { mmr: player.mmr, points: player.points });
		const known = mine.filter((p) => p.mmr !== undefined);
		const found = (known.length || !isNew.length) && await this.store.wait(this.server, known.map((p) => ({ owner: p.owner, mmr: p.mmr, points: p.points, trip: p.trip() })));
		if (!mine.length && !this.waiting.size) { clearInterval(this.timer); this.timer = undefined; } // the database knows that nobody waits here
		if (!found) return mine.forEach((p) => p.say({ t: 'queue', away: true }));
		for (const p of known) {
			const code = found.rooms[p.owner];
			if (!code) p.left = false; // the match they left is over
			else if (p.left) p.say({ t: 'queue', busy: true });
			else { this.remove(p.owner, p); p.say({ t: 'go', room: code }); }
		}
		const all = found.waiting.map((w) => ({ ...w, waited: w.waited * this.speed }));
		for (const owners of groups(all)) if (owners.some((o) => this.waiting.has(o))) await this.open(owners, all);
		for (const p of known) {
			const me = all.find((w) => w.owner === p.owner);
			if (me && this.waiting.get(p.owner) === p) p.say({ t: 'queue', waited: Math.floor(me.waited), ...outlook(me, all) });
		}
	}

	async open(owners, all) {
		const code = Array.from({ length: 8 }, () => LETTERS[randomInt(LETTERS.length)]).join('');
		const { room, close } = this.host(code, new Map(owners.map((o) => { const { mmr, points } = all.find((w) => w.owner === o); return [o, { mmr, points }]; })));
		const got = await this.store.claim(owners, code);
		if (!got) { // another copy was faster, or nobody knows
			close();
			if (got === undefined) await this.store.release(code);
			return;
		}
		for (const o of owners) {
			const p = this.waiting.get(o);
			this.waiting.delete(o);
			p?.enter(room);
		}
	}
}
