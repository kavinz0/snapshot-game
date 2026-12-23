#!/bin/bash
# Runs Godot on this project with a hard time limit and stops at the first script error,
# so a typo can never leave a window idling. Usage: tools/gd.sh <seconds> <godot args...>
cd "$(dirname "$0")/.." || exit 1
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
limit=$1; shift
log=$(mktemp -t snapshot-godot)
"$GODOT" --path . "$@" >"$log" 2>&1 &
pid=$!
start=$SECONDS; status=0
while kill -0 $pid 2>/dev/null; do
	if grep -qE 'SCRIPT ERROR|Parse Error|SHADER ERROR' "$log"; then sleep 0.5; kill $pid 2>/dev/null; status=1; break; fi
	if ((SECONDS - start >= limit)); then kill $pid 2>/dev/null; echo "[gd] stopped after ${limit}s"; status=124; break; fi
	sleep 0.2
done
wait $pid 2>/dev/null; code=$?
[ $status -eq 0 ] && status=$code
grep -vE '^$|^Godot Engine|^OpenGL API|\[[0-9; ]+%|DONE|\[0m$' "$log" | head -"${GD_LINES:-60}"
rm -f "$log"
exit $status
