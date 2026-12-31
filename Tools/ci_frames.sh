#!/usr/bin/env bash
# Tools/frame_store_shots.mjs, then its pictures as $FRAMED/<locale>/<device>/NN-<scene>.png for blaineam/ark (screenshots/ci).
set -euo pipefail
cd "$(dirname "$0")/.."
node Tools/frame_store_shots.mjs
for d in iphone-6.9 ipad-13; do
  find "screenshots/$d" -type d -name framed | while read -r f; do
    l="$(basename "$(dirname "$f")")"; [ "$l" = "$d" ] && l=en-US
    mkdir -p "$FRAMED/$l"; cp -R "$f" "$FRAMED/$l/$d"
  done
done
