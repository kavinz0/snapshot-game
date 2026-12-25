// A whole ranked match between real copies of the game, on this computer: from the queue to the new
// ranks. One player loses the line for a while, one leaves in the middle.
//   node tools/ranked_net_test.mjs [speed]     4: about a minute
import { spawn } from 'node:child_process';
import { createHash } from 'node:crypto';
import { existsSync, mkdtempSync, readFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { start } from './stand_in_database.mjs';

const speed = Number(process.argv[2] ?? 4), port = Number(process.env.PORT ?? 8180 + speed);
const root = new URL('..', import.meta.url).pathname, dir = mkdtempSync(join(tmpdir(), 'snapshot-ranked-'));
const db = await start(0);
const server = spawn('node', [join(root, 'web/serve.mjs'), port, dir], { env: { ...process.env, SNAPSHOT_SPEED: speed, SUPABASE_URL: db.url, SUPABASE_SECRET_KEY: 'test' }, stdio: ['ignore', 'pipe', 'inherit'] });
await new Promise((ok) => server.stdout.once('data', ok));
let failed = 0;
const check = (ok, what) => { console.log(ok ? 'ok  ' : 'FAIL', what); if (!ok) failed++; };

const roles = ['ana', 'ben', 'drop', 'leave'];
await Promise.all(roles.map((role) => new Promise((ok) => {
	const p = spawn(join(root, 'tools/gd.sh'), [String(Math.ceil(300 / speed + 45)), '--headless', 'res://tests/ranked_net_test.tscn', '--', role, join(dir, role + '.json'), dir, `--server=ws://127.0.0.1:${port}/api/play`, `--speed=${speed}`], { cwd: root });
	let text = '';
	p.stdout.on('data', (d) => { text += d; });
	p.stderr.on('data', (d) => { text += d; });
	p.on('close', () => { if (/ERROR/.test(text.replace(/.*(leaked|still in use).*/g, ''))) console.log(`--- ${role}\n${text}`); ok(); });
})));
server.kill();
db.close();

if (process.env.KEEP) console.log(dir);
const r = Object.fromEntries(roles.map((n) => [n, existsSync(join(dir, n + '.json')) ? JSON.parse(readFileSync(join(dir, n + '.json'))) : null]));
for (const n of roles) check(r[n] && !r[n].stuck, `${n} got to the end${r[n]?.stuck ? ': stuck at ' + r[n].stuck : ''}`);
if (failed) process.exit(1);
const three = ['ana', 'ben', 'drop'], id = (n) => createHash('sha256').update(r[n].code).digest('hex');
check(roles.every((n) => r[n].before.join() === 'Unranked,Placement matches: 0/5'), `before: ${r.ana.before.join(', ')}`);
check(roles.every((n) => r[n].seed === r.ana.seed && r[n].mode === r.ana.mode && !r[n].bots), `four players in one match without bots, timed for ${r.ana.mode}`);
check(roles.every((n) => r[n].room.join() === 'Ranked match,Unranked'), `the room: ${r.ana.room.join(', ')}`);
check(new Set(three.map((n) => JSON.stringify(r[n].ranking))).size === 1 && r.ana.rated && r.ana.ranking.length === 4, `the same ranking everywhere: ${r.ana.ranking.map((e) => `${e.name} ${e.total}`).join(', ')}`);
check(r.drop.offline_shots === 1, 'one photo was taken while the line was down');
check(r.ana.ranking.at(-1).slot === r.leave.slot && r.ana.ranking.at(-1).gone, 'whoever left is last');
check(/last/.test(r.leave.warned), `and was told before: "${r.leave.warned}"`);
check(/still running/.test(r.leave.queue[0]), `no second match meanwhile: "${r.leave.queue[0]}"`);
check(!/still running/.test(r.leave.queue.at(-1)), `but afterwards: "${r.leave.queue.at(-1)}"`);
check(r.leave.profile.player.games === 1 && r.leave.profile.matches[0].place === 4, 'the match counts for them');
for (const n of three) {
	const mine = r.ana.ranking.find((e) => e.slot === r[n].slot);
	check(r[n].news.placement === 1 && r[n].news.place === mine.place && r[n].news.total === mine.total && r[n].says.join() === 'true,Placement match 1 of 5,Find another match', `${n} hears it: ${r[n].says[1]}, place ${r[n].news.place}`);
	check(r[n].profile.player.games === 1 && r[n].profile.matches.length === 1 && r[n].again, `${n}: in the profile, and looking for the next match`);
}
check(!/mmr|recent/.test(JSON.stringify(r)), 'no device ever heard a hidden rating');
check(r.ana.deleted[1] === '' && /deleted/.test(r.ana.deleted[0]) && !db.ranks.players.has(id('ana')) && db.ranks.players.has(id('ben')), `one has everything deleted: "${r.ana.deleted[0]}"`);
check(db.ranks.matches.size === 1 && !db.ranks.queue.some((q) => q.room), 'one match saved, nobody stuck in it');
const saved = JSON.stringify([[...db.ranks.players], db.ranks.results, [...db.ranks.matches]]);
check(!/"(Ana|Ben|Drop|Leave)"/.test(saved) && !roles.some((n) => saved.includes(r[n].code)), 'no name and no code in the database');
console.log(`[ranked] ${failed} failed`);
process.exit(failed ? 1 : 0);
