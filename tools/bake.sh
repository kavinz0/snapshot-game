#!/bin/bash
# Rebuilds every baked park file, in the order they depend on each other. About 12 seconds.
set -e
cd "$(dirname "$0")/.."
tools/gd.sh 60 --headless res://tools/bake/bake_park.tscn -- geometry
tools/gd.sh 60 --headless res://tools/bake/bake_park.tscn -- ways
for step in light reflection; do
	tools/gd.sh 50 --disable-vsync --resolution 320x180 --position 20,40 res://tools/bake/bake_park.tscn -- $step
done
