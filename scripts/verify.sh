#!/usr/bin/env bash
# verify.sh <LOCAL_PORT> [ENDPOINT_URL]
# Layered checks from docs/04-verification.md.
#   Layer 0: proxy env present (value never printed)
#   Layer 1: local service answers on 127.0.0.1:<LOCAL_PORT>
#   Layer 2: HTTP CONNECT to ssh.github.com:443 returns an SSH banner
#            (proves the proxy passes CONNECT-to-443 and SSH flows)
#   Layer 3: if ENDPOINT_URL is given, fetch it and show the first bytes
# Exit code 0 only if all requested layers pass.
set -u
PORT="${1:?usage: verify.sh <LOCAL_PORT> [ENDPOINT_URL]}"
ENDPOINT="${2:-}"
HERE="$(cd "$(dirname "$0")" && pwd)"
fail() { echo "FAIL: $1"; exit 1; }

echo "Layer 0: proxy env"
[ -n "${HTTPS_PROXY:-}" ] && echo "  ok: HTTPS_PROXY is set" || fail "HTTPS_PROXY not set"

echo "Layer 1: local service on 127.0.0.1:$PORT"
CODE="$(curl -s -o /dev/null -w '%{http_code}' --max-time 5 "http://127.0.0.1:$PORT/" || true)"
[ "$CODE" != "000" ] && echo "  ok: HTTP $CODE" || fail "no answer on 127.0.0.1:$PORT"

echo "Layer 2: CONNECT probe to ssh.github.com:443 (expect SSH banner)"
BANNER="$( (sleep 5) | timeout 20 python3 "$HERE/proxy-connect.py" ssh.github.com 443 2>/dev/null | head -c 40 || true)"
case "$BANNER" in
  SSH-*) echo "  ok: $BANNER" ;;
  *) fail "no SSH banner via CONNECT (got: '${BANNER:-nothing}')" ;;
esac

if [ -n "$ENDPOINT" ]; then
  echo "Layer 3: end-to-end fetch of $ENDPOINT"
  BODY="$(curl -s --max-time 20 "$ENDPOINT" || true)"
  [ -n "$BODY" ] && { echo "  ok: received $(printf '%s' "$BODY" | wc -c) bytes; first line: $(printf '%s' "$BODY" | head -1 | cut -c1-80)"; } \
                  || fail "endpoint returned nothing"
fi
echo "ALL REQUESTED LAYERS PASSED"
