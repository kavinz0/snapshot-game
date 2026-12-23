#!/bin/bash
# Every test, in parallel, about half a minute on an idle computer: rules, movement, ten bot-played
# rounds, every control of the editor and the results, their layout at six sizes, scoring and
# attempts to cheat it, and with a window: the real shader's pixels and the whole 3:30 match.
# Without a graphics card use: tools/test.sh headless
cd "$(dirname "$0")/.."
out=$(mktemp -d -t snapshot-tests)
play="res://tests/play_test.tscn"
edit="res://tests/edit_test.tscn"
score="res://tests/score_test.tscn"
run() { local name=$1; shift; GD_LINES=200 tools/gd.sh 110 "$@" >"$out/$name" 2>&1 || echo "$name" >>"$out/failed"; }
run 1-unit --headless res://tests/run_tests.tscn &
run 2-moves --headless --fixed-fps 60 $play -- moves &
run 2-power-ups --headless --fixed-fps 60 $play -- extras &
run 2-rivals --headless --fixed-fps 60 $play -- rivals &
run 2-possible --headless --fixed-fps 60 $play -- possible &
run 3-rounds --headless --fixed-fps 60 $play -- rounds 1 3 &
run 4-rounds --headless --fixed-fps 60 $play -- rounds 4 7 &
run 4-rounds-b --headless --fixed-fps 60 $play -- rounds 8 10 &
run 5-controls --headless $edit -- controls &
run 6-layout --headless $edit -- layout &
run 6-menu --headless res://tests/menu_test.tscn &
run 6-online --headless $edit -- online &
run 6-rules --headless $score -- rules &
run 6-cheat-a --headless $score -- attack 0 2 &
run 6-cheat-b --headless $score -- attack 1 2 &
if [ "$1" != headless ]; then
	run 7-shader --position 1020,560 res://tests/shader_test.tscn &
	run 7-redraw --position 1020,60 --resolution 640x360 res://tests/redraw_test.tscn &
	run 8-loop --fixed-fps 30 --disable-vsync --resolution 960x540 --position 20,40 $play -- loop &
fi
wait
cat "$out"/[1-8]-* | grep -v 'leaked at exit\|cleanup (\|still in use\|clear (core'
if [ -f "$out/failed" ]; then echo "FAILED: $(tr '\n' ' ' <"$out/failed")"; exit 1; fi
echo "ALL PASSED"
