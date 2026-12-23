// The match server on Vercel. A connection lasts at most 300 s on the free plan, longer than one
// match; browsers reconnect by themselves and keep their place.
import { createServer } from 'node:http';
import { attach } from '../match/hub.mjs';

const server = createServer((req, res) => res.writeHead(426, { 'Content-Type': 'text/plain' }).end('This address only speaks WebSocket.'));
attach(server);

export default server;
