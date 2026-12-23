// Simulated players against a real match server. Measures what lag feels like: round trips, how old
// a movement is when it arrives, and gaps between packets. Also says whether everyone reached the
// same copy of the server. Usage: node tools/net_load.mjs <ws url> [players] [seconds] [rooms]
import { createRequire } from 'node:module';
const WebSocket = createRequire(new URL('../web/package.json', import.meta.url))('ws');
const [url = 'ws://127.0.0.1:8061/api/play', players = 8, seconds = 25, roomCount = 1] = process.argv.slice(2).map((v, i) => (i ? Number(v) : v));

const rtt = [], age = [], gaps = [], instances = new Map(), failed = [];
const at = (list, q) => (list.length ? Math.round([...list].sort((a, b) => a - b)[Math.min(list.length - 1, Math.floor(list.length * q))]) : NaN);
const say = (list) => `median ${at(list, 0.5)} ms, 95% under ${at(list, 0.95)} ms, worst ${at(list, 1)} ms`;
let bytes = 0, closed = 0;

function join(room, name) {
	return new Promise((done) => {
		const t0 = performance.now();
		const ws = new WebSocket(url);
		const me = { ws, slot: -1, room: null, lastPacket: 0 };
		ws.on('open', () => ws.send(JSON.stringify({ t: 'hello', v: 1, name, room })));
		ws.on('error', (e) => { failed.push(e.message); done(null); });
		ws.on('close', (code) => { if (!me.over) closed++; clearInterval(me.timer); });
		ws.on('message', (d, binary) => {
			bytes += d.length;
			const t = performance.now();
			if (binary) {
				if (d[0] !== 2) return;
				if (me.lastPacket) gaps.push(t - me.lastPacket);
				me.lastPacket = t;
				for (let i = 5; i < d.length; i += 11) if (d[i] !== me.slot) age.push((((t % 30000) - d.readInt16LE(i + 3)) + 30000) % 30000);
				return;
			}
			const m = JSON.parse(d);
			if (m.t === 'welcome') me.slot = m.slot;
			if (m.t === 'no') { failed.push(m.why); done(null); }
			if (m.t === 'pong') rtt.push(t - m.c);
			if (m.t === 'server') { instances.set(m.instance, (instances.get(m.instance) ?? 0) + 1); me.took = t - t0; done(me); }
			if (m.t === 'room') {
				me.room = m;
				if (m.phase === 'match' && !me.timer) {
					let n = 0;
					me.timer = setInterval(() => {
						const b = Buffer.alloc(11); b[0] = 1;
						b.writeInt16LE(Math.round(Math.sin(n / 30 + me.slot) * 500), 1);
						b.writeInt16LE(Math.floor(performance.now() % 30000), 3);
						ws.send(b);
						if (n++ % 20 === 0) ws.send(JSON.stringify({ t: 'ping', c: performance.now() }));
					}, 100);
				}
			}
		});
	});
}

const everyone = [];
await Promise.all(Array.from({ length: roomCount }, async (_, r) => {
	const host = await join('', `Host ${r}`);
	if (!host) return;
	const rest = await Promise.all(Array.from({ length: players - 1 }, (_, i) => join(host.room.code, `Guest ${i}`)));
	const all = [host, ...rest].filter(Boolean);
	everyone.push(...all);
	for (const p of all) p.ws.send(JSON.stringify({ t: 'ready', on: true }));
}));
console.log(`${everyone.length} of ${players * roomCount} joined, copies of the server: ${[...instances].map(([k, n]) => `${k} (${n})`).join(', ')}${failed.length ? ', failed: ' + failed.join(', ') : ''}`);
console.log(`joining: ${say(everyone.map((p) => p.took))}`);
await new Promise((r) => setTimeout(r, seconds * 1000));
console.log(`round trip: ${say(rtt)}`);
console.log(`a movement arrives after: ${say(age)}`);
console.log(`time between packets (100 wanted): ${say(gaps)}`);
console.log(`traffic for each player: ${(bytes / everyone.length / seconds / 1024).toFixed(1)} kB a second, connections lost: ${closed}`);
for (const p of everyone) { p.over = true; p.ws.close(); }
process.exit(failed.length || closed ? 1 : 0);
