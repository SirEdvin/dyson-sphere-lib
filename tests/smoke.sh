#!/usr/bin/env bash
# Headless smoke: loads the library with tests/fixture (two suns), flies one ship to both and checks the pools.
# Usage: tests/smoke.sh <fresh output directory>   (FACTORIO=<headless binary> to override the engine)
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/.." && pwd)
ENGINE=${FACTORIO:-$HOME/.local/share/factorio-engines/headless/bin/x64/factorio}
OUT=${1:?usage: smoke.sh <fresh output directory>}
[ ! -e "$OUT" ] || { echo "$OUT already exists" >&2; exit 2; }
mkdir -p "$OUT/mods" "$OUT/write"
OUT=$(cd "$OUT" && pwd)
ln -s "$ROOT/dyson-sphere-lib" "$OUT/mods/dyson-sphere-lib"
ln -s "$ROOT/tests/fixture" "$OUT/mods/dyson-sphere-lib-smoke"
cat > "$OUT/mods/mod-list.json" <<'EOF'
{"mods": [{"name": "base", "enabled": true}, {"name": "elevated-rails", "enabled": true},
          {"name": "quality", "enabled": true}, {"name": "space-age", "enabled": true},
          {"name": "dyson-sphere-lib", "enabled": true}, {"name": "dyson-sphere-lib-smoke", "enabled": true}]}
EOF
printf '[path]\nread-data=%s\nwrite-data=%s\n[other]\ncheck-updates=false\n' \
  "$(dirname "$(dirname "$(dirname "$ENGINE")")")/data" "$OUT/write" > "$OUT/config.ini"
run() { "$ENGINE" -c "$OUT/config.ini" --mod-directory "$OUT/mods" "$@"; }

run --version | head -1
run --create "$OUT/smoke.zip" > "$OUT/create.log" 2>&1 || { tail -30 "$OUT/create.log"; exit 1; }
run --benchmark "$OUT/smoke.zip" --benchmark-ticks 30000 > "$OUT/run.log" 2>&1 || true
grep -h 'DYSON_SMOKE_' "$OUT/run.log" "$OUT/write/factorio-current.log" | sed 's/^.*DYSON_SMOKE_/DYSON_SMOKE_/' | sort -u
grep -qh 'DYSON_SMOKE_OK' "$OUT/run.log" "$OUT/write/factorio-current.log" || { tail -30 "$OUT/run.log"; exit 1; }
