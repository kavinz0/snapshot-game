#!/bin/bash
# Every test, about a minute on an idle computer: rules, movement, ten robot-played rounds, the bots
# of every tier, every control of the editor and the results, their layout at six sizes, scoring and attempts to cheat
# it, and with a window: the real shader's pixels and the whole 3:30 match.
# Six parts run at once, the long ones first; more would only wait for each other. JOBS=3 for a
# busy computer. A part that hangs is stopped after 200 seconds.
# Without a graphics card use: tools/test.sh headless
cd "$(dirname "$0")/.."
export out=$(mktemp -d -t snapshot-tests)
play="--headless --fixed-fps 60 res://tests/play_test.tscn --"
edit="--headless res://tests/edit_test.tscn --"
bots="--headless --fixed-fps 60 res://tests/bot_test.tscn --"
score="--headless res://tests/score_test.tscn --"
window=""
if [ "$1" != headless ]; then
	window="8-loop --fixed-fps 30 --disable-vsync --resolution 960x540 --position 20,40 res://tests/play_test.tscn -- loop
7-bots-points --fixed-fps 30 --disable-vsync --resolution 480x270 --position 20,620 res://tests/bot_test.tscn -- points casual 1 2
7-redraw --position 1020,60 --resolution 640x360 res://tests/redraw_test.tscn
7-shader --position 1020,560 res://tests/shader_test.tscn"
fi
xargs -P "${JOBS:-6}" -L 1 bash -c 'name=$1; shift; GD_LINES=200 tools/gd.sh 200 "$@" >"$out/$name" 2>&1 || echo "$name" >>"$out/failed"' part <<END
6-cheat-a $score attack 0 3
6-cheat-b $score attack 1 3
6-cheat-c $score attack 2 3
1-unit --headless res://tests/run_tests.tscn
2-possible-a $play possible 0 3
2-possible-b $play possible 1 3
2-possible-c $play possible 2 3
4-rounds $play rounds 4 7
4-rounds-b $play rounds 8 10
3-rounds $play rounds 1 3
3-bots-casual $bots rounds casual 1 6
3-bots-skilled $bots rounds skilled 4 9
3-bots-expert $bots rounds expert 5 10
5-controls $edit controls
6-layout-a $edit layout 0
6-layout-b $edit layout 1
6-online-a $edit online 0
6-online-b $edit online 1
$window
2-bots-senses $bots senses
6-menu --headless res://tests/menu_test.tscn
2-moves $play moves
2-power-ups $play extras
2-rivals $play rivals
6-rules $score rules
END
cat "$out"/[1-8]-* | grep -v 'leaked at exit\|cleanup (\|still in use\|clear (core'
if [ -f "$out/failed" ]; then echo "FAILED: $(tr '\n' ' ' <"$out/failed")"; exit 1; fi
echo "ALL PASSED"
