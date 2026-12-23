// Draws the photos of data/redraw.json natively and in browsers with different graphics systems, and
// compares the pictures pixel by pixel. Needs the packed website (tools/export_web.sh, pack_web.mjs).
//   node tools/redraw_test.mjs [folder for the pictures]
// CHROME: path of a Chromium. "swiftshader" draws on the processor, with none of this computer's
// graphics chip involved: the closest to a foreign device that one computer can offer.
import { spawn } from 'node:child_process';
import { existsSync, mkdirSync, mkdtempSync, readFileSync, readdirSync, writeFileSync } from 'node:fs';
import { homedir, tmpdir } from 'node:os';
import { join } from 'node:path';
import { inflateSync } from 'node:zlib';

const root = new URL('..', import.meta.url).pathname, out = process.argv[2] ?? mkdtempSync(join(tmpdir(), 'snapshot-redraw-'));
const cache = join(homedir(), 'Library/Caches/ms-playwright');
const shell = existsSync(cache) && readdirSync(cache).filter((d) => d.startsWith('chromium_headless_shell')).map((d) => join(cache, d, 'chrome-headless-shell-mac-arm64/chrome-headless-shell')).find(existsSync);
const chrome = process.env.CHROME ?? (shell || '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome');
const sleep = (ms) => new Promise((ok) => setTimeout(ok, ms));

function pixels(png) { // 8 bit RGB or RGBA, as the game writes them
	let at = 8, w = 0, h = 0, c = 3;
	const parts = [];
	while (at < png.length) {
		const size = png.readUInt32BE(at), kind = png.toString('latin1', at + 4, at + 8), data = png.subarray(at + 8, at + 8 + size);
		if (kind === 'IHDR') { w = data.readUInt32BE(0); h = data.readUInt32BE(4); c = data[9] === 6 ? 4 : 3; }
		if (kind === 'IDAT') parts.push(data);
		at += size + 12;
	}
	const raw = inflateSync(Buffer.concat(parts)), row = w * c, p = Buffer.alloc(row * h);
	for (let y = 0; y < h; y++) {
		const filter = raw[y * (row + 1)];
		for (let x = 0; x < row; x++) {
			const a = x >= c ? p[y * row + x - c] : 0, b = y ? p[(y - 1) * row + x] : 0, d = x >= c && y ? p[(y - 1) * row + x - c] : 0;
			const e = a + b - d, pa = Math.abs(e - a), pb = Math.abs(e - b), pd = Math.abs(e - d);
			p[y * row + x] = raw[y * (row + 1) + 1 + x] + [0, a, b, (a + b) >> 1, pa <= pb && pa <= pd ? a : pb <= pd ? b : d][filter];
		}
	}
	return { w, h, c, p };
}

function compare(a, b) { // average difference, and the share of pixels that differ visibly (over 10 of 255)
	let sum = 0, seen = 0;
	const n = a.w * a.h;
	for (let i = 0; i < n; i++) {
		const d = [0, 1, 2].reduce((s, k) => s + Math.abs(a.p[i * a.c + k] - b.p[i * b.c + k]), 0) / 3;
		sum += d;
		if (d > 10) seen++;
	}
	return { average: sum / n, visible: (100 * seen) / n };
}

async function inBrowser(name, angle, port, debug) {
	const folder = join(out, name);
	mkdirSync(folder, { recursive: true });
	const p = spawn(chrome, ['--headless', `--remote-debugging-port=${debug}`, `--user-data-dir=${mkdtempSync(join(tmpdir(), 'snapshot-chrome-'))}`, `--use-angle=${angle}`, '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist', '--mute-audio', '--window-size=640,360', '--no-first-run', `http://127.0.0.1:${port}/?redraw`], { stdio: 'ignore' });
	try {
		let page;
		for (let i = 0; i < 60 && !page; i++) { await sleep(250); page = await fetch(`http://127.0.0.1:${debug}/json`).then((r) => r.json()).then((l) => l.find((t) => t.type === 'page')).catch(() => null); }
		const w = new WebSocket(page.webSocketDebuggerUrl);
		await new Promise((ok) => { w.onopen = ok; });
		let id = 0;
		const waiting = new Map(), log = [];
		w.onmessage = (e) => { const m = JSON.parse(e.data); waiting.get(m.id)?.(m.result?.result?.value); if (m.method === 'Runtime.consoleAPICalled') log.push(m.params.args.map((a) => a.value).join(' ')); };
		const ask = (expression) => new Promise((ok) => { waiting.set(++id, ok); w.send(JSON.stringify({ id, method: 'Runtime.evaluate', params: { expression, returnByValue: true } })); });
		w.send(JSON.stringify({ id: ++id, method: 'Runtime.enable' }));
		const until = Date.now() + 170000;
		let report;
		while (!(report = await ask('window.redrawReport')) && Date.now() < until) await sleep(500);
		if (!report) return console.log(`${name}: no answer\n${log.slice(-8).join('\n')}`);
		// What really draws. Chrome quietly falls back to another system when it cannot use the wanted one.
		report.device = await ask("(() => { const g = document.createElement('canvas').getContext('webgl2'); return g.getParameter(g.getExtension('WEBGL_debug_renderer_info').UNMASKED_RENDERER_WEBGL); })()");
		for (const f of report.photos) f.picture = Buffer.from(await ask(`window.redrawPictures[${JSON.stringify(f.name)}]`), 'base64');
		for (const f of report.photos) writeFileSync(join(folder, f.name.replace(', ', '-').replaceAll(' ', '-') + '.png'), f.picture);
		w.close();
		return report;
	} finally { p.kill(); }
}

const port = 8094;
const server = spawn('node', [join(root, 'web/serve.mjs'), port], { stdio: ['ignore', 'pipe', 'inherit'] });
await new Promise((ok) => server.stdout.once('data', ok));
const native = join(out, 'native');
const first = new Promise((ok) => spawn(join(root, 'tools/gd.sh'), ['60', '--position', '1020,560', '--resolution', '640x360', '--', `redraw=${native}`], { stdio: 'ignore' }).on('close', ok));
const systems = [['chrome-graphics-chip', 'metal'], ['chrome-processor', 'swiftshader']];
const reports = await Promise.all(systems.map(([name, angle], i) => inBrowser(name, angle, port, 9330 + i)));
await first;
server.kill();
let failed = 0;
reports.forEach((r, i) => {
	if (!r) return failed++;
	console.log(`\n${systems[i][0]}: ${r.device}`);
	if ((systems[i][1] === 'swiftshader') !== /SwiftShader/.test(r.device)) { console.log('FAIL not the graphics system that was asked for'); failed++; }
	for (const f of r.photos) {
		const d = compare(pixels(readFileSync(join(native, f.name.replace(', ', '-').replaceAll(' ', '-') + '.png'))), pixels(f.picture));
		if (!f.ok) failed++;
		console.log(`${f.ok ? 'ok  ' : 'FAIL'} ${f.name.padEnd(18)} average ${d.average.toFixed(2)}, worst part ${f.part.toFixed(1)}, visibly different pixels ${d.visible.toFixed(2)}%, points ${f.points} and ${f.first_points}, ${Math.round(f.ms)} ms`);
	}
});
console.log(`[redraw] ${failed} failed, pictures in ${out}`);
process.exit(failed ? 1 : 0);
