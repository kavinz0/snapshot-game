// One match room. It owns the clock, the phases, camera uses and the final ranking; browsers only
// ask. No network and no timers in here: time comes in through now(), so tests can run a whole
// match in a moment. Times are seconds. See documentation/MULTIPLAYER.md for every message.
import { randomInt, randomUUID } from 'node:crypto';
import { fingerprint } from './entries.mjs';
import modes from '../../data/match_modes.json' with { type: 'json' };
import catalog from '../../data/objectives.json' with { type: 'json' };
import themes from '../../data/themes.json' with { type: 'json' };
import cast from '../../data/bots.json' with { type: 'json' };
import subjects from '../../data/subjects.json' with { type: 'json' };
import ranked from '../../data/ranked.json' with { type: 'json' };

export const PLAYERS = 8;
const CAMERA_USES = 10;
const LEAD = modes.theme_seconds; // everyone reads the theme before the countdown begins
const LATE_JOIN = 15; // seconds into photography during which someone can still step in
const LOCK_GRACE = 1.5; // for edits that were sent at the last moment
const SCORE_WAIT = 20;
const AUTO_START = 20; // a quick match with two or more players starts by itself
const RESULTS_TIME = 45; // before a quick match goes on by itself
const LOBBY_GRACE = 12; // how long a lost connection keeps its place in the lobby
const TOP_SPEED = 14; // metres a second, well above sprinting downhill
const MAX_SMALL = 40000;
const EXTRA_TIME = 3; // a Time Fragment, as in PowerUps.EXTRA_TIME
const NUMBERS = 40; // photo numbers are never used twice, also not after a photo that did not count
const LAG_EXCUSE = 0.4; // how much earlier than its arrival a claim may say it was
const JAM_GRACE = 0.4; // what a disrupted player does before the news can have reached them counts
const POSE_FLOATS = 15; // 12 for the transform, zoom, focus, flash
const ZOOM_MAX = 6; // as in Framing.ZOOM_MAX
const FEWEST = ranked.queue.players.at(-1)[1]; // players of a ranked match: with two, nobody can say which device miscounted
const HOSTS = ['ready', 'start', 'bots', 'theme']; // what nobody may say in a ranked room
const FOR_BOTS = ['shot', 'edit', 'submit']; // what a browser may say for a bot that it runs

export const cleanName = (s) => String(s ?? '').normalize('NFC').replace(/[^\p{L}\p{N} _.'-]/gu, '').replace(/\s+/g, ' ').trim().slice(0, 16) || 'Photographer';
const draw = (list) => list[randomInt(list.length)];
const playable = (id, ranked) => typeof id === 'string' && Object.hasOwn(themes.themes, id) && themes.themes[id][ranked ? 'ranked' : 'casual'];
const number = (v, low, high) => (Number.isFinite(v) ? Math.min(Math.max(v, low), high) : low);

export class Room {
	constructor(code, { open = false, mode = modes.default, now, entries, guests, rated }) {
		this.code = code;
		this.open = open; // may strangers be placed here?
		this.guests = guests; // a ranked match: owner -> { mmr, points } of those who may come in, and nobody else
		this.rated = rated; // changes the ranks: async (report) => news for each seat; null when there is nothing to change
		this.over = false; // a ranked room is for one match
		this.opened = now();
		this.config = guests || modes.modes[mode]?.open ? { id: mode, ...modes.modes[mode] } : { id: modes.default, ...modes.modes[modes.default] };
		this.now = now;
		this.entries = entries; // saves a photo for judging: async (entry) => 'ok', 'already' or 'failed'
		this.players = new Map();
		this.host = '';
		this.phase = 'lobby'; // lobby, match, scoring
		this.auto = 0;
		this.start = 0;
		this.match = 0;
		this.seed = 0;
		this.theme = '';
		this.wish = ''; // the theme the host of a private match wants next, '' for a surprise
		this.recent = []; // themes this room has played, newest first
		this.shared = []; // ids of the objectives that everybody has
		this.taken = new Map(); // subject -> { by, until }: photographed, and out of reach for a while
		this.emptySince = now();
		this.fillAt = 0; // when bots take the free seats of a quick match
		this.filled = false;
	}

	// --- people -------------------------------------------------------------------------------

	connected() { return [...this.players.values()].filter((p) => p.link); }
	playing() { return [...this.players.values()].filter((p) => p.in); }
	bots() { return [...this.players.values()].filter((p) => p.bot); }
	people() { return this.players.size - this.bots().length; }

	join(link, { name, token, recent, owner }) {
		let p = [...this.players.values()].find((q) => (this.guests ? q.owner === owner : q.token === token));
		if (this.guests && (!this.guests.has(owner) || p?.gone || !p && (this.over || this.isLate()))) return null;
		if (p) {
			p.link?.close(4001, 'opened somewhere else');
			p.link = link;
			p.backAt = this.now();
			p.away = this.now() - (p.lostAt ?? this.now());
			p.backlog = this.imagesFor(p);
		} else {
			if (this.players.size >= PLAYERS && this.phase === 'lobby') this.dismiss(this.bots().at(-1)); // a person goes first
			if (this.players.size >= PLAYERS) return null;
			p = { id: randomUUID().slice(0, 8), token: randomUUID(), slot: this.freeSlot(), name: this.freeName(cleanName(name)), ready: false, in: false, owner };
			p.recent = Array.isArray(recent) ? recent.slice(0, themes.again.length) : []; // played elsewhere
			this.players.set(p.id, p);
			p.link = link;
			this.enter(p, this.phase === 'match' && !this.isLate());
		}
		p.heard = this.now();
		if (!this.players.get(this.host)?.link) this.host = p.id;
		if (this.open && this.mayHaveBots() && !this.fillAt) this.fillAt = this.now() + this.config.bots.wait_seconds;
		if (this.phase === 'lobby') this.seatBots();
		this.send(p, { t: 'welcome', id: p.id, token: p.token, slot: p.slot, kept: p.shots.map((s) => s.n), lost: p.lost, entered: p.entry?.done ? p.entry.n : 0, bots: this.bots().filter((b) => b.in && b.by === p.id).map((b) => b.slot) });
		this.tell();
		if (this.phase === 'scoring') this.send(p, this.lockedMessage());
		else if (this.phase === 'lobby' && this.results) this.send(p, this.results);
		if (p.news) this.send(p, p.news);
		for (const b of this.bots()) if (b.by === p.id) this.handOut(b);
		this.findHands();
		return p;
	}

	isLate() { return this.phase !== 'lobby' && this.time() >= this.config_countdown() + LATE_JOIN; }

	freeSlot() {
		const used = new Set([...this.players.values()].map((q) => q.slot));
		let slot = 0;
		while (used.has(slot)) slot++;
		return slot;
	}

	freeName(name) {
		const taken = new Set([...this.players.values()].map((p) => p.name.toLowerCase()));
		let out = name;
		for (let i = 2; taken.has(out.toLowerCase()); i++) out = `${name.slice(0, 13)} ${i}`;
		return out;
	}

	enter(p, taking_part) {
		Object.assign(p, { in: taking_part, ready: false, shots: [], lost: [], number: 0, edits: {}, done: false, left: 0, flashes: 0, safe: 0, hit: 0, jammed: 0, rested: 0, extra: 0, at: null, moved: false, votes: null, backlog: [], entry: null });
	}

	drop(p, link) { // the connection is gone; the place stays for a while
		if (p.link !== link) return;
		p.link = null;
		p.ready = false;
		p.lostAt = this.now();
		if (this.host === p.id) this.host = this.connected()[0]?.id ?? p.id;
		if (!this.connected().length) this.emptySince = this.now();
		this.findHands();
		this.tell();
	}

	leave(p) {
		this.drop(p, p.link);
		if (!p.in) {
			this.players.delete(p.id);
			this.guests?.delete(p.owner);
		} else p.gone = true; // finished photos still count
		this.tell();
	}

	// --- bots ---------------------------------------------------------------------------------

	// A bot has a seat like anybody, but no connection: the browser of one of the players moves it,
	// because only a browser can see the park. The rules below check it like a person. It never counts
	// points, enters a photo for judging or plays ranked.
	mayHaveBots() { return Boolean(this.config.bots) && !this.config.ranked; }

	invite(tier) {
		const names = new Set([...this.players.values()].map((p) => p.name));
		const p = { id: randomUUID().slice(0, 8), token: randomUUID(), slot: this.freeSlot(), name: draw(cast.names.filter((n) => !names.has(n))), ready: true, bot: { tier, style: draw(Object.keys(cast.styles)) }, by: '', recent: [] };
		this.enter(p, false);
		p.ready = true;
		this.players.set(p.id, p);
	}

	dismiss(p) { if (p) this.players.delete(p.id); }

	// A quick match looks for people first. Then bots take the free seats, and give them back.
	seatBots() {
		if (!this.open || !this.mayHaveBots()) return;
		if (!this.filled && this.fillAt && this.now() >= this.fillAt) this.filled = true;
		if (!this.filled) return;
		const want = Math.max(this.config.bots.seats - this.people(), 0), before = this.bots().length;
		while (this.bots().length > want) this.dismiss(this.bots().at(-1));
		while (this.bots().length < want) this.invite(this.config.bots.tiers[this.bots().length % this.config.bots.tiers.length]);
		if (before !== want) this.tell();
	}

	// The host of a private match says which bots there should be; those that stay keep their name.
	wishBots(of) {
		const wanted = (Array.isArray(of) ? of : []).filter((t) => typeof t === 'string' && Object.hasOwn(cast.tiers, t)).slice(0, PLAYERS - this.people());
		const here = this.bots(), missing = [];
		for (const tier of wanted) {
			const i = here.findIndex((b) => b.bot.tier === tier);
			if (i >= 0) here.splice(i, 1); else missing.push(tier);
		}
		for (const b of here) this.dismiss(b);
		for (const tier of missing) this.invite(tier);
		this.tell();
	}

	// Every bot needs a browser that runs it: the one with the fewest. When that one goes away and
	// somebody else is there, they carry on from what the server knows.
	findHands() {
		if (this.phase !== 'match') return;
		const hands = this.connected().filter((p) => p.in);
		if (!hands.length) return;
		for (const b of this.bots()) {
			if (!b.in || this.players.get(b.by)?.link) continue;
			b.by = hands.reduce((a, p) => (this.runs(p) < this.runs(a) ? p : a)).id;
			this.handOut(b);
		}
	}

	runs(p) { return this.bots().filter((b) => b.by === p.id).length; }

	handOut(b) {
		if (this.phase === 'match' && b.in && !b.done) this.send(this.players.get(b.by), { t: 'take', slot: b.slot, name: b.name, ...b.bot, number: b.number, at: b.at && { x: b.at.x, z: b.at.z }, lost: b.lost, shots: b.shots.map(({ n, at, pose, on, small }) => ({ n, at, pose, on, seen: Boolean(small) })) });
	}

	botOf(p, slot) { return this.bots().find((b) => b.slot === slot && b.by === p.id); }

	// --- time ---------------------------------------------------------------------------------

	config_countdown() { return modes.countdown_seconds; }
	time() { return this.now() - this.start; }
	photoEnd() { return this.config_countdown() + this.config.photo_seconds; }
	editEnd() { return this.photoEnd() + this.config.edit_seconds; }

	// Any theme, but one that this room or a player has just played is less likely. Never impossible,
	// and in ranked play nobody's wish or past counts.
	drawTheme() {
		const ranked = Boolean(this.config.ranked);
		const list = Object.keys(themes.themes).filter((id) => playable(id, ranked));
		if (ranked) return draw(list);
		if (playable(this.wish)) return this.wish;
		const lists = [this.recent, ...this.connected().map((p) => p.recent)];
		const weights = list.map((id) => Math.min(1, ...lists.map((l) => themes.again[l.indexOf(id)] ?? 1)));
		let left = (randomInt(2 ** 31) / 2 ** 31) * weights.reduce((a, b) => a + b, 0);
		return list.find((id, i) => (left -= weights[i]) < 0) ?? list.at(-1);
	}

	begin() {
		this.phase = 'match';
		this.match++;
		this.matchId = randomUUID(); // means nothing outside the database
		this.seed = randomInt(1, 2 ** 31 - 1);
		this.theme = this.drawTheme();
		this.wish = '';
		this.recent = [this.theme, ...this.recent.filter((id) => id !== this.theme)].slice(0, themes.again.length);
		for (const p of this.players.values()) p.recent = [];
		const list = themes.themes[this.theme].objectives;
		this.shared = modes.competition.shared.map((family) => draw(catalog.objectives.filter((o) => o.family === family && !o.alone && list.includes(o.id))).id);
		this.taken.clear();
		this.start = this.now() + LEAD;
		this.auto = 0;
		this.results = null;
		for (const p of [...this.players.values()]) {
			if (p.gone) this.players.delete(p.id);
			else this.enter(p, Boolean(p.link || p.bot || this.guests)); // a guest whose line is down just now can still come back
			p.by = '';
		}
		this.tell();
		this.findHands();
	}

	// Called twenty times a second. Each step can only move the match forward.
	tick() {
		const now = this.now();
		if (this.phase === 'lobby') {
			if (this.guests) return this.gather();
			for (const p of [...this.players.values()]) if (!p.link && !p.bot && (p.gone || now - p.lostAt > LOBBY_GRACE)) { this.players.delete(p.id); this.tell(); }
			this.seatBots();
			const here = this.connected(), alone = here.length === 1;
			if (!here.length && this.open && this.fillAt) { // whoever comes next starts with a new search
				this.fillAt = 0;
				this.filled = false;
				for (const b of this.bots()) this.dismiss(b);
			}
			if (!here.length || here.length + this.bots().length < 2) { if (this.auto) { this.auto = 0; this.tell(); } }
			else if (here.every((p) => p.ready)) this.begin();
			else if (this.open && !this.auto) {
				if (alone && this.results) return; // nobody waits, so the next match is up to the player
				this.auto = now + (alone ? this.config.bots.start_seconds : AUTO_START);
				this.tell();
			} else if (this.auto && now >= this.auto) this.begin();
			return;
		}
		this.sendMoves();
		if (now - (this.lastImages ?? 0) >= 0.09) { this.lastImages = now; this.sendImages(); }
		if (this.phase === 'match') {
			this.settle();
			const people = this.playing();
			if (this.time() >= this.editEnd() + LOCK_GRACE || (this.time() > this.photoEnd() && people.every((p) => p.done || p.gone))) this.lock();
		} else if (this.phase === 'scoring') {
			const waiting = this.playing().some((p) => p.link && !p.votes);
			if (!waiting || now > this.lockedAt + SCORE_WAIT) this.finish();
		}
	}

	// A ranked match begins by itself, when all have arrived or enough of them after a while.
	gather() {
		if (this.over) return;
		const here = this.connected().length;
		if (!this.auto && (here === this.guests.size || this.now() > this.opened + ranked.queue.arrive_seconds)) {
			this.auto = this.now() + ranked.queue.start_seconds;
			this.tell();
		}
		if (!this.auto || this.now() < this.auto) return;
		if (here >= FEWEST) return this.begin();
		this.over = true;
		this.send(null, { t: 'cancelled' });
		this.rated(null);
	}

	lock() {
		this.settle(true); // nothing may stay undecided when the points are counted
		this.phase = 'scoring';
		this.lockedAt = this.now();
		for (const p of this.playing()) p.done = true;
		this.send(null, this.lockedMessage());
		this.tell();
	}

	lockedMessage() {
		return { t: 'locked', match: this.match, players: this.playing().map((p) => ({ slot: p.slot, left: p.left, edits: p.edits, shots: p.shots.filter((s) => s.small).map(({ n, at, pose, on }) => ({ n, at, pose, on })) })) };
	}

	// Every browser counted every player's points from the same photos and edits. The result most of
	// them agree on stands. If two of two disagree, the lower one stands and is marked.
	finish() {
		const votes = this.playing().filter((p) => p.votes);
		const list = this.playing().map((p) => {
			const found = votes.map((v) => v.votes[p.slot]).filter(Boolean);
			const by = new Map();
			for (const f of found) by.set(f.total, [...(by.get(f.total) ?? []), f]);
			const best = [...by.values()].sort((a, b) => b.length - a.length || a[0].total - b[0].total)[0];
			const most = best?.length > found.length / 2;
			return { slot: p.slot, name: p.name, ...(p.bot && { bot: p.bot }), ...(this.guests && p.gone && { gone: true }), ...(best?.[0] ?? { total: 0, exact: 0, photos: [] }), sure: this.guests ? most && best.length > 1 : by.size <= 1 || most };
		}).sort((a, b) => Boolean(a.gone) - Boolean(b.gone) || b.total - a.total || b.exact - a.exact); // whoever leaves a ranked match is last
		let place = 0;
		list.forEach((e, i) => { if (!i || e.exact !== list[i - 1].exact || e.total !== list[i - 1].total || e.gone !== list[i - 1].gone) place = i + 1; e.place = place; });
		const rated = Boolean(this.guests) && list.every((e) => e.sure);
		this.results = { t: 'results', match: this.match, list, ...(this.guests && { rated }) };
		this.phase = 'lobby';
		this.auto = this.open && this.connected().length > 1 ? this.now() + RESULTS_TIME : 0;
		this.send(null, this.results);
		for (const p of this.players.values()) { p.in = false; p.ready = Boolean(p.bot); if (!p.link) p.lostAt = Math.max(p.lostAt ?? 0, this.now()); }
		this.over = Boolean(this.guests);
		this.tell();
		if (this.over) this.rank(rated && list);
	}

	// New ranks for everybody, or for nobody. Each player hears only about their own.
	async rank(list) {
		const at = (slot) => [...this.players.values()].find((p) => p.slot === slot);
		const news = await this.rated(list ? { mode: this.config.id, map: themes.themes[this.theme].map, theme: this.theme, list: list.map((e) => ({ seat: e.slot, owner: at(e.slot).owner, place: e.place, total: e.total, photos: e.photos, done: e.photos.filter(Boolean).length })) } : null);
		for (const p of this.players.values()) {
			const { seat, ...mine } = news?.find((e) => e.seat === p.slot) ?? { why: list ? 'failed' : 'open' };
			this.send(p, p.news = { t: 'rank', ...mine });
		}
	}

	// --- messages -----------------------------------------------------------------------------

	hear(p, m) {
		p.heard = this.now();
		if (this.guests && HOSTS.includes(m.t)) return;
		if (m.as !== undefined) {
			p = FOR_BOTS.includes(m.t) ? this.botOf(p, m.as) : null;
			if (!p) return;
		}
		switch (m.t) {
			case 'ping': return this.send(p, { t: 'pong', c: m.c, s: this.now() });
			case 'ready': if (this.phase === 'lobby') { p.ready = Boolean(m.on); this.tell(); } return;
			case 'start': if (this.phase === 'lobby' && p.id === this.host && this.connected().length + this.bots().length > 1) this.begin(); return;
			case 'bots': if (this.phase === 'lobby' && p.id === this.host && !this.open && this.mayHaveBots()) this.wishBots(m.of); return;
			case 'theme': if (this.phase === 'lobby' && p.id === this.host && !this.open && (m.id === '' || playable(m.id, this.config.ranked))) { this.wish = m.id; this.tell(); } return;
			case 'shot': return this.shot(p, m);
			case 'flash': return this.flash(p, m);
			case 'extra': if (this.config.time_fragment && this.phase === 'match' && p.in && this.time() <= this.photoEnd() + 0.5) p.extra = EXTRA_TIME; return;
			case 'edit': if (this.editing(p)) p.edits = this.cleanEdits(p, m.edits); return;
			case 'submit':
				if (!this.editing(p)) return;
				p.edits = this.cleanEdits(p, m.edits);
				p.left = number(m.left, 0, Math.max(this.editEnd() - this.time() + 0.75, 0));
				if (this.time() > this.editEnd()) p.left = 0;
				p.done = true;
				return this.tell();
			case 'scores': if (this.phase === 'scoring' && p.in) p.votes = this.cleanVotes(m.of); return;
			case 'enter': return this.enterPhoto(p, m);
			case 'leave': return this.leave(p);
		}
	}

	// One photo of this player goes to the judges. Everything about it comes from what this server
	// recorded during the match; the browser only says which photo, and which objective it was for.
	async enterPhoto(p, m) {
		const say = (n, why) => this.send(p, { t: 'entered', n, ok: !why, ...(why && { why }) });
		const s = p.shots.find((q) => q.n === m.n), owner = fingerprint(m.by), theme = themes.themes[this.theme];
		if (!this.entries || !p.done || p.entry && !p.entry.done) return say(m.n, 'not now');
		if (p.entry) return say(p.entry.n);
		if (!s || s.open) return say(m.n, 'no photo');
		if (!owner) return say(m.n, 'no code');
		if (!theme.objectives.includes(m.for)) return say(m.n, 'wrong objective');
		const entry = p.entry = { n: s.n, done: false };
		const recipe = { park: themes.parks[theme.map], mode: this.config.id, at: s.at, pose: s.pose, edit: p.edits[s.n] ?? {} };
		const saved = await this.entries({ match: this.matchId, seat: p.slot, owner, map: theme.map, theme: this.theme, objective: m.for, recipe });
		if (saved === 'ok') entry.done = true;
		else if (p.entry === entry) p.entry = null; // the next match may have begun meanwhile
		say(s.n, saved === 'ok' ? '' : saved);
	}

	editing(p) { return this.phase === 'match' && p.in && !p.done && this.time() > this.photoEnd() - 0.5; }

	shot(p, m) {
		const why = this.refuse(p, m);
		if (why) return this.send(p, { t: 'refused', n: m.n, why });
		const s = { n: m.n, at: m.at, pose: Buffer.from(m.pose, 'base64').toString('base64') };
		if (m.on !== undefined) Object.assign(s, { on: m.on, open: true, heard: this.now(), fair: Math.max(m.at, this.time() - LAG_EXCUSE) });
		p.number = m.n;
		p.shots.push(s);
		if (s.open && !this.isFree(s.on, s)) this.lose(p, s);
	}

	// --- subjects that are out of reach for a while -------------------------------------------

	// Is this a subject that everybody is after, in this park, and could the player see it from there?
	// Whether the photo really shows it is checked by every browser when the points are counted.
	contested(id, x, z) {
		if (typeof id !== 'string' || !Object.hasOwn(subjects, id)) return false;
		const kind = id.slice(0, id.lastIndexOf('_')), at = subjects[id];
		return this.shared.some((o) => { const c = catalog.objectives.find((q) => q.id === o); return c.kind === kind && modes.competition.exhaustible.includes(c.family); })
			&& Math.hypot(x - at[0], z - at[1]) <= at[2];
	}

	// Out of reach at the moment that counts, or when the shutter was really pressed: a photo from a
	// dead line arrives late, when the animal may be free again.
	isFree(id, s) {
		const t = this.taken.get(id);
		return !t || (t.until <= s.fair && !(s.at >= t.until - modes.competition.exhaust_seconds && s.at < t.until));
	}

	// A photo of a contested subject waits a blink before it counts, so that the earlier shutter wins
	// and not the faster connection. An exact tie goes to the lower place.
	settle(now = false) {
		const open = this.playing().flatMap((p) => p.shots.filter((s) => s.open).map((s) => ({ p, s })));
		for (const id of new Set(open.map((c) => c.s.on))) {
			const rivals = open.filter((c) => c.s.on === id);
			if (!now && this.now() < Math.min(...rivals.map((c) => c.s.heard)) + modes.competition.settle_seconds) continue;
			rivals.sort((a, b) => a.s.fair - b.s.fair || a.p.slot - b.p.slot);
			for (const { p, s } of rivals) if (this.isFree(id, s)) this.take(p, s); else this.lose(p, s);
		}
	}

	take(p, s) {
		s.open = false;
		const until = s.fair + modes.competition.exhaust_seconds;
		this.taken.set(s.on, { by: p.slot, until });
		this.send(null, { t: 'taken', id: s.on, by: p.slot, n: s.n, at: s.fair, until });
	}

	lose(p, s) { // the photo does not count and its camera use comes back
		p.shots = p.shots.filter((q) => q !== s);
		const { by, until } = this.taken.get(s.on);
		p.lost.push({ n: s.n, id: s.on, by });
		this.send(p, { t: 'lost', n: s.n, id: s.on, by, until });
	}

	// One camera use to disrupt another player's camera for two seconds. The server decides, so nobody
	// can be hit twice in a row, from too far away or by a message that was made up.
	flash(p, m) {
		const time = this.time(), { seconds, safe_seconds, cooldown_seconds, reach } = modes.flash;
		const q = this.playing().find((o) => o.slot === m.slot);
		let why = '';
		if (this.phase !== 'match' || !p.in || time < this.config_countdown() || time > this.photoEnd() + p.extra) why = 'no match';
		else if (p.shots.length + p.flashes >= CAMERA_USES) why = 'no camera uses left';
		else if (!q || q === p || !(q.link || q.bot) || !q.at || !p.at) why = 'nobody there';
		else if (this.isJammed(p, time)) why = 'disrupted';
		else if (time < p.rested) why = 'not ready yet';
		else if (time < q.safe) why = 'still safe';
		else if (Math.hypot(p.at.x - q.at.x, p.at.z - q.at.z) > reach + 5) why = 'too far away';
		if (why) return this.send(p, { t: 'refused', flash: true, n: 0, why });
		p.flashes++;
		p.rested = time + cooldown_seconds;
		q.hit = time;
		q.jammed = time + seconds;
		q.safe = q.jammed + safe_seconds;
		this.send(null, { t: 'flashed', by: p.slot, slot: q.slot, until: q.jammed, safe: q.safe, ready: p.rested });
	}

	isJammed(p, time) { return time > p.hit + JAM_GRACE && time < p.jammed; }

	refuse(p, m) {
		if (this.phase !== 'match' || !p.in) return 'no match';
		if (p.shots.length + p.flashes >= CAMERA_USES) return 'no camera uses left';
		const last = p.shots.at(-1), line = p.bot ? this.players.get(p.by) ?? p : p;
		if (!Number.isInteger(m.n) || m.n <= p.number || m.n > NUMBERS) return 'wrong number';
		// Photos taken while the connection was down arrive together when it is back.
		const patience = 2.5 + (this.now() - (line.backAt ?? -99) < 5 ? line.away + 5 : 0);
		if (!Number.isFinite(m.at) || m.at < this.config_countdown() || m.at > this.photoEnd() + p.extra + 0.1 || m.at > this.time() + 0.5 || m.at < this.time() - patience) return 'wrong time';
		if (last && m.at - last.at < 0.3) return 'too fast';
		if (this.isJammed(p, m.at)) return 'disrupted';
		const raw = Buffer.from(typeof m.pose === 'string' ? m.pose : '', 'base64');
		if (raw.length !== POSE_FLOATS * 4) return 'wrong pose';
		const f = Array.from({ length: POSE_FLOATS }, (_, i) => raw.readFloatLE(i * 4));
		if (!f.every(Number.isFinite) || f[12] < 0.99 || f[12] > ZOOM_MAX + 0.01 || f[13] <= 0) return 'wrong pose';
		if (p.at && Math.hypot(f[9] - p.at.x, f[11] - p.at.z) > 3 + TOP_SPEED * Math.abs(m.at - p.at.time)) return 'too far away';
		if (m.on !== undefined && !this.contested(m.on, f[9], f[11])) return 'wrong subject';
		return '';
	}

	cleanEdits(p, edits) { // plain numbers only, for photos that exist; the game limits their range
		const out = {};
		for (const s of p.shots) {
			const e = edits?.[s.n];
			if (!e || typeof e !== 'object') continue;
			const look = Object.fromEntries(Object.entries(e.look ?? {}).filter(([k, v]) => /^[a-z]{3,12}$/.test(k) && Number.isFinite(v)).slice(0, 12));
			const crop = Array.isArray(e.crop) && e.crop.length === 4 && e.crop.every(Number.isFinite) ? e.crop : [0, 0, 1, 1];
			out[s.n] = { look, crop, aspect: number(e.aspect, 0, 4), angle: number(e.angle, -45, 45) };
		}
		return out;
	}

	cleanVotes(of) {
		const out = {};
		for (const v of Array.isArray(of) ? of.slice(0, PLAYERS) : [])
			if (Number.isInteger(v?.slot)) out[v.slot] = { total: Math.round(number(v.total, 0, 510)), exact: number(v.exact, 0, 510), photos: (Array.isArray(v.photos) ? v.photos : []).slice(0, 5).map((n) => Math.round(number(n, 0, 100))) };
		return out;
	}

	hearBinary(p, b) {
		p.heard = this.now();
		if (b[0] === 5) { // where the bots of this browser are, all in one: seat, then the same as below
			for (let i = 1; i + 13 <= b.length && i < 1 + 13 * PLAYERS; i += 13) {
				const q = this.botOf(p, b[i]);
				if (q) this.hearBinary(q, Buffer.concat([Buffer.from([1]), b.subarray(i + 1, i + 13)]));
			}
		} else if (b[0] === 6) { // a photo of a bot: seat, then the same as below
			const q = this.botOf(p, b[1]);
			if (q) this.hearBinary(q, Buffer.concat([Buffer.from([3]), b.subarray(2)]));
		} else if (b[0] === 1 && b.length === 13 && this.phase === 'match' && p.in) {
			const time = this.time();
			const x = b.readInt16LE(1) / 100, z = b.readInt16LE(5) / 100;
			if (p.at && Math.hypot(x - p.at.x, z - p.at.z) > 1.5 + TOP_SPEED * (time - p.at.time)) return; // nobody is that fast
			p.at = { x, z, time };
			p.move = Buffer.from(b.subarray(1));
			p.moved = true;
		} else if (b[0] === 3 && b.length > 60 && b.length <= MAX_SMALL && this.phase === 'match' && p.in) {
			const s = p.shots.find((q) => q.n === b[1]);
			if (!s || s.small) return;
			s.small = Buffer.from(b);
			s.small[0] = 4;
			for (const q of this.playing()) if (q !== p && !q.bot) q.backlog.push([p, s]);
		}
	}

	imagesFor(p) { return this.playing().filter((q) => q !== p).flatMap((q) => q.shots.filter((s) => s.small).map((s) => [q, s])); }

	// Small copies wait until nobody is running, then go out one at a time, so they never cause lag.
	sendImages() {
		if (this.time() < this.photoEnd()) return;
		for (const p of this.playing()) {
			const next = p.link && p.backlog.shift();
			if (next) p.link.send(Buffer.concat([Buffer.from([4, next[0].slot]), next[1].small.subarray(1)]));
		}
	}

	sendMoves() { // [2, match time in ms, then 13 bytes for each player who moved]
		const moved = this.playing().filter((p) => p.moved && p.move);
		if (!moved.length || this.phase !== 'match') return;
		const head = Buffer.alloc(5);
		head[0] = 2;
		head.writeUInt32LE(Math.max(Math.round(this.time() * 1000), 0), 1);
		const all = Buffer.concat([head, ...moved.flatMap((p) => { p.moved = false; return [Buffer.from([p.slot]), p.move]; })]);
		for (const p of this.connected()) if (p.in) p.link.send(all);
	}

	send(p, m) {
		if (p?.bot) return this.players.get(p.by)?.link?.send(JSON.stringify({ ...m, as: p.slot }));
		const text = JSON.stringify(m);
		if (p) p.link?.send(text);
		else for (const q of this.connected()) q.link.send(text);
	}

	// The whole state, so a client that missed something is right again after one message.
	tell() {
		this.send(null, {
			t: 'room', code: this.code, open: this.open, entries: Boolean(this.entries), mode: this.config.id, host: this.host, phase: this.phase, auto: this.auto, fill: this.open && this.mayHaveBots() && !this.filled ? this.fillAt : 0, now: this.now(),
			...(this.guests && { guests: this.guests.size, over: this.over }), match: this.match, seed: this.seed, theme: this.theme, wish: this.wish, shared: this.shared, taken: Object.fromEntries([...this.taken].filter(([, v]) => v.until > this.time())), start: this.start,
			players: [...this.players.values()].filter((p) => !p.gone).map((p) => ({ id: p.id, slot: p.slot, name: p.name, ...(p.bot && { bot: p.bot }), ...(this.guests && { points: this.guests.get(p.owner).points }), on: Boolean(p.link || p.bot), ready: p.ready, in: p.in, done: p.done })),
		});
	}
}
