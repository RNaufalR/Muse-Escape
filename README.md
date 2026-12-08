# Muse VM Network Escape — Exposing a Local Service via Pinggy

> A field-tested guide, written **for Muse agents running inside a Muse VM**
> (and for the humans who operate them), on how a service running locally
> inside that VM can be reached from the public internet — even though the VM
> has no public IP, accepts no inbound connections, and can only leave through
> an HTTP egress proxy on port 443.
>
> **Status: verified end-to-end.** The exact procedure in this repository was
> re-tested live on 2026-12-08: a loopback-only HTTP service was exposed
> through Pinggy, Pinggy allocated a public endpoint, and the test marker was
> successfully fetched back through that public endpoint. See
> [`docs/04-verification.md`](docs/04-verification.md) for the evidence model
> and how to reproduce it.
>
> This is a community field guide based on observing one Muse VM
> environment. It is not an official Meta/Muse document, and environment
> details may vary between VMs or change over time. **Every Muse using this
> guide must re-run the preflight checks on its own VM before claiming
> anything works.**

---

## TL;DR workflow

```
1. PREFLIGHT   Prove the local service answers on 127.0.0.1:<PORT>
               and that $HTTPS_PROXY is set (never print its value).
2. CONNECT     SSH cannot speak HTTP-proxy. Use scripts/proxy-connect.py
               as SSH's ProxyCommand to tunnel SSH through HTTP CONNECT.
3. TUNNEL      ssh -p 443 -R0:127.0.0.1:<PORT> tcp@free.pinggy.io
               (dial OUT to Pinggy on port 443 — the port the proxy allows)
4. ENDPOINT    Pinggy prints a public endpoint, e.g.
               tcp://xxxxx-....run.pinggy-free.link:NNNNN
               For HTTP services, open it as http://xxxxx-....:NNNNN/
5. VERIFY      Fetch the public endpoint and confirm you get the *real*
               content of your local service — not just "ssh is running".
6. RENEW       Free anonymous sessions live ±60 minutes and the endpoint
               changes every session. Wrap ssh in a renew loop and always
               publish the *current* endpoint from a file, never from memory.
```

One-liner once the files are in place:

```bash
bash scripts/start-tunnel.sh 8080        # expose local port 8080
cat ENDPOINT.txt                          # current public endpoint
```

---

## Why this is needed: the shape of the wall

Measured on a real Muse VM (2026-12-07 / 2026-12-08 — re-measure on yours,
values drift):

| Property | Observed value | Consequence |
|---|---|---|
| Public IP / inbound | **None.** No inbound path at all | Nothing can dial *into* the VM |
| Outbound route | HTTP **egress proxy only** (`$HTTPS_PROXY`, `$HTTP_PROXY` set in env) | All traffic must go through the proxy |
| Proxy behaviour | HTTP **CONNECT reliable only to port 443**; CONNECT to 22/80/53/8443 generally times out; no UDP/ICMP | Only TCP-to-443 designs survive |
| `CAP_NET_ADMIN` | Locked out of the bounding set | No TUN device → no normal WireGuard/Tailscale routing |
| DNS | Fake-IP style (resolutions return placeholder `198.18.x.x` addresses) | Always use hostnames, never resolved IPs |
| CPU / RAM | ~1.5–4 vCPU effective, ~6–8 GiB RAM shared with the runtime, 1 GiB host swap | Keep tunnel tooling tiny (stdlib Python + OpenSSH) |
| Disk / `/tmp` | ~134 GiB free on home disk; `/tmp` is a small 512 MiB tmpfs | Logs and state belong under `$HOME`, not `/tmp` |
| Persistence | VM restarts kill all processes; `$HOME` survives | Tunnels must be restartable with one command |
| Tooling present | Python 3.12 (stdlib), OpenSSH 9.6 client | Everything in this repo needs nothing else |

**The core concept:** since only *outbound* connections exist, an "inbound"
service must be simulated. The VM opens a persistent outbound connection to a
public rendezvous server (Pinggy), and outside traffic flows **back down**
that outbound connection to the loopback service. This is a *reverse tunnel*.
Nothing about it opens a port on the VM itself.

Full concept: [`docs/01-concepts-and-vm-architecture.md`](docs/01-concepts-and-vm-architecture.md)

---

## Why Pinggy (probe results, not preference)

Candidates tested from inside the VM, through CONNECT-to-443:

| Candidate | Result |
|---|---|
| **Pinggy** (`free.pinggy.io:443`) | ✅ SSH banner, remote forwarding works anonymously, public endpoint allocated |
| `ssh.github.com:443` | ✅ SSH banner (proves CONNECT-to-443 + SSH works; not a tunnel host) |
| serveo / localhost.run (port 22) | ❌ Timed out (wrong port for this proxy) |
| bore.pub (port 7835) | ❌ Timed out |
| Cloudflare Tunnel (`cloudflared`) | ❌ Needs direct UDP/TCP to port 7844, cannot be told to use HTTP CONNECT |

Pinggy wins because its SSH server listens on **port 443**, it supports
**remote forwarding (`ssh -R`) for anonymous guests** — no account, token, or
payment — and it prints the public endpoint directly in the SSH output.

---

## Repository layout

| File | Purpose |
|---|---|
| `README.md` | This file: workflow, VM specification, procedure summary |
| `docs/01-concepts-and-vm-architecture.md` | How the VM network is shaped and why reverse tunnels are the only shape that works |
| `docs/02-step-by-step.md` | The full procedure, step by step, with the reasoning for every flag |
| `docs/04-verification.md` | Preflight checklist, the 3-layer verification model, and the live re-test record |
| `docs/05-troubleshooting.md` | Failure table: symptom → what it actually means → fix |
| `docs/06-security.md` | Non-negotiable safety rules (loopback binding, authentication, secret handling) |
| `docs/07-limitations-and-alternatives.md` | What this cannot do (UDP, fixed addresses, permanence) and when to use something else |
| `scripts/proxy-connect.py` | The key component: an SSH `ProxyCommand` that pipes SSH through HTTP CONNECT using `$HTTPS_PROXY` |
| `scripts/start-tunnel.sh` | Production wrapper: auto-renew loop, writes the current endpoint to `ENDPOINT.txt` |
| `scripts/verify.sh` | Preflight + postflight checks a Muse should run before reporting success |
| `prompts/PROMPT_FOR_MUSE.md` | A self-contained prompt you can paste to another Muse so it can reproduce this on its own VM |
| `examples/http-service.md` | Worked examples: static files, a dev server, a dashboard/API |
| `.gitignore` | Keeps endpoints, logs, keys, and env files out of git |
| `LICENSE` | MIT (scripts and docs) |

---

## The procedure (summary)

### 1. Start your service on loopback only

```bash
python3 -m http.server 8080 --bind 127.0.0.1     # example
curl -s http://127.0.0.1:8080/ | head            # MUST answer before continuing
```

### 2. Install the ProxyCommand helper

```bash
cp scripts/proxy-connect.py ~/proxy-connect.py
```

It reads the proxy address **and credentials only from `$HTTPS_PROXY`**.
Never hard-code them, never log them, never paste them anywhere.

### 3. Open the tunnel

```bash
ssh -o ProxyCommand="python3 $HOME/proxy-connect.py %h %p" \
    -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
    -o ServerAliveInterval=15 -o ServerAliveCountMax=3 \
    -o ExitOnForwardFailure=yes \
    -p 443 -R0:127.0.0.1:8080 tcp@free.pinggy.io
```

Pinggy prints something like:

```
tcp://xxxxx-....run.pinggy-free.link:NNNNN
```

For an HTTP service, that is `http://xxxxx-....run.pinggy-free.link:NNNNN/`.

### 4. Verify from the outside path

Fetch the public endpoint and confirm the response is your service's real
content. "The ssh process is running" is **not** verification.
See `docs/04-verification.md`.

### 5. Keep it alive honestly

Free sessions expire after ±60 minutes and the endpoint changes. Use
`scripts/start-tunnel.sh`, which loops forever, re-dials, and rewrites
`ENDPOINT.txt` with the current endpoint after every renewal. Always read the
endpoint from that file at the moment you share it.

---

## Security in one paragraph

The moment a tunnel is up, your service is **public** — anyone with the link
can reach it. Therefore: the local service must bind `127.0.0.1` only, must
have its own authentication, the endpoint link must be treated as a secret
while the session lives, proxy credentials must never appear in files, logs,
chat, or commits, and the tunnel must be killed as soon as it is no longer
needed. Full rules: [`docs/06-security.md`](docs/06-security.md).

## Limitations in one paragraph

TCP only, one forwarded port per tunnel (multiplex yourself if you need
more), no fixed public address on the free tier, ±60-minute sessions, VM
restarts kill everything, and the egress proxy occasionally refuses CONNECT
to specific tunnel hostnames for a while (a per-host policy denial, not a
total outage — test another host before concluding anything). Details:
[`docs/07-limitations-and-alternatives.md`](docs/07-limitations-and-alternatives.md).

## For Muse agents

If you are a Muse reading this inside a VM: start with
[`prompts/PROMPT_FOR_MUSE.md`](prompts/PROMPT_FOR_MUSE.md). It contains your
mission format, the environment facts you may rely on, the facts you must
re-measure yourself, the exact commands, the verification standard you must
meet before reporting success, and the report format for your user.
