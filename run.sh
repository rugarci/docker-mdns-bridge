#!/bin/sh
# Publishes to Pi-hole (hostsdir) host names for devices found by mDNS name or by MAC address.
# Each NAMES entry is one of:
#   name.local               mDNS name, published as is
#   mdns-name.local=alias    mDNS name, published under the alias
#   aa:bb:cc:dd:ee:ff=alias  MAC address, its IP is taken from the host ARP table (/proc/net/arp)
# mDNS: talks directly to the avahi socket (the same thing nss-mdns does), because musl has no NSS.
# MAC: needs network_mode host. When a MAC is not in the ARP table, a UDP packet is sent to every
# address of SCAN_NET (default: the /24 of the default route) so that the kernel ARPs them all.
SOCK=/run/avahi-daemon/socket
OUT=/out/mdns.hosts
TMP=/out/.mdns.hosts.tmp          # dnsmasq ignores files starting with "."
ARP=/proc/net/arp

log() { echo "$(date '+%F %T') $*"; }

if [ -z "$NAMES" ]; then
  log "ERROR: NAMES not set (e.g. NAMES=\"study.local device.local=alias.local aa:bb:cc:dd:ee:ff=printer.lan\")" >&2
  exit 1
fi

is_mac() { echo "$1" | grep -Eiq '^([0-9a-f]{2}:){5}[0-9a-f]{2}$'; }

# MAC entries need an alias (a MAC is not a host name)
for entry in $NAMES; do
  if is_mac "${entry%%=*}" && [ "$entry" = "${entry%%=*}" ]; then
    log "ERROR: MAC entry \"$entry\" needs an alias: $entry=name" >&2
    exit 1
  fi
done

# Network to sweep: SCAN_NET (a.b.c.0/24) or the /24 of the default route interface
scan_prefix() {
  net="$SCAN_NET"
  if [ -z "$net" ]; then
    dev=$(ip -4 route show default 2>/dev/null | awk '{for (i = 1; i < NF; i++) if ($i == "dev") { print $(i + 1); exit }}')
    [ -n "$dev" ] && net=$(ip -4 -o addr show dev "$dev" 2>/dev/null | awk '{print $4; exit}')
  fi
  case "$net" in
    */24) echo "${net%/*}" | cut -d. -f1-3 ;;
    "") ;;
    *) log "WARNING: only /24 networks can be swept (got $net); set SCAN_NET=a.b.c.0/24" >&2 ;;
  esac
}

# PID 1 ignores SIGTERM by default: without a trap, podman stop waits for SIGKILL
trap 'log "stopping"; rm -f "$TMP"; exit 0' TERM INT

# shut-none: without it, socat closes the write side after the echo and avahi hangs up without answering
resolve_mdns() {
  echo "RESOLVE-HOSTNAME-IPV4 $1" | socat -t6 - "UNIX-CONNECT:$SOCK,shut-none" 2>/dev/null \
    | awk '$1=="+"{print $NF; exit}'
}

# Complete (flags 0x2) ARP entry for a MAC. Link-local addresses (169.254.x.x) are skipped: a device
# that boots before getting a DHCP lease can keep a stale link-local entry next to its real one.
resolve_mac() {
  awk -v m="$(echo "$1" | tr 'A-F' 'a-f')" \
    'NR > 1 && tolower($4) == m && $3 == "0x2" && $1 !~ /^169\.254\./ {print $1; exit}' "$ARP" 2>/dev/null
}

# Make the kernel ARP every address of the /24: any outgoing packet triggers an ARP request
sweep() {
  p=$(scan_prefix)
  [ -n "$p" ] || return
  i=1
  while [ $i -le 254 ]; do
    printf x | socat -u - "UDP-SENDTO:$p.$i:9" 2>/dev/null &
    i=$((i + 1))
  done
  wait
  sleep 3
}

has_mac=0
for entry in $NAMES; do is_mac "${entry%%=*}" && has_mac=1; done
if [ "$has_mac" = 1 ] && [ ! -r "$ARP" ]; then
  log "WARNING: $ARP not readable, MAC entries will not resolve" >&2
fi

log "starting: NAMES=\"$NAMES\" INTERVAL=${INTERVAL:-60}s output=$OUT"
[ "$has_mac" = 1 ] && log "MAC entries: sweeping $(scan_prefix).0/24 when a MAC is not in the ARP table"
[ -f "$OUT" ] && { log "current entries:"; sed 's/^/    /' "$OUT"; }

# Only state changes are logged, so the log doesn't grow on every loop
failing=" "
sock_ok=1
while true; do
  if [ -S "$SOCK" ]; then
    [ "$sock_ok" = 0 ] && log "avahi socket available again"
    sock_ok=1
  else
    [ "$sock_ok" = 1 ] && log "WARNING: avahi socket not available at $SOCK (is avahi-daemon stopped on the host?)" >&2
    sock_ok=0
  fi
  # One sweep per loop, only if some MAC is missing from the ARP table
  if [ "$has_mac" = 1 ]; then
    for entry in $NAMES; do
      src=${entry%%=*}
      if is_mac "$src" && [ -z "$(resolve_mac "$src")" ]; then
        sweep
        break
      fi
    done
  fi
  : > "$TMP"
  for entry in $NAMES; do
    src=${entry%%=*}
    alias=${entry#*=}
    if is_mac "$src"; then
      ip=$(resolve_mac "$src")
      how="ARP"
    else
      ip=$(resolve_mdns "$src")
      how="mDNS"
    fi
    if [ -n "$ip" ]; then
      case "$failing" in *" $src "*)
        log "$src answers via $how again ($ip)"
        failing=$(echo "$failing" | sed "s| $src | |") ;;
      esac
    else
      # if it doesn't answer right now, keep the last known IP
      ip=$(awk -v n="$alias" '$2==n{print $1}' "$OUT" 2>/dev/null)
      case "$failing" in *" $src "*) ;; *)
        if [ -n "$ip" ]; then
          log "WARNING: $src not answering via $how; keeping $alias -> $ip" >&2
        else
          log "WARNING: $src not answering via $how; $alias not published" >&2
        fi
        failing="$failing$src " ;;
      esac
    fi
    [ -n "$ip" ] && echo "$ip $alias" >> "$TMP"
  done
  chmod 644 "$TMP"
  if cmp -s "$TMP" "$OUT"; then
    rm -f "$TMP"
  else
    mv "$TMP" "$OUT"
    log "updated $OUT:"; sed 's/^/    /' "$OUT"
  fi
  sleep "${INTERVAL:-60}" &
  wait $!
done
