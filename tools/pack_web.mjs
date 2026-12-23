// build/web -> build/site: the engine squeezed with Brotli and every large file under a name made
// from its contents, so browsers keep it for good and never mix two versions.
import { createHash } from 'node:crypto';
import { cpSync, existsSync, mkdirSync, readFileSync, rmSync, writeFileSync, readdirSync } from 'node:fs';
import { brotliCompressSync, brotliDecompressSync, constants as z } from 'node:zlib';

const from = 'build/web/', to = 'build/site/';
const read = (f) => readFileSync(from + f);
const hash = (...parts) => parts.reduce((h, p) => h.update(p), createHash('sha256')).digest('hex').slice(0, 12);

rmSync(to, { recursive: true, force: true });
const wasm = read('index.wasm'), js = read('index.js'), pck = read('index.pck');
const engine = `e/${hash(wasm, js)}/`, game = `p/${hash(pck)}.pck`;
mkdirSync(to + engine, { recursive: true });
mkdirSync(to + 'p');
// Squeezing takes a minute and the engine only changes with a new Godot version, so it is kept.
const kept = `build/engine-${hash(wasm)}.br`;
if (!existsSync(kept)) writeFileSync(kept, brotliCompressSync(wasm, { params: { [z.BROTLI_PARAM_QUALITY]: 11, [z.BROTLI_PARAM_LGWIN]: 24, [z.BROTLI_PARAM_SIZE_HINT]: wasm.length } }));
const small = readFileSync(kept);
if (!brotliDecompressSync(small).equals(wasm)) throw new Error('compression changed the engine');
writeFileSync(to + engine + 'index.wasm', small);
for (const f of readdirSync(from).filter((f) => /^index\..*js$/.test(f))) cpSync(from + f, to + engine + f);
writeFileSync(to + game, pck);
for (const f of ['index.icon.png', 'index.apple-touch-icon.png', 'index.png']) cpSync(from + f, to + f);

const swap = (s, a, b) => { if (!s.includes(a)) throw new Error('index.html changed: ' + a); return s.replace(a, b); };
let html = read('index.html').toString();
html = swap(html, 'src="index.js"', `src="${engine}index.js"`);
html = swap(html, '"executable":"index"', `"executable":"${engine}index","mainPack":"${game}"`);
html = swap(html, '"index.pck":', `"${game}":`);
html = swap(html, '"index.wasm":', `"${engine}index.wasm":`);
// Both big files start downloading with the page instead of one after the other.
html = swap(html, '</head>', `<link rel="preload" as="fetch" crossorigin href="${engine}index.wasm"><link rel="preload" as="fetch" crossorigin href="${game}">\n</head>`);
writeFileSync(to + 'index.html', html);
writeFileSync(to + 'vercel.json', '{"git": {"deploymentEnabled": false}}\n');
const mb = (n) => (n / 1048576).toFixed(1) + ' MB';
console.log(`first visit: ${mb(small.length + pck.length + js.length / 3.5)} (engine ${mb(small.length)}, game ${mb(pck.length)}), later visits: the page only`);
