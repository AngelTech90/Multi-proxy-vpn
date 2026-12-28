#!/bin/sh
# Runs inside a warp container's netns: OpenVPN (Proton) over wg0, then SOCKS5.
set -eu
OVPN=/cfg/proton.ovpn
REMOTES=$(awk '$1=="remote"{print $2}' "$OVPN" | sort -u)

# Kill switch (this netns only; the host is never touched)
iptables -F OUTPUT
iptables -P OUTPUT DROP
iptables -A OUTPUT -o lo -j ACCEPT
iptables -A OUTPUT -o tun+ -j ACCEPT
iptables -A OUTPUT -o eth0 -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT
iptables -A OUTPUT -m mark --mark 0xca6c -j ACCEPT          # WireGuard's own packets
for r in $REMOTES; do
  iptables -A OUTPUT -o wg0 -d "$r" -j ACCEPT
  ip route replace "$r/32" dev wg0                          # Proton server reached THROUGH WARP
done

openvpn --config "$OVPN" --auth-user-pass /cfg/auth.txt --auth-nocache \
  --route-noexec --mssfix 1160 --connect-retry 5 --ping 10 --ping-restart 60 --verb 3 &
OVPN_PID=$!
trap 'kill $OVPN_PID 2>/dev/null; exit 0' TERM INT

i=0
until ip -4 addr show tun0 2>/dev/null | grep -q inet; do
  kill -0 $OVPN_PID 2>/dev/null || exit 1
  i=$((i+1)); [ $i -gt 60 ] && { kill $OVPN_PID; exit 1; }
  sleep 1
done
ip route replace 0.0.0.0/1 dev tun0
ip route replace 128.0.0.0/1 dev tun0

microsocks -i 0.0.0.0 -p 1080 &     # started only after the tunnel is up
wait $OVPN_PID                      # openvpn exits -> container restarts
