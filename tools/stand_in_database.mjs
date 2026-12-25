// Stands in for the database when the game is tested on this computer. Answers the way Supabase does
// and forgets everything at the end: node tools/stand_in_database.mjs <port>, or start(0) in a test.
// The real rules are in supabase/migrations and are checked by supabase/tests.
import { createServer } from 'node:http';

const seconds = () => Date.now() / 1000;

function ranked() {
	const players = new Map(), matches = new Map(), results = [], seasons = [], queue = [];
	const drop = (list, which) => { for (let i = list.length; i--;) if (which(list[i])) list.splice(i, 1); };
	const old = (q) => seconds() - q.seen > (q.room ? 600 : 8);
	return {
		players, matches, results, seasons, queue,
		wait({ server, waiting }) {
			drop(queue, (q) => old(q) || (!q.room && q.server === server && !waiting.some((w) => w.owner === q.owner)));
			for (const w of waiting) {
				const q = queue.find((e) => e.owner === w.owner);
				if (!q) queue.push({ ...w, server, since: seconds(), seen: seconds(), room: null });
				else if (!q.room) Object.assign(q, { trip: w.trip, server, seen: seconds() });
			}
			return {
				waiting: queue.filter((q) => !q.room).map((q) => ({ owner: q.owner, mmr: q.mmr, points: q.points, trip: q.trip, waited: seconds() - q.since })),
				rooms: Object.fromEntries(queue.filter((q) => q.room && waiting.some((w) => w.owner === q.owner)).map((q) => [q.owner, q.room])),
			};
		},
		claim({ owners, code }) {
			const all = queue.filter((q) => owners.includes(q.owner) && !q.room && !old(q));
			if (all.length !== owners.length) return false;
			for (const q of all) Object.assign(q, { room: code, seen: seconds() });
			return true;
		},
		release({ code }) { drop(queue, (q) => q.room === code); return null; },
		rows: ({ owners }) => owners.filter((o) => players.has(o)).map((owner) => ({ owner, ...players.get(owner) })),
		save({ match, results: list }) {
			if (matches.has(match.id)) return 'already';
			if (list.some((r) => (players.get(r.owner)?.games ?? 0) !== r.player.games - 1)) return undefined; // worked out from old numbers
			matches.set(match.id, { ...match, players: list.length, played_at: new Date().toISOString() });
			for (const { player, record, ...r } of list) {
				players.set(r.owner, player);
				results.unshift({ match: match.id, ...r });
				if (record) seasons.unshift({ owner: r.owner, ...record });
			}
			return 'ok';
		},
		profile: ({ who, latest }) => ({
			player: players.get(who) ?? null,
			matches: results.filter((r) => r.owner === who).slice(0, latest).map(({ match, owner, seat, ...r }) => { const { id, ...m } = matches.get(match); return { ...r, ...m }; }),
			seasons: seasons.filter((s) => s.owner === who).map(({ owner, ...s }) => s),
		}),
		forget({ who }) {
			if (queue.some((q) => q.owner === who && q.room && !old(q))) return -1;
			const n = results.filter((r) => r.owner === who).length;
			for (const list of [queue, results, seasons]) drop(list, (e) => e.owner === who);
			players.delete(who);
			return n;
		},
	};
}

export async function start(port) {
	const rows = [], calls = [], ranks = ranked();
	const server = createServer(async (req, res) => {
		let body = '';
		for await (const c of req) body += c;
		calls.push([req.method, req.headers.apikey]);
		const rpc = req.url.match(/\/rpc\/ranked_(\w+)$/);
		if (rpc) {
			const out = ranks[rpc[1]](JSON.parse(body));
			if (out === null) return res.writeHead(204).end();
			return res.writeHead(out === undefined ? 400 : 200, { 'Content-Type': 'application/json' }).end(JSON.stringify(out ?? { message: 'no' }));
		}
		if (req.method === 'POST') {
			const e = JSON.parse(body);
			if (rows.some((q) => q.match === e.match && (q.seat === e.seat || q.owner === e.owner))) return res.writeHead(409).end();
			rows.push(e);
			return res.writeHead(201).end();
		}
		const owner = new URL(req.url, 'http://x').searchParams.get('owner').slice(3), mine = rows.filter((e) => e.owner === owner);
		for (const e of mine) e.gone = true;
		res.writeHead(200, { 'Content-Range': `*/${mine.length}` }).end();
	});
	await new Promise((ok) => server.listen(port, '127.0.0.1', ok));
	return { rows, calls, queue: ranks.queue, ranks, url: `http://127.0.0.1:${server.address().port}`, close: () => { server.close(); server.closeAllConnections(); } };
}

if (process.argv[1] === import.meta.filename) await start(Number(process.argv[2]));
