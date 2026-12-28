#!/bin/sh
# Owns the network namespace: brings up one WARP WireGuard tunnel (wg0).
set -eu
cp /cfg/wg.conf /tmp/wg0.conf
# IPv4 only, no DNS rewriting inside the container
sed -i -e '/^DNS/d' -e '/^AllowedIPs/c\AllowedIPs = 0.0.0.0/0' -e '/^Address/s/,.*//' /tmp/wg0.conf
wg-quick up /tmp/wg0.conf
ping -c1 -W3 1.1.1.1 >/dev/null 2>&1 || true   # trigger first handshake
trap 'wg-quick down /tmp/wg0.conf; exit 0' TERM INT
sleep infinity & wait
