#!/bin/bash
# Builds the browser version into build/web. Serve it over HTTP; it needs no special headers.
set -e
cd "$(dirname "$0")/.."
mkdir -p build/web && touch build/.gdignore
tools/gd.sh 110 --headless --export-release Web build/web/index.html
cd build/web && for f in index.wasm index.pck index.js; do printf '%-11s %6.1f MB, gzipped %5.1f MB\n' $f "$(echo "$(stat -f %z $f)/1048576" | bc -l)" "$(echo "$(gzip -c $f | wc -c)/1048576" | bc -l)"; done
