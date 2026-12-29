# docker-mdns-bridge

[![Latest Github release](https://img.shields.io/github/release/rugarci/docker-mdns-bridge.svg)](https://github.com/rugarci/docker-mdns-bridge/releases/latest)
[![Image size](https://img.shields.io/docker/image-size/rugarci/mdns-bridge/latest)](https://hub.docker.com/r/rugarci/mdns-bridge)
[![Docker Pulls](https://img.shields.io/docker/pulls/rugarci/mdns-bridge.svg)](https://hub.docker.com/r/rugarci/mdns-bridge)

mDNS and MAC-to-hosts bridge for Pi-hole.

Built on Alpine and using `socat`.
Publishes to a Pi-hole `hostsdir` (`/out/mdns.hosts`) host names resolved via Avahi mDNS socket or from the host ARP table (`/proc/net/arp`).

Tested on Raspberry Pi.

## Environment variables

- `NAMES` (required): space-separated list of entries:
  - `name.local` — mDNS name, published as is
  - `mdns-name.local=alias` — mDNS name, published under the alias
  - `aa:bb:cc:dd:ee:ff=alias` — MAC address resolved from `/proc/net/arp` (requires `network_mode: host`)
- `INTERVAL` (default `60`): polling interval in seconds
- `SCAN_NET` (optional): `/24` network to sweep when a MAC is not in the ARP table (default: default route `/24`)

## Usage

```bash
docker run -d \
  --name mdns-bridge \
  --network host \
  -e NAMES="study.local device.local=alias.local aa:bb:cc:dd:ee:ff=printer.lan" \
  -e INTERVAL=60 \
  -v /run/avahi-daemon/socket:/run/avahi-daemon/socket \
  -v /path/to/pihole/hostsdir:/out \
  rugarci/mdns-bridge
```
