#!/usr/bin/env bash
# start-tunnel.sh <LOCAL_PORT>
# Expose a loopback service on LOCAL_PORT through a free Pinggy tunnel.
# Auto-renews forever (free sessions last ~60 min); the CURRENT public
# endpoint is always written to ENDPOINT.txt in the state directory.
#
# State dir: ~/.muse-tunnels/<LOCAL_PORT>/  (ENDPOINT.txt, pinggy.log)
# Stop with: pkill -f "start-tunnel.sh <LOCAL_PORT>"
set -u
PORT="${1:?usage: start-tunnel.sh <LOCAL_PORT>}"
HERE="$(cd "$(dirname "$0")" && pwd)"
PROXY_CONNECT="${PROXY_CONNECT:-$HERE/proxy-connect.py}"
STATE="$HOME/.muse-tunnels/$PORT"
mkdir -p "$STATE"
LOG="$STATE/pinggy.log"
ENDPOINT_FILE="$STATE/ENDPOINT.txt"
# Also mirror the endpoint next to this script's caller for convenience.
ln -sf "$ENDPOINT_FILE" ./ENDPOINT.txt 2>/dev/null || true

if [ -z "${HTTPS_PROXY:-}" ]; then
  echo "ERROR: HTTPS_PROXY is not set - this environment has no egress proxy route." >&2
  exit 1
fi
if ! curl -s -o /dev/null --max-time 5 "http://127.0.0.1:$PORT/"; then
  echo "WARNING: local service on 127.0.0.1:$PORT did not answer yet (continuing anyway)" >&2
fi

echo "Tunnelling 127.0.0.1:$PORT via Pinggy. Current endpoint: $ENDPOINT_FILE"
while true; do
  ssh -o ProxyCommand="python3 $PROXY_CONNECT %h %p" \
      -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
      -o ServerAliveInterval=15 -o ServerAliveCountMax=3 \
      -o ExitOnForwardFailure=yes \
      -p 443 -R0:"127.0.0.1:$PORT" tcp@free.pinggy.io >>"$LOG" 2>&1 &
  SSHPID=$!
  # Watch the log for a fresh endpoint and publish it.
  for _ in $(seq 1 30); do
    EP="$(grep -oE 'tcp://[^ ]*pinggy-free\.link:[0-9]+' "$LOG" | tail -1 || true)"
    if [ -n "$EP" ] && [ "$EP" != "$(cat "$ENDPOINT_FILE" 2>/dev/null || true)" ]; then
      echo "$EP" > "$ENDPOINT_FILE"
      echo "New endpoint: $EP"
    fi
    kill -0 "$SSHPID" 2>/dev/null || break
    sleep 2
  done
  wait "$SSHPID" 2>/dev/null
  echo "Session ended ($(date -Is)); renewing in 5s..." >>"$LOG"
  sleep 5
done
