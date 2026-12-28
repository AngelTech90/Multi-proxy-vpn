#!/usr/bin/env bash
# Usage: ./gen-compose.sh [N_SLOTS=12] [FIRST_PORT=1080] > docker-compose.yml
set -euo pipefail
N=${1:-12}; BASE=${2:-1080}
cat <<'YML'
name: proxyfarm
x-warp: &warp
  build: .
  image: slot:latest
  command: warp.sh
  restart: unless-stopped
  cap_add: [NET_ADMIN]
  sysctls:
    net.ipv4.conf.all.src_valid_mark: 1
  dns: [1.1.1.1]
  mem_limit: 16m
  healthcheck:
    test: ["CMD-SHELL", "wg show wg0 latest-handshakes | awk '{if($$2>0)f=1}END{exit !f}'"]
    interval: 20s
    start_period: 15s
x-proton: &proton
  image: slot:latest
  pull_policy: never
  command: proton.sh
  restart: unless-stopped
  cap_add: [NET_ADMIN]
  devices: [/dev/net/tun]
  mem_limit: 32m
  healthcheck:
    test: ["CMD-SHELL", "curl -sf -m 8 -x socks5h://127.0.0.1:1080 https://ifconfig.me >/dev/null"]
    interval: 60s
    start_period: 40s
services:
YML
for i in $(seq 1 "$N"); do
cat <<YML
  warp$i:
    <<: *warp
    ports: ["127.0.0.1:$((BASE+i-1)):1080"]
    volumes: ["./warp/wg$i.conf:/cfg/wg.conf:ro"]
  vpn$i:
    <<: *proton
    network_mode: service:warp$i
    depends_on:
      warp$i: {condition: service_healthy, restart: true}
    volumes:
      - ./proton/slot$i.ovpn:/cfg/proton.ovpn:ro
      - ./proton/auth$i.txt:/cfg/auth.txt:ro
YML
done
