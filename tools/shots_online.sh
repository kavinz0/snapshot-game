#!/bin/bash
# Real screenshots of a real match: a local server and five windows side by side, four of them
# played by the bot. Real speed, about four and a half minutes. Usage: tools/shots_online.sh <out-dir>
cd "$(dirname "$0")/.."
case $1 in /*) out=$1 ;; *) out="$PWD/$1" ;; esac
mkdir -p "$out"; rm -f "$out/code"
node tools/stand_in_database.mjs 8095 & database=$!
SUPABASE_URL=http://127.0.0.1:8095 SUPABASE_SECRET_KEY=test node web/serve.mjs 8094 "$out" >/dev/null & server=$!
at=("1340,60" "1340,480" "20,860" "700,860")
i=0
for role in guest hunter guest guest; do
	tools/gd.sh 330 --resolution 640x360 --position "${at[$i]}" res://tests/net_test.tscn -- $role "$out/$role$i.json" "$out" --server=ws://127.0.0.1:8094/api/play &
	i=$((i + 1)); sleep 0.4
done
LIMIT=330 AT=20,60 tools/shots.sh "$out" 1280x720 online --server=ws://127.0.0.1:8094/api/play
sleep 2
kill $server $database
wait
rm -f "$out/code" "$out"/*.json
