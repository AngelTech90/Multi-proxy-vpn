#!/usr/bin/env bash
# Needs `wgcf` (https://github.com/ViRb3/wgcf). One free WARP account per slot.
# Usage: ./make-warp.sh 12
set -euo pipefail
N=${1:-12}; OUT="$(pwd)/warp"; mkdir -p "$OUT"
for i in $(seq 1 "$N"); do
  [ -s "$OUT/wg$i.conf" ] && continue
  d=$(mktemp -d)
  ( cd "$d" && wgcf register --accept-tos >/dev/null && wgcf generate >/dev/null \
    && cp wgcf-profile.conf "$OUT/wg$i.conf" )
  rm -rf "$d"; chmod 600 "$OUT/wg$i.conf"; echo "wg$i ok"
  sleep 30    # Cloudflare throttles registrations
done
