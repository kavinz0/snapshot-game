// Online matches with bots, between real copies of the game on this computer: a private match of
// three people and five bots in which one person closes the game half way, and a quick match for one.
//   node tools/bot_net_test.mjs [speed]     4: about a minute
import { spawn } from 'node:child_process';
import { existsSync, mkdtempSync, readFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

const speed = Number(process.argv[2] ?? 4), port = 8060 + speed;
const root = new URL('..', import.meta.url).pathname, dir = mkdtempSync(join(tmpdir(), 'snapshot-bots-'));
const server = spawn('node', [join(root, 'web/serve.mjs'), port, dir], { env: { ...process.env, SNAPSHOT_SPEED: speed }, stdio: ['ignore', 'pipe', 'inherit'] });
await new Promise((ok) => server.stdout.once('data', ok));
let failed = 0;
const check = (ok, what) => { console.log(ok ? 'ok  ' : 'FAIL', what); if (!ok) failed++; };
const roles = ['host', 'stay', 'leave', 'solo'];
await Promise.all(roles.map((role) => new Promise((ok) => {
	const p = spawn(join(root, 'tools/gd.sh'), [String(Math.ceil(260 / speed + 45)), '--headless', 'res://tests/bot_net_test.tscn', '--', role, join(dir, role + '.json'), dir, `--server=ws://127.0.0.1:${port}/api/play`, `--speed=${speed}`], { cwd: root });
	let text = '';
	p.stdout.on('data', (d) => { text += d; });
	p.on('close', () => { if (/ERROR/.test(text.replace(/.*(leaked|still in use).*/g, ''))) console.log(`--- ${role}\n${text}`); ok(); });
})));
server.kill();

const r = Object.fromEntries(roles.map((n) => [n, existsSync(join(dir, n + '.json')) ? JSON.parse(readFileSync(join(dir, n + '.json'))) : null]));
for (const n of roles) check(r[n] && !r[n].stuck, `${n} got to the end${r[n]?.stuck ? ': stuck at ' + r[n].stuck : ''}`);
if (!failed) {
	const { host, stay, leave, solo } = r;
	const bots = host.ranking.filter((e) => e.bot), first = [host, stay, leave].map((q) => q.ran.filter((x) => x[1] === 0).length);
	check(bots.length === 5 && host.ranking.length === 8, `five bots and three people: ${host.ranking.map((e) => `${e.name}${e.bot ? ` (${e.bot.tier})` : ''} ${e.total}`).join(', ')}`);
	check(JSON.stringify(host.ranking) === JSON.stringify(stay.ranking) && host.ranking.every((e) => e.sure), 'both devices counted the same points');
	check(bots.every((e) => e.total > 0 && e.photos.some((p) => p > 0)), 'every bot has photos that count');
	check(bots.every((e) => (stay.walked[e.slot] ?? 0) > 40), `they walk through the park: ${bots.map((e) => Math.round(stay.walked[e.slot] ?? 0) + ' m').join(', ')}`);
	const orphans = leave.ran.map((x) => x[0]);
	check(orphans.length > 0 && orphans.every((s) => [...host.ran, ...stay.ran].some((x) => x[0] === s)), `the ${orphans.length} of the person who left went to somebody else (${first} at first)`);
	for (const n of ['host', 'stay', 'solo']) check(!r[n].refused.length, `${n}: no honest photo refused ${JSON.stringify(r[n].refused)}`);
	const tags = Object.entries(stay.tags);
	check(tags.filter(([, t]) => t.endsWith('(bot)')).length === 5 && tags.filter(([, t]) => !t.endsWith('(bot)')).length === 2, `labels in the park: ${tags.map(([, t]) => t).join(', ')}`);
	check(/bots/i.test(solo.searching) && solo.seats.filter((s) => /\(bot\)\|(Casual|Skilled|Expert)$/.test(s)).length === 3, `alone: "${solo.searching}", then "${solo.found}" with ${solo.seats.slice(0, 4).join(', ')}`);
	check(solo.ranking.length === 4 && solo.board.filter((l) => /bot/i.test(l)).length === 3, 'and they are bots in the results, too');
	check(solo.waited < 25, `whoever submits early does not wait long for bots: ${solo.waited.toFixed(0)} s`);
}
console.log(`[bots online] ${failed} failed`);
process.exit(failed ? 1 : 0);
