#!/bin/bash
# Real screenshots from the running game. Usage: tools/shots.sh <out-dir> <WxH> <shot...>
# macOS stops drawing a window that is fully covered, so give parallel runs different AT=x,y.
out=$1; size=$2; shift 2
case $out in /*) ;; *) out="$PWD/$out" ;; esac
exec "$(dirname "$0")/gd.sh" "${LIMIT:-55}" --disable-vsync ${EXTRA:-} --resolution "$size" --position "${AT:-30,40}" res://scenes/dev/screenshot_driver.tscn -- "$out" "$@"
