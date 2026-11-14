# mdns-bridge: publishes to Pi-hole (dnsmasq hostsdir) the IPs of .local names resolved via mDNS.
# Uses the host's avahi-daemon through its socket (avahi's simple protocol, the same one nss-mdns
# uses), because musl (Alpine) has no NSS. Needs no network: network_mode none.
#
# Variables:
#   NAMES     .local names to resolve, space separated (required).
#             "mdns-name.local=alias" publishes the IP of mdns-name.local under the name alias
#   INTERVAL  seconds between resolutions (default 60)
#
# Mounts:
#   /run/avahi-daemon  directory holding the host's avahi socket (the directory, not the socket,
#                      so it survives avahi restarts)
#   /out               directory Pi-hole reads with hostsdir (generates /out/mdns.hosts)
FROM alpine:3.24.2

RUN apk add --no-cache socat

COPY run.sh /run.sh
RUN chmod +x /run.sh

ENV INTERVAL=60
VOLUME ["/out"]

ENTRYPOINT ["/run.sh"]
