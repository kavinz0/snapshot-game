// Connections and rooms. Works on Vercel (web/api/play.js) and on any computer (web/serve.mjs).
import { randomInt, randomUUID } from 'node:crypto';
import { WebSocketServer } from 'ws';
import { answer as reply, open } from './entries.mjs';
import { PLAYERS, Room } from './room.mjs';

export const PROTOCOL = 4; // must match NetClient.PROTOCOL; old pages are asked to reload
const LETTERS = 'ABCDEFGHJKMNPQRSTUVWXYZ'; // no I, L or O: they look like 1 and 0
const instance = randomUUID().slice(0, 6);
const rooms = new Map();
const entries = open();
export const answer = (req, res) => reply(req, res, entries);
const MOST_ROOMS = 300, SPEED = Number(process.env.SNAPSHOT_SPEED ?? 1), MOST_MESSAGES = 60 * SPEED, SILENT = 15000, FORGET = 90;
const now = () => (Date.now() / 1000) * SPEED; // tests run a match faster
let timer;

function tick() {
	for (const [code, r] of rooms) {
		if (!r.connected().length && now() - r.emptySince > FORGET) rooms.delete(code);
		else try { r.tick(); } catch (e) { console.error('room', code, e); }
	}
	if (!rooms.size) { clearInterval(timer); timer = undefined; }
}

function find(m) {
	const wanted = String(m.room ?? '').toUpperCase();
	if (wanted === '*') for (const r of rooms.values()) if (r.open && r.phase === 'lobby' && r.connected().length && r.people() < PLAYERS) return r;
	if ((wanted && wanted !== '*') || m.look) return rooms.get(wanted); // look: only if there is one already
	if (rooms.size >= MOST_ROOMS) return undefined;
	let code;
	do code = Array.from({ length: 4 }, () => LETTERS[randomInt(LETTERS.length)]).join(''); while (rooms.has(code));
	const r = new Room(code, { open: wanted === '*', mode: m.mode, now, entries: entries?.enter });
	rooms.set(code, r);
	timer ??= setInterval(tick, 50);
	return r;
}

export function attach(server) {
	const wss = new WebSocketServer({ server, maxPayload: 65536, perMessageDeflate: false });
	wss.on('connection', (ws) => {
		let room, player, heard = Date.now(), count = 0, second = 0;
		const link = { send: (d) => { if (ws.readyState === 1 && ws.bufferedAmount < 1e6) ws.send(d); }, close: (c, why) => ws.close(c, why) };
		const bye = (why) => { link.send(JSON.stringify({ t: 'no', why })); ws.close(4000, why); };
		const quiet = setInterval(() => { if (Date.now() - heard > SILENT) ws.terminate(); }, 5000);
		ws.on('error', () => {});
		ws.on('close', () => { clearInterval(quiet); if (player) room.drop(player, link); });
		ws.on('message', (data, binary) => {
			heard = Date.now();
			const s = Math.floor(heard / 1000);
			if (s !== second) { second = s; count = 0; }
			if (++count > MOST_MESSAGES) return ws.close(4008, 'too many messages');
			try {
				if (binary) return player && room.hearBinary(player, data);
				const m = JSON.parse(data);
				if (player) return room.hear(player, m);
				if (m?.t !== 'hello') return;
				if (m.v !== PROTOCOL) return bye('old');
				room = find(m);
				if (!room) return bye(m.look || (m.room && m.room !== '*') ? 'room' : 'busy');
				player = room.join(link, m);
				if (!player) return bye('full');
				link.send(JSON.stringify({ t: 'server', instance, rooms: rooms.size }));
			} catch (e) { console.error('message', e.message); }
		});
	});
	return wss;
}
