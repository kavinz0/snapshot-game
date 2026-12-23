// Stands in for the database when the game is tested on this computer. Answers the way Supabase does
// and forgets everything at the end: node tools/stand_in_database.mjs <port>, or start(0) in a test.
import { createServer } from 'node:http';

export async function start(port) {
	const rows = [], calls = [];
	const server = createServer(async (req, res) => {
		let body = '';
		for await (const c of req) body += c;
		calls.push([req.method, req.headers.apikey]);
		if (req.method === 'POST') {
			const e = JSON.parse(body);
			if (rows.some((q) => q.match === e.match && (q.seat === e.seat || q.owner === e.owner))) return res.writeHead(409).end();
			rows.push(e);
			return res.writeHead(201).end();
		}
		const owner = new URL(req.url, 'http://x').searchParams.get('owner').slice(3), mine = rows.filter((e) => e.owner === owner);
		for (const e of mine) e.gone = true;
		res.writeHead(200, { 'Content-Range': `*/${mine.length}` }).end();
	});
	await new Promise((ok) => server.listen(port, '127.0.0.1', ok));
	return { rows, calls, url: `http://127.0.0.1:${server.address().port}`, close: () => server.close() };
}

if (process.argv[1] === import.meta.filename) await start(Number(process.argv[2]));
