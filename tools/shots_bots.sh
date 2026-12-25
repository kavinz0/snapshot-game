#!/bin/bash
# Real screenshots of a real quick match with bots: a local server and one window, at real speed,
# about three and a half minutes. Usage: tools/shots_bots.sh <out-dir>
cd "$(dirname "$0")/.."
case $1 in /*) out=$1 ;; *) out="$PWD/$1" ;; esac
mkdir -p "$out"
node web/serve.mjs 8093 "$out" >/dev/null & server=$!
sleep 0.5
LIMIT=300 AT=20,60 tools/shots.sh "$out" 1280x720 bots_lobby bots --server=ws://127.0.0.1:8093/api/play
kill $server
