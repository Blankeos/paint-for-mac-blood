#!/bin/bash
# scripts/measure.sh [RUNS] [OLD_APP OLD_PAGES]
# Times this app and, given the old one ("Paint for Mac.app" and its built dist/client folder), the old one in turn with it.
# Prints the median of the runs. What each number means: docs/performance.md. Raw output stays in build/measure.
set -euo pipefail
cd "$(dirname "$0")/.."
runs=${1:-5} old=${2:-} pages=${3:-} port=${PORT:-8941}
app="$PWD/dist/Paint for Mac Blood.app" out=build/measure
[ -d "$app" ] || scripts/bundle.sh
mkdir -p "$out"; rm -f "$out"/*.txt
swiftc -O scripts/measure/apps.swift -o "$out/apps" & swiftc -O scripts/measure/page.swift -o "$out/page"; wait
home=$(mktemp -d); server=
trap 'if [ -n "$server" ]; then kill "$server"; wait "$server" || true; fi 2>/dev/null; rm -r "$home"' EXIT
if [ -n "$pages" ]; then python3 -I scripts/measure/serve.py "$pages" "$port" & server=$!; sleep 1; fi
url="http://127.0.0.1:$port/"
# An app may not read the Desktop unasked, which is where this folder may be.
cp scripts/measure/layers.txt "$home/"
{ echo "// for memory: only the big picture"; echo "window.only = 'layers';"; cat scripts/measure/old.js; } >"$out/layers.js"

both=("$app"); [ -z "$old" ] || both=("$old" "$app")
"$out/apps" start "$runs" "${both[@]}" | tee "$out/start.txt"
for i in $(seq "$runs"); do
  echo "run $i, load$(uptime | sed 's/.*averages*://')"
  if [ -n "$old" ]; then "$out/apps" memory 5 "$old" >>"$out/idle-old.txt"; fi
  "$out/apps" memory 5 "$app" --home "$home" >>"$out/idle-new.txt"
  if [ -n "$pages" ]; then
    KEEP=3 "$out/page" "$url" "$out/layers.js" | grep '^memory' >>"$out/layers-old.txt"
    "$out/page" "$url" scripts/measure/old.js >>"$out/work-old.txt"
  fi
  "$out/apps" memory 9 "$app" --home "$home" --press "$home/layers.txt" >>"$out/layers-new.txt"
  build/paint --watch "$out/pictures" --home "$home" --press scripts/measure/new.txt >>"$out/work-new.txt"
done
du -sk "${both[@]}"
for x in "${both[@]}"; do ditto -c -k --keepParent "$x" "$home/x.zip"; echo "zipped $(stat -f %z "$home/x.zip") bytes: $x"; done
python3 -I scripts/measure/medians.py "$out"
