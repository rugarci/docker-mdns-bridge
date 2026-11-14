#!/bin/sh
# Publishes to Pi-hole (hostsdir) the IPs that the host's avahi resolves via mDNS.
# Talks directly to the avahi socket (the same thing nss-mdns does), because musl has no NSS.
# Each NAMES entry is "name.local" or "mdns-name.local=alias" (published under the alias).
SOCK=/run/avahi-daemon/socket
OUT=/out/mdns.hosts
TMP=/out/.mdns.hosts.tmp          # dnsmasq ignores files starting with "."

log() { echo "$(date '+%F %T') $*"; }

if [ -z "$NAMES" ]; then
  log "ERROR: NAMES not set (e.g. NAMES=\"study.local 1GM232169A83.local=ingeteam.local\")" >&2
  exit 1
fi

# PID 1 ignores SIGTERM by default: without a trap, podman stop waits for SIGKILL
trap 'log "stopping"; rm -f "$TMP"; exit 0' TERM INT

# shut-none: without it, socat closes the write side after the echo and avahi hangs up without answering
resolve() {
  echo "RESOLVE-HOSTNAME-IPV4 $1" | socat -t6 - "UNIX-CONNECT:$SOCK,shut-none" 2>/dev/null \
    | awk '$1=="+"{print $NF; exit}'
}

log "starting: NAMES=\"$NAMES\" INTERVAL=${INTERVAL:-60}s output=$OUT"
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
  : > "$TMP"
  for entry in $NAMES; do
    src=${entry%%=*}
    alias=${entry#*=}
    ip=$(resolve "$src")
    if [ -n "$ip" ]; then
      case "$failing" in *" $src "*)
        log "$src answers via mDNS again ($ip)"
        failing=$(echo "$failing" | sed "s| $src | |") ;;
      esac
    else
      # if mDNS doesn't answer right now, keep the last known IP
      ip=$(awk -v n="$alias" '$2==n{print $1}' "$OUT" 2>/dev/null)
      case "$failing" in *" $src "*) ;; *)
        if [ -n "$ip" ]; then
          log "WARNING: $src not answering via mDNS; keeping $alias -> $ip" >&2
        else
          log "WARNING: $src not answering via mDNS; $alias not published" >&2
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
