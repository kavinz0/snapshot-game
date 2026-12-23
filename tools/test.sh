#!/bin/bash
# Every test: unit checks, movement checks and ten bot-played rounds, in parallel. Under a minute.
cd "$(dirname "$0")/.."
out=$(mktemp -d -t snapshot-tests)
play="res://tests/play_test.tscn"
run() { local name=$1; shift; GD_LINES=80 tools/gd.sh 58 --headless "$@" >"$out/$name" 2>&1 || echo "$name" >>"$out/failed"; }
run 1-unit res://tests/run_tests.tscn &
run 2-moves --fixed-fps 60 $play -- moves &
run 3-rounds --fixed-fps 60 $play -- rounds 1 5 &
run 4-rounds --fixed-fps 60 $play -- rounds 6 10 &
wait
cat "$out"/[1-4]-* | grep -v 'leaked at exit\|cleanup (\|still in use\|clear (core'
if [ -f "$out/failed" ]; then echo "FAILED: $(tr '\n' ' ' <"$out/failed")"; exit 1; fi
echo "ALL PASSED"
