#!/bin/bash
# Puts the browser build that is in build/web on the web-build branch and points the site at it.
# Export and test first. Vercel then deploys whatever main says in web/site.json.
set -e
cd "$(dirname "$0")/.."
node tools/pack_web.mjs
export GIT_INDEX_FILE="$PWD/build/site.index"
rm -f "$GIT_INDEX_FILE"
(cd build/site && git --git-dir=../../.git --work-tree=. add -fA .)
tree=$(git write-tree)
unset GIT_INDEX_FILE
rm -f build/site.index
parent=$(git rev-parse -q --verify refs/heads/web-build || true)
commit=$(git commit-tree "$tree" ${parent:+-p "$parent"} -m "Browser build $(sed -n 's/^config\/version="\(.*\)"/\1/p' project.godot)")
git update-ref refs/heads/web-build "$commit"
printf '{"repo": "kavinz0/snapshot-game", "commit": "%s"}\n' "$commit" >web/site.json
git push -q origin web-build
echo "web-build is $commit"
