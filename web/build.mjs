// Runs on Vercel. Puts the tested browser build into public/. The build itself is made by
// tools/publish_web.sh and kept on the web-build branch; site.json names the exact commit, so the
// site always serves the bytes that were tested, and going back is one line.
import { execFileSync } from 'node:child_process';
import { mkdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';

const { repo, commit } = JSON.parse(readFileSync(new URL('site.json', import.meta.url)));
const res = await fetch(`https://codeload.github.com/${repo}/tar.gz/${commit}`);
if (!res.ok) throw new Error(`could not fetch the build ${commit}: ${res.status}`);
rmSync('public', { recursive: true, force: true });
mkdirSync('public');
writeFileSync('site.tgz', Buffer.from(await res.arrayBuffer()));
execFileSync('tar', ['-xzf', 'site.tgz', '-C', 'public', '--strip-components=1', '--exclude=vercel.json']);
rmSync('site.tgz');
console.log('site', commit);
