// node --test web/match. Ranked play over real connections: from the queue into one room and back.
import assert from 'node:assert/strict';
import { createServer } from 'node:http';
import test from 'node:test';
import WebSocket from 'ws';
import { start } from '../../tools/stand_in_database.mjs';

const db = await start(0);
Object.assign(process.env, { SUPABASE_URL: db.url, SUPABASE_SECRET_KEY: 'k', SNAPSHOT_SPEED: '40' });
const { answer, attach, PROTOCOL } = await import('./hub.mjs');
const server = createServer(answer);
attach(server);
await new Promise((ok) => server.listen(0, '127.0.0.1', ok));
const at = `127.0.0.1:${server.address().port}`;
test.after(() => { server.close(); server.closeAllConnections(); db.close(); });

const code = (n) => String(n).repeat(32);
function player(n, more = {}) {
	const ws = new WebSocket(`ws://${at}`), got = [], waits = [];
	const p = {
		got, ws, say: (m) => ws.send(JSON.stringify(m)),
		until: (t, ok = () => true) => new Promise((done) => { const seen = got.find((m) => m.t === t && ok(m)); if (seen) done(seen); else waits.push([t, ok, done]); }),
		closed: new Promise((ok) => ws.on('close', (c, why) => ok(String(why)))),
	};
	ws.on('open', () => p.say({ t: 'hello', v: PROTOCOL, room: '#', name: `P${n}`, rank: code(n), ...more }));
	ws.on('message', (d, binary) => { if (binary) return; const m = JSON.parse(d); got.push(m); for (const w of waits.filter(([t, ok]) => t === m.t && ok(m))) { waits.splice(waits.indexOf(w), 1); w[2](m); } });
	return p;
}
const ask = async (body) => (await fetch(`http://${at}`, { method: 'POST', body: JSON.stringify(body) })).json();

test('three players: queue, match, new ranks, and free for the next one', async () => {
	assert.equal((await ask({ rank: '' })).offered, true);
	const people = [1, 2, 3].map((n) => player(n));
	const seen = await people[0].until('queue', (m) => m.looking === 3);
	assert.deepEqual({ ...seen, waited: 0 }, { t: 'queue', waited: 0, looking: 3, near: 3, need: seen.need });
	people[0].say({ t: 'ping', c: 5, trip: 0.08 });
	assert.equal((await people[0].until('pong')).c, 5, 'the clock is right before the match');
	await Promise.all(people.map((p) => p.until('welcome')));
	const room = await people[0].until('room', (m) => m.phase === 'match');
	assert.equal(room.players.length, 3);
	assert.equal(room.mode, 'gold', 'the tier that new players start from');
	const stranger = player(9, { room: room.code });
	assert.equal(await stranger.closed, 'left');
	const casual = player(8, { room: '*' });
	assert.notEqual((await casual.until('room')).code, room.code, 'a quick match never leads into a ranked one');
	casual.ws.close();
	assert.equal((await fetch(`http://${at}`, { method: 'POST', body: JSON.stringify({ forget_rank: code(1) }) })).status, 409);
	await people[0].until('locked');
	for (const p of people) p.say({ t: 'scores', of: [0, 1, 2].map((slot) => ({ slot, total: 300 - slot, exact: 300 - slot, photos: [90, 90, 90, 0, 0] })) });
	const news = await Promise.all(people.map((p) => p.until('rank')));
	assert.deepEqual(news.map((m) => [m.placement, m.place]).sort(), [[1, 1], [1, 2], [1, 3]]);
	assert.equal(db.queue.length, 0);
	assert.equal((await ask({ rank: code(1) })).player.games, 1);
	assert.ok(!people.some((p) => /mmr|"owner"/.test(JSON.stringify(p.got))));
	for (const p of people) p.ws.close();
});

test('closing the page takes a player out of the queue', async () => {
	const p = player(4);
	await p.until('queue', (m) => m.looking === 1);
	p.ws.close();
	for (let i = 0; i < 50 && db.queue.length; i++) await new Promise((ok) => setTimeout(ok, 20));
	assert.equal(db.queue.length, 0);
});

test('without a code there is no ranked play', async () => {
	assert.equal(await player(5, { rank: 'Ana' }).closed, 'away');
});
