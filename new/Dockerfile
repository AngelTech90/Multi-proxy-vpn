FROM alpine:3.20 AS build
RUN apk add --no-cache build-base git \
 && git clone --depth 1 https://github.com/rofl0r/microsocks /src \
 && make -C /src

FROM alpine:3.20
RUN apk add --no-cache openvpn wireguard-tools iptables iproute2 curl tini
COPY --from=build /src/microsocks /usr/local/bin/microsocks
COPY warp.sh proton.sh /usr/local/bin/
RUN chmod +x /usr/local/bin/warp.sh /usr/local/bin/proton.sh
ENTRYPOINT ["/sbin/tini","--"]
