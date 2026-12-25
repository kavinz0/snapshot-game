#!/bin/bash
# Repeatable stress run (about 20 s). Usage: tools/perf.sh [performance|balanced|quality] [WxH] [alone|bots]
# Runs on this computer's GPU: use it to compare builds, never as proof of Chromebook speed.
GD_LINES=4 exec "$(dirname "$0")/gd.sh" 55 --disable-vsync --resolution "${2:-1366x768}" --position 30,40 -- "perf=${1:-balanced}" $3
