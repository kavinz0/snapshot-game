// A whole online match between real copies of the game, on this computer: five players, one of whom
// loses the line, one who closes the game, one late and one too late. Compares what each saw.
//   node tools/net_test.mjs [speed]     4: about a minute. 1: the real 3:30.
import { spawn } from 'node:child_process';
import { existsSync, mkdtempSync, readFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

const speed = Number(process.argv[2] ?? 4), port = 8090 + speed; // so two speeds can run at once
const root = new URL('..', import.meta.url).pathname, dir = mkdtempSync(join(tmpdir(), 'snapshot-net-'));
const server = spawn('node', [join(root, 'web/serve.mjs'), port, dir], { env: { ...process.env, SNAPSHOT_SPEED: speed }, stdio: ['ignore', 'pipe', 'inherit'] });
await new Promise((ok) => server.stdout.once('data', ok));
let failed = 0;
const check = (ok, what) => { console.log(ok ? 'ok  ' : 'FAIL', what); if (!ok) failed++; };

const roles = ['host', 'drop', 'quit', 'late', 'wait'];
const run = (role) => new Promise((ok) => {
	const p = spawn(join(root, 'tools/gd.sh'), [String(Math.ceil(230 / speed + 45)), '--headless', 'res://tests/net_test.tscn', '--', role, join(dir, role + '.json'), dir, `--server=ws://127.0.0.1:${port}`, `--speed=${speed}`], { cwd: root });
	let text = '';
	p.stdout.on('data', (d) => { text += d; });
	p.stderr.on('data', (d) => { text += d; });
	p.on('close', () => { if (/ERROR/.test(text.replace(/.*(leaked|still in use).*/g, ''))) console.log(`--- ${role}\n${text}`); ok(); });
});
await Promise.all(roles.map(run));
server.kill();

const r = Object.fromEntries(roles.map((n) => [n, existsSync(join(dir, n + '.json')) ? JSON.parse(readFileSync(join(dir, n + '.json'))) : null]));
for (const n of roles) check(r[n] && !r[n].stuck, `${n} got to the end${r[n]?.stuck ? ': stuck at ' + r[n].stuck : ''}`);
if (failed) process.exit(1);
const four = ['host', 'drop', 'quit', 'late'], three = ['host', 'drop', 'late'];
const same = (names, key) => new Set(names.map((n) => JSON.stringify(r[n][key]))).size === 1;
check(same(four, 'seed') && same(four, 'sets') && r.host.sets.length === 8, 'every device works out the same eight sets of objectives');
check(four.every((n) => r[n].objectives.slice(0, 2).join() === r.host.objectives.slice(0, 2).join()), `shared by all: ${r.host.objectives.slice(0, 2).join(', ')}`);
check(new Set(four.map((n) => r[n].objectives.slice(2).join())).size === 4, `and different ones for each: ${four.map((n) => r[n].objectives.slice(2).join(', ')).join(' | ')}`);
const { host: d1, quit: d2 } = { host: r.host.duel, quit: r.quit.duel };
check(d1.ready && d2.ready && d1.id === d2.id && d1.claim === d1.id && d2.claim === d1.id, `two players photograph ${d1.id} in the same instant`);
const [winner, loser] = d1.won ? ['host', 'quit'] : ['quit', 'host'];
check(d1.won !== d2.won && d1.by === d2.by && d1.by === r[winner].slot, `one of them gets it, and both know who: ${winner}`);
check(r[winner].duel.after === r[winner].duel.before - 1 && r[loser].duel.after === r[loser].duel.before, 'the other one keeps the camera use');
check(r[loser].lost.some((l) => l[0] === d1.id && l[1] === r[winner].slot) && (r[loser].duel.again ?? false) === false, `and cannot take it again yet: "${r[loser].duel.toast ?? 'moved away'}"`);
const seen = (n) => r[n].taken.map(String);
check(r.host.taken.length > 1 && seen('host').join() === seen('quit').join() && seen('late').every((t) => seen('host').includes(t)), `${r.host.taken.length} captures, the same on every device`);
const again_too_soon = r.host.taken.filter((t, i) => r.host.taken.some((u, j) => j < i && u[0] === t[0] && t[3] - u[3] < 11.99));
check(!again_too_soon.length, `nobody took a subject that was out of reach ${again_too_soon}`);
for (const n of three) check(r[n].uses_left === 10 - r[n].photos_sent - (n === 'host' ? 1 : 0), `${n}: ${r[n].photos_sent} photos, ${r[n].uses_left} camera uses left`);
check(same(four, 'animals') && r.host.animals.length > 8, `${r.host.animals.length / 4} animals in the same places at four moments`);
const at = (n, phase) => { const p = r[n].phases.find((q) => q[0] === phase); return p && p[1] - p[2]; };
for (const [phase, due, names] of [['PHOTOGRAPHY', 3, ['host', 'drop', 'quit']], ['EDITING', 93, ['host', 'drop', 'quit']], ['EDITING', 96, ['late']], ['SUBMITTED', 213, ['host']]]) {
	const off = names.map((n) => at(n, phase) - due);
	check(off.every((d) => d > -0.05 && d < 0.1 * speed), `${phase.toLowerCase()} starts ${due} s after the countdown began, off by ${off.map((d) => Math.round((d / speed) * 1000) + ' ms').join(', ')}`);
}
const errors = [];
for (const a of four) for (const b of four) if (a !== b) for (const [t, x, z] of r[a].seen[r[b].slot] ?? []) {
	const own = r[b].own, i = own.findIndex((p) => p[0] >= t);
	if (i < 1 || own[i][0] - own[i - 1][0] > 0.5) continue;
	const k = (t - own[i - 1][0]) / (own[i][0] - own[i - 1][0]);
	errors.push(Math.hypot(own[i - 1][1] + (own[i][1] - own[i - 1][1]) * k - x, own[i - 1][2] + (own[i][2] - own[i - 1][2]) * k - z));
}
errors.sort((a, b) => a - b);
const share = (q) => errors[Math.floor(errors.length * q)];
check(errors.length > 1000 && share(0.5) < 0.1 && share(0.95) < 0.5, `others are drawn where they were: off by ${(share(0.5) * 100).toFixed(1)} cm (median), ${(share(0.95) * 100).toFixed(1)} cm (95%), ${errors.length} comparisons`);
const hit = four.find((n) => r[n].slot === r.host.flashed?.slot);
check(hit && hit !== 'host' && r.host.aim.toLowerCase() === hit && r[hit].flashed.dazzled && r[hit].flashed.safe > 7 && r[hit].flashed.safe < 8.1 && four.filter((n) => n !== hit && r[n].flashed).every((n) => !r[n].flashed.dazzled), `host disrupted ${hit}: only that camera is disrupted, and safe for ${r[hit]?.flashed.safe.toFixed(1)} s`);
check(r.host.flashed.uses === 9 && r.host.aim_again === 'still safe' && r.host.second_flash === 'not ready yet', `it cost one camera use, and a second one is refused (${r.host.second_flash})`);
check(four.every((n) => !r[n].refused.length), `no honest photo refused ${four.flatMap((n) => r[n].refused)}`);
check(r.drop.offline_shots === 1, 'one photo was taken while the line was down');
check(same(three, 'ranking') && r.host.ranking.length === 4, `the same ranking everywhere: ${r.host.ranking.map((e) => `${e.name} ${e.total}`).join(', ')}`);
check(r.host.ranking.every((e) => e.sure), 'all devices counted the same points');
for (const n of three) {
	const e = r.host.ranking.find((q) => q.slot === r[n].slot);
	check(e.total === r[n].own_total && e.photos.every((p, i) => p === r[n].own_photos[i]), `${n}: ${e.total} points in the ranking, ${r[n].own_total} on their own screen`);
}
const gone = r.host.ranking.find((e) => e.slot === r.quit.slot);
check(gone.total > 0 && gone.photos.filter(Boolean).length > 0, `the one who closed the game keeps ${gone.total} points`);
check(three.every((n) => r[n].button[0] === 'See the ranking' && /^You (won|came)/.test(r[n].board_heading) && r[n].lobby_again), `ranking opens and leads back to the lobby: ${three.map((n) => r[n].board_heading).join(', ')}`);
check(r.wait.waiting && /next one/.test(r.wait.waiting_text), `too late: "${r.wait.waiting_text}"`);
const again = [...three, 'wait'].map((n) => r[n].second);
check(again.every((s) => s.seed === again[0].seed && s.photos === 0 && s.match === 2 && s.others === 3) && again[0].seed !== r.host.seed, 'a second match starts clean, with the one who waited');
console.log(`[net] ${failed} failed`);
process.exit(failed ? 1 : 0);
