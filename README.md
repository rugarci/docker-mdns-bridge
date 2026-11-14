# docker-bitchat

[![Latest Github release](https://img.shields.io/github/release/rugarci/docker-bitchat.svg)](https://github.com/rugarci/docker-bitchat/releases/latest)
[![Image size](https://img.shields.io/docker/image-size/rugarci/bitchat/latest)](https://hub.docker.com/r/rugarci/bitchat)
[![Docker Pulls](https://img.shields.io/docker/pulls/rugarci/bitchat.svg)](https://hub.docker.com/r/rugarci/bitchat/)

Run Bitchat with Docker

Tested on Raspberry Pi 4 

## Docker compose

```   
# Example service. Also, in Pi-hole:
#   docker exec pihole pihole-FTL --config misc.dnsmasq_lines '["hostsdir=/etc/pihole/mdns.d"]'
services:
  mdns-bridge:
    image: rugarci/mdns-bridge:1.1.1
    container_name: mdns-bridge
    network_mode: none
    # if the host's journald is volatile or the user can't read it, "docker logs" comes out empty
    logging:
      driver: json-file
      options:
        max-size: "1m"
    environment:
      - NAMES=study.local 1GM.local=ingeteam.local
      - INTERVAL=60
    volumes:
      - /etc/localtime:/etc/localtime:ro
      - /run/avahi-daemon:/run/avahi-daemon
      - /mnt/disk1/pihole/mdns.d:/out
    restart: always

```


