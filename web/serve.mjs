// The website and the match server on this computer, for testing: node web/serve.mjs [port] [folder]
// Sends the same headers as vercel.json.
import { createServer } from 'node:http';
import { createReadStream, readFileSync, statSync } from 'node:fs';
import { extname, join, normalize } from 'node:path';
import { answer, attach } from './match/hub.mjs';

const port = Number(process.argv[2] ?? 8061);
const root = process.argv[3] ?? new URL('../build/site', import.meta.url).pathname;
const { headers } = JSON.parse(readFileSync(new URL('vercel.json', import.meta.url)));
const types = { '.html': 'text/html', '.js': 'text/javascript', '.png': 'image/png', '.wasm': 'application/wasm' };

const server = createServer((req, res) => {
	const path = normalize(new URL(req.url, 'http://x').pathname);
	if (path === '/api/play') return answer(req, res);
	const file = join(root, path === '/' ? 'index.html' : path);
	let size;
	try { size = statSync(file).size; } catch { res.writeHead(404).end(); return; }
	res.setHeader('Content-Type', types[extname(file)] ?? 'application/octet-stream');
	res.setHeader('Content-Length', size);
	for (const rule of headers) if (new RegExp(`^${rule.source}$`).test(path)) for (const h of rule.headers) res.setHeader(h.key, h.value);
	createReadStream(file).pipe(res);
});
attach(server);
server.listen(port, '127.0.0.1', () => console.log(`http://127.0.0.1:${port}`));
