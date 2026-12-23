// The match server on Vercel. A connection lasts at most 300 s on the free plan, longer than one
// match; browsers reconnect by themselves and keep their place.
import { createServer } from 'node:http';
import { answer, attach } from '../match/hub.mjs';

const server = createServer(answer);
attach(server);

export default server;
