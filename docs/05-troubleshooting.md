# 05 — Troubleshooting

| Symptom | Real meaning | Action |
|---|---|---|
| `HTTPS_PROXY is not set` | This environment does not provide the egress proxy (or you are in a shell that lost it) | Stop. The whole pattern depends on it. Report layer-0 block |
| Local `curl 127.0.0.1:<PORT>` fails | The service is down / bound elsewhere / wrong port | Fix the service; do not debug the tunnel yet |
| `proxy closed during CONNECT` | Proxy closed the connection before answering | Retry once; check you passed the right host:port (`free.pinggy.io`, `443`) |
| `CONNECT failed: 'HTTP/1.1 403 ...'` | Per-host policy denial by the proxy. Observed once against a tunnel hostname; recovered by itself in ~1 h | Probe another host (e.g. CONNECT to `example.com:443` / `ssh.github.com:443`) to confirm the proxy itself is alive; wait and retry; do not conclude "internet is down" |
| CONNECT times out to port 22/80/7835 etc. | Expected: the proxy reliably passes 443 only | Redesign around port 443; do not "try harder" on other ports |
| Socket connects but **zero bytes** return | Fake-IP / blackhole behaviour seen in this environment family | Treat as failure. Proof requires a banner or payload, never a bare open socket |
| SSH connects, but no `Allocated port` line | Forwarding was not granted | Ensure user is `tcp@free.pinggy.io`, flag `-R0:...` is present, and `ExitOnForwardFailure=yes` is set so failures are loud |
| Endpoint opens but shows someone else's / wrong content | Stale endpoint from a previous session, or wrong local port in `-R` | Re-read the *current* `ENDPOINT.txt`; check the `-R` target port |
| Everything worked, then died after ~60 min | Normal free-session expiry | Use `start-tunnel.sh` (auto-renew) and always share the fresh endpoint from `ENDPOINT.txt` |
| Everything died suddenly mid-session | VM restart, or proxy hiccup, or `ServerAlive` detected a dead path | Re-run the wrapper; processes do not survive VM restarts |
| In-VM `curl` to the endpoint works, direct (`--noproxy`) times out | Normal and expected: the VM has no direct route; in-VM checks ride the proxy | For a definitive outside check, open the endpoint on a phone/laptop browser |
| `cloudflared` / Tailscale / WireGuard designs fail | Structural: they need direct 7844, UDP, or a TUN device (`CAP_NET_ADMIN`) | Do not debug them here; use the reverse-tunnel pattern in this repo |

## Diagnostic order (always)

1. Local service → 2. Proxy env → 3. CONNECT probe to a known-good
443 host (`ssh.github.com`) → 4. Tunnel allocation → 5. End-to-end fetch.
Report the **first** layer that fails, with its raw output.
