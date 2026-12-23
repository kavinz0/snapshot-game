#!/bin/bash
# Real screenshots from the running game. Usage: tools/shots.sh <out-dir> <WxH> <shot...>
out=$1; size=$2; shift 2
case $out in /*) ;; *) out="$PWD/$out" ;; esac
exec "$(dirname "$0")/gd.sh" "${LIMIT:-55}" --disable-vsync --resolution "$size" --position 30,40 res://scenes/dev/screenshot_driver.tscn -- "$out" "$@"
