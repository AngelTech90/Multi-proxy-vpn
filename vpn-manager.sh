#!/usr/bin/env bash
# vpn-manager.sh — CLI + optional whiptail TUI for the WARP+Proton docker farm.
# Wraps: docker compose, gen-compose.sh, make-warp.sh.  Runs from this directory.
set -uo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; cd "$DIR"
FILE="$DIR/docker-compose.yml"

if [ -t 1 ]; then G=$'\e[32m'; R=$'\e[31m'; Y=$'\e[33m'; Z=$'\e[0m'; else G=; R=; Y=; Z=; fi
die()  { echo "${R}error:${Z} $*" >&2; exit 1; }
dc()   { docker compose -f "$FILE" "$@"; }
need() { command -v docker >/dev/null || die "docker not found"; [ -f "$FILE" ] || die "no docker-compose.yml — run: $0 setup"; }

project() { awk '/^name:/{print $2; exit}' "$FILE" 2>/dev/null || true; }
slots()   { grep -c '^  warp[0-9]\+:' "$FILE" 2>/dev/null || echo 0; }
base()    { grep -o '127\.0\.0\.1:[0-9]*' "$FILE" 2>/dev/null | head -1 | cut -d: -f2; }
# BASE is resolved once, with validation OUTSIDE any command substitution.
BASE=""
load_base() { local b; b=$(base)
              [ -n "$b" ] || die "no port mapping in docker-compose.yml — run: $0 setup"
              BASE="$b"; }
port_of() { local b="${BASE:-$(base)}"; [ -n "$b" ] || return 1; echo $(( b + $1 - 1 )); }

# set_slot: validates a slot number and sets global SLOT_N.
# Must NOT be called inside $(...) — die() would only kill that subshell.
SLOT_N=""
set_slot() {
  local raw="${1:-}" n="${1//[!0-9]/}" max; max=$(slots)
  [ -n "$raw" ] || die "missing slot argument (valid: 1-$max)"
  [ -n "$n" ] && [ "$n" -ge 1 ] && [ "$n" -le "$max" ] || die "bad slot '$raw' (valid: 1-$max)"
  SLOT_N="$n"
}

# PROJECT resolved once with validation OUTSIDE command substitution.
PROJECT=""
load_project() { local p; p=$(project)
                 [ -n "$p" ] || die "docker-compose.yml has no 'name:' — cannot resolve containers"
                 PROJECT="$p"; }
cid()     { local p="${PROJECT:-$(project)}"
            [ -n "$p" ] || return 1
            docker ps -q --filter "label=com.docker.compose.project=$p" \
                          --filter "label=com.docker.compose.service=$1" | head -1; }

declare -A ST
load_status() {
  ST=()
  while read -r name st; do ST[$name]="$st"; done < <(docker ps -a \
    --filter "label=com.docker.compose.project=$(project)" \
    --format '{{.Label "com.docker.compose.service"}} {{.Status}}')
}
state_of() {
  local s="${ST[$1]:-none}"
  case $s in
    *"(unhealthy)"*) echo unhealthy;; *"(healthy)"*) echo healthy;;
    *"health: starting"*) echo starting;; Up*) echo up;; none) echo none;; *) echo down;;
  esac
}
paint() { local c=$R; case $1 in healthy|up) c=$G;; starting) c=$Y;; esac; printf '%s%-10s%s' "$c" "$1" "$Z"; }

cmd_status() {
  need; load_base; load_project; load_status
  printf '%-5s %-6s %-10s %-10s %s\n' SLOT PORT WARP VPN SOCKS
  local i n p l; n=$(slots)
  for i in $(seq 1 "$n"); do
    p=$(port_of "$i")
    ss -tlnH "sport = :$p" 2>/dev/null | grep -q . && l="${G}listening${Z}" || l="${R}-${Z}"
    printf '%-5s %-6s %s %s %s\n' "$i" "$p" "$(paint "$(state_of warp$i)")" "$(paint "$(state_of vpn$i)")" "$l"
  done
}

cmd_ports() {
  need; load_base; local i p n; n=$(slots)
  for i in $(seq 1 "$n"); do
    p=$(port_of "$i")
    if ss -tlnH "sport = :$p" 2>/dev/null | grep -q .; then echo "${G}:$p listening${Z}  -> warp$i/vpn$i"
    else echo "${R}:$p closed${Z}     -> warp$i/vpn$i"; fi
  done
}

cmd_ips() {  # exit IP seen through each SOCKS port (parallel)
  need; load_base; local t i p n; t=$(mktemp -d); n=$(slots)
  for i in $(seq 1 "$n"); do
    p=$(port_of "$i")
    ( curl -sf -m 12 -x "socks5h://127.0.0.1:$p" https://ifconfig.me > "$t/$i" 2>/dev/null || echo "-" > "$t/$i" ) &
  done; wait
  for i in $(seq 1 "$n"); do printf 'slot %-3s :%-5s %s\n' "$i" "$(port_of "$i")" "$(cat "$t/$i")"; done
  rm -rf "$t"
}

cmd_net() {  # wg0 / tun0 / routes / kill switch inside a slot's netns
  need; load_project; local n id; set_slot "${1:-}"; n=$SLOT_N; id=$(cid "vpn$n")
  [ -n "$id" ] || die "vpn$n is not running"
  docker exec "$id" sh -c 'echo "-- wg0 (WARP)"; wg show wg0 2>&1 | head -8
    echo; echo "-- interfaces"; ip -br addr
    echo; echo "-- routes"; ip route
    echo; echo "-- kill switch"; iptables -S OUTPUT'
}

cmd_traffic() {  # per-slot tun0 throughput, sampled over N seconds
  need; load_base; load_project; local s=${1:-3} i id n; n=$(slots)
  declare -A a b
  rd() { docker exec "$1" sh -c 'cat /sys/class/net/tun0/statistics/rx_bytes /sys/class/net/tun0/statistics/tx_bytes' 2>/dev/null | tr '\n' ' '; }
  for i in $(seq 1 "$n"); do id=$(cid "vpn$i"); [ -n "$id" ] && a[$i]=$(rd "$id"); done
  sleep "$s"
  printf '%-5s %-6s %12s %12s\n' SLOT PORT 'RX KiB/s' 'TX KiB/s'
  for i in $(seq 1 "$n"); do
    id=$(cid "vpn$i")
    if [ -z "$id" ] || [ -z "${a[$i]:-}" ]; then printf '%-5s %-6s %12s %12s\n' "$i" "$(port_of "$i")" - -; continue; fi
    b[$i]=$(rd "$id"); read -r r0 t0 <<<"${a[$i]}"; read -r r1 t1 <<<"${b[$i]:-0 0}"
    printf '%-5s %-6s %12s %12s\n' "$i" "$(port_of "$i")" $(( (r1-r0)/1024/s )) $(( (t1-t0)/1024/s ))
  done
}

cmd_up()      { need; dc up -d "$@"; }
cmd_down()    { need; dc down; }
cmd_start()   { need; local n; set_slot "${1:-}"; n=$SLOT_N; dc up -d "warp$n" "vpn$n"; }
cmd_stop()    { need; local n; set_slot "${1:-}"; n=$SLOT_N; dc stop "vpn$n" "warp$n"; }
cmd_restart() { need; local n; set_slot "${1:-}"; n=$SLOT_N; dc restart "warp$n" && dc restart "vpn$n"; }
cmd_logs()    { need; local n; set_slot "${1:-}"; n=$SLOT_N; shift || true
                if [ "${1:-}" = "-f" ]; then dc logs --tail 50 -f "warp$n" "vpn$n"; else dc logs --tail 100 "warp$n" "vpn$n"; fi; }

cmd_setup() {
  command -v docker >/dev/null || die "docker not found"
  local n b i miss=0
  read -rp "Number of slots [12]: " n; n=${n:-12}
  read -rp "First SOCKS port [1080]: " b; b=${b:-1080}
  [[ $n =~ ^[0-9]+$ && $b =~ ^[0-9]+$ ]] || die "numbers only"
  if ls warp/wg*.conf >/dev/null 2>&1 && [ "$(ls warp/wg*.conf | wc -l)" -ge "$n" ]; then
    echo "WARP configs: found"
  else
    command -v wgcf >/dev/null || die "wgcf not installed (https://github.com/ViRb3/wgcf)"
    echo "Registering WARP accounts (30 s between each)…"
    bash make-warp.sh "$n" || die "make-warp.sh failed — WARP configs are incomplete, aborting before generating compose"
  fi
  for i in $(seq 1 "$n"); do
    [ -f "proton/slot$i.ovpn" ] && [ -f "proton/auth$i.txt" ] || { echo "${Y}missing${Z} proton/slot$i.ovpn or auth$i.txt"; miss=1; }
  done
  if [ -f docker-compose.yml ]; then
    read -rp "docker-compose.yml exists — overwrite? [y/N]: " ow
    case "${ow:-n}" in [yY]*) ;;
      *) dc build && echo "${G}Keeping existing docker-compose.yml.${Z}"; return 0;; esac
    cp docker-compose.yml "docker-compose.yml.bak.$(date +%Y%m%d-%H%M%S)"
  fi
  bash gen-compose.sh "$n" "$b" > docker-compose.yml.new || die "gen-compose.sh failed"
  mv docker-compose.yml.new docker-compose.yml
  echo "docker-compose.yml generated ($n slots, ports $b-$((b+n-1)))"
  [ $miss = 1 ] && echo "${Y}Add the missing Proton files before '$0 up'.${Z}"
  dc build && echo "${G}Ready.${Z} Next: $0 up"
}

cmd_tui() {
  command -v whiptail >/dev/null || die "whiptail not installed (apt install whiptail)"
  need; load_base
  show() { local t=$1; shift; local out; out="$( ( G=; R=; Y=; Z=; "$@" ) 2>&1 )"
           whiptail --title "$t" --scrolltext --msgbox "$out" 26 80; }
  slot_menu() {
    local n=$1 a
    while a=$(whiptail --title "Slot $n (:$(port_of "$n"))" --menu "Action" 18 60 8 \
          restart "Restart warp+vpn" start "Start" stop "Stop" net "wg0/tun0/routes" \
          logs "Last 100 log lines" ip "Exit IP" back "Back" 3>&1 1>&2 2>&3) && [ "$a" != back ]; do
      case $a in
        restart) show "Restart $n" cmd_restart "$n";; start) show "Start $n" cmd_start "$n";;
        stop) show "Stop $n" cmd_stop "$n";; net) show "Network $n" cmd_net "$n";;
        logs) show "Logs $n" cmd_logs "$n";;
        ip) show "Exit IP $n" curl -sf -m 12 -x "socks5h://127.0.0.1:$(port_of "$n")" https://ifconfig.me;;
      esac
    done
  }
  local c
  while c=$(whiptail --title "Proxy farm" --menu "Choose" 20 60 10 \
        status "Slot status" ports "SOCKS listeners" ips "Exit IP per slot" traffic "Throughput (3 s)" \
        slot "Manage a slot…" up "Start all" down "Stop all" quit "Quit" 3>&1 1>&2 2>&3) && [ "$c" != quit ]; do
    case $c in
      status) show Status cmd_status;; ports) show Ports cmd_ports;; ips) show "Exit IPs" cmd_ips;;
      traffic) show Traffic cmd_traffic 3;; up) show Up cmd_up;; down) show Down cmd_down;;
      slot) local items=() i; for i in $(seq 1 "$(slots)"); do items+=("$i" "warp$i/vpn$i :$(port_of "$i")"); done
            local s; s=$(whiptail --title "Slot" --menu "Pick" 22 50 12 "${items[@]}" 3>&1 1>&2 2>&3) && slot_menu "$s";;
    esac
  done
}

usage() { cat <<U
Usage: $0 <command> [args]
  setup              wizard: WARP configs (wgcf) + compose generation + build
  up [service…]      docker compose up -d        down      docker compose down
  status             per-slot warp/vpn health + SOCKS listener
  ports              SOCKS port listeners        ips       exit IP through each port
  net <slot>         wg0, tun0, routes, kill switch inside the slot's netns
  traffic [secs]     per-slot tun0 throughput (default 3 s sample)
  start|stop|restart <slot>     logs <slot> [-f]
  tui                whiptail menus
U
}

c=${1:-help}; shift || true
case $c in
  setup) cmd_setup;; up) cmd_up "$@";; down) cmd_down;; status|ps) cmd_status;;
  ports) cmd_ports;; ips) cmd_ips;; net) cmd_net "$@";; traffic) cmd_traffic "$@";;
  start) cmd_start "$@";; stop) cmd_stop "$@";; restart) cmd_restart "$@";;
  logs) cmd_logs "$@";; tui) cmd_tui;; help|-h|--help) usage;; *) usage; exit 1;;
esac
