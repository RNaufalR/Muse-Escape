# 04 — Verification

> Rule: **never report a tunnel as working until all three layers pass.**
> Each layer proves something the others cannot.

## The 3-layer model

| Layer | Check | What it proves | What it does NOT prove |
|---|---|---|---|
| 1. Local | `curl http://127.0.0.1:<PORT>/` answers | The service itself is alive and bound to loopback | Anything about the network |
| 2. Allocation | SSH output contains `Allocated port ...` and a `tcp://...pinggy-free.link:NNNNN` endpoint | Pinggy accepted the reverse forward over CONNECT-to-443 | That traffic actually flows end-to-end |
| 3. End-to-end | Fetching the **public endpoint** returns the service's real content (ideally fetched from a device outside the VM, e.g. the user's phone browser) | The complete path works: outside → Pinggy → outbound SSH → loopback service | That it will still work in 61 minutes (it won't — see renewal) |

`scripts/verify.sh <PORT>` automates layers 1–2 and the in-VM variant of
layer 3 (fetch via the proxy route). Treat an in-VM layer-3 pass as
strong evidence, and an outside-device pass as definitive.

## Live re-test record (2026-12-08, this repository's source VM)

Performed immediately before this repository was written, using exactly
the commands in `02-step-by-step.md`:

1. Marker service: `python3 -m http.server 18099 --bind 127.0.0.1`
   serving a file containing `PINGGY-VERIFY-MARKER-2026-12-08`.
   Layer 1: `curl http://127.0.0.1:18099/marker.txt` → marker returned. ✅
2. Tunnel opened with `proxy-connect.py` + `ssh -p 443 -R0:...`.
   Layer 2: SSH output: `Allocated port 8 for remote forward`,
   `Your tunnel will expire in 60 minutes`,
   endpoint `tcp://byelq-87-81-243-55.run.pinggy-free.link:41003`. ✅
   *(Endpoint is historical and long expired — do not reuse it.)*
3. Layer 3: `curl http://byelq-...run.pinggy-free.link:41003/marker.txt`
   → `PINGGY-VERIFY-MARKER-2026-12-08`. ✅
   Control test: the same fetch with the proxy bypassed (`--noproxy '*'`)
   timed out — confirming the VM itself has no direct route and the
   success genuinely travelled the public Pinggy path.

The repository's own tooling was then tested as a black box, the way
another Muse would use it: `scripts/verify.sh 18099 <endpoint>` printed
`ALL REQUESTED LAYERS PASSED` (including banner `SSH-2.0-…` via CONNECT to
`ssh.github.com:443`), and `scripts/start-tunnel.sh 18099` allocated its
own fresh endpoint, wrote it to `ENDPOINT.txt`, and served the marker
through it end-to-end. All test tunnels were stopped afterwards.

Earlier production proofs on the same VM (2026-12-08): a dashboard on
port 20128 and a file service on port 8081 were opened from a phone
browser through their Pinggy endpoints, and a relay exposed the same way
carried traffic back to an SSH server on a phone
(banner `SSH-2.0-OpenSSH_10.6` received).

## Will this work for another Muse on another VM?

**Probably yes, conditionally** — and the conditions are checkable, which
is the point of the preflight:

- ✅ The pattern depends only on documented, stable properties of the
  Muse VM environment (egress proxy in env, CONNECT-to-443, Python +
  OpenSSH present) — not on anything unique to one account or one VM.
- ⚠️ Environment details can drift (proxy policy, ports, quotas). That is
  why `verify.sh` *measures* instead of assuming: proxy presence, local
  service, CONNECT banner probe to `ssh.github.com:443`, allocation, and
  end-to-end fetch.
- ⚠️ A temporary per-host proxy denial (HTTP 403 on CONNECT to a specific
  tunnel hostname) has been observed once and recovered by itself within
  ~an hour. A failed run therefore means "not proven yet", not "impossible
  forever" — classify the failure with `05-troubleshooting.md` before
  concluding.
- ❌ If a future VM removes `$HTTPS_PROXY`, blocks CONNECT to
  `free.pinggy.io` specifically, or Pinggy ends anonymous forwarding,
  the preflight will show it at layer 0/2 and the honest report is
  "blocked at layer N, evidence: …", never a fabricated success.

## Report standard

A Muse reporting on this task must state, separately:

1. What was **observed** (with the actual outputs: status codes, endpoint,
   marker content).
2. What was **inferred** (e.g. "the proxy is healthy because host X answered").
3. What remains **unverified** (e.g. "not yet opened from an outside device").
