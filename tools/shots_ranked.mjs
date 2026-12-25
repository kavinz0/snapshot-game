// Real screenshots of a real ranked match: a local server, a stand-in database and four windows, three
// of them played by the bot. Real speed, about three minutes. The database starts with a rank for the
// photographed player (Gold II, 78 RR); everything after that is what the server works out.
//   node tools/shots_ranked.mjs <absolute out-dir>
import { spawn } from 'node:child_process';
import { createHash } from 'node:crypto';
import { existsSync, mkdirSync, rmSync } from 'node:fs';
import { join } from 'node:path';
import { seasonAt } from '../web/match/rating.mjs';
import { start } from './stand_in_database.mjs';

const root = new URL('..', import.meta.url).pathname, out = process.argv[2], port = 8096;
mkdirSync(out, { recursive: true });
const db = await start(0);
const season = seasonAt(Date.now()).number;
db.ranks.players.set(createHash('sha256').update('ab'.repeat(16)).digest('hex'), { mmr: 1589, games: 40, points: 778, peak: 812, season, season_games: 40, season_peak: 812, recent: [410, 395, 420, 402, 415] });
const server = spawn('node', [join(root, 'web/serve.mjs'), port, out], { env: { ...process.env, SUPABASE_URL: db.url, SUPABASE_SECRET_KEY: 'test' }, stdio: ['ignore', 'pipe', 'inherit'] });
await new Promise((ok) => server.stdout.once('data', ok));
const url = `--server=ws://127.0.0.1:${port}/api/play`;
const run = (file, args, env = {}) => new Promise((ok) => spawn(join(root, file), args, { cwd: root, env: { ...process.env, ...env }, stdio: ['ignore', 'inherit', 'inherit'] }).on('close', (code, signal) => { if (code || signal) console.log('[ended]', args.at(-2), code, signal); ok(); }));
await Promise.all([
	run('tools/shots.sh', [out, '1280x720', 'ranked', url], { LIMIT: '240', AT: '20,60' }),
	...[['ben', '1340,60'], ['mira', '1340,480'], ['jo', '20,860']].map(([name, at]) => run('tools/gd.sh', ['240', '--resolution', '640x360', '--position', at, 'res://tests/ranked_net_test.tscn', '--', name, join(out, name + '.json'), out, url])),
]);
server.kill();
db.close();
if (existsSync(join(out, 'ranked-result.png'))) for (const name of ['ben', 'mira', 'jo']) rmSync(join(out, name + '.json'), { force: true });
