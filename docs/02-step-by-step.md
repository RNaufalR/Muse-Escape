# 02 — Step-by-Step Procedure

Assumes: a Muse VM as described in `01-concepts-and-vm-architecture.md`,
Python 3, OpenSSH client. Replace `<PORT>` with your local service port
(e.g. `8080`).

## Step 0 — Preflight (do not skip)

```bash
# Proxy present? (print ONLY that it is set — never the value)
[ -n "$HTTPS_PROXY" ] && echo "HTTPS_PROXY is set" || echo "MISSING - stop"

# Tooling
python3 --version && ssh -V

# Local service must answer on loopback FIRST
curl -s -o /dev/null -w '%{http_code}\n' http://127.0.0.1:<PORT>/
```

If the local service does not answer locally, the tunnel is not your
problem yet. Fix the service first.

## Step 1 — Install the ProxyCommand helper

SSH does not understand HTTP proxies. `scripts/proxy-connect.py` bridges
that gap: given `HOST PORT`, it opens a socket to the proxy from
`$HTTPS_PROXY`, sends `CONNECT host:port`, requires a `200` response, then
pumps stdin/stdout raw. From that moment SSH speaks normally *inside* the
CONNECT tunnel.

```bash
cp scripts/proxy-connect.py ~/proxy-connect.py
```

Read the script before using it: it is ~50 lines, stdlib only, and reads
credentials exclusively from the environment.

## Step 2 — One-shot tunnel (for testing)

```bash
ssh -o ProxyCommand="python3 $HOME/proxy-connect.py %h %p" \
    -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
    -o ServerAliveInterval=15 -o ServerAliveCountMax=3 \
    -o ExitOnForwardFailure=yes \
    -p 443 -R0:127.0.0.1:<PORT> tcp@free.pinggy.io
```

Flag-by-flag:

| Part | Meaning |
|---|---|
| `ProxyCommand=... %h %p` | Route this SSH session through the HTTP CONNECT helper |
| `-p 443` | Dial Pinggy on 443 — the port the egress proxy reliably passes |
| `tcp@free.pinggy.io` | Pinggy's anonymous guest user for TCP tunnels; no account/token |
| `-R0:127.0.0.1:<PORT>` | Remote forward: `0` = Pinggy chooses the public port; traffic to it returns down this SSH connection to your loopback service |
| `ServerAliveInterval=15`, `CountMax=3` | Detect a dead connection within ~45 s |
| `ExitOnForwardFailure=yes` | If forwarding fails, fail loudly — never run "alive but useless" |
| `StrictHostKeyChecking=no` + `UserKnownHostsFile=/dev/null` | Ephemeral guest host; do not pollute the real known_hosts |

Expected output includes:

```
Allocated port N for remote forward to 127.0.0.1:<PORT>
Your tunnel will expire in 60 minutes.
tcp://xxxxx-....run.pinggy-free.link:NNNNN
```

That last line is your public endpoint. For HTTP services:
`http://xxxxx-....run.pinggy-free.link:NNNNN/`.

## Step 3 — Verify (mandatory)

```bash
curl -s http://xxxxx-....run.pinggy-free.link:NNNNN/
```

You must receive your service's real content. See `04-verification.md`
for the full 3-layer model and for why verifying from *outside* the VM
(the user's phone/browser) is the gold standard.

## Step 4 — Production wrapper (auto-renew)

Free anonymous sessions expire after ±60 minutes and the endpoint changes
on every renewal. `scripts/start-tunnel.sh` handles this:

```bash
bash scripts/start-tunnel.sh <PORT>          # foreground loop
nohup bash scripts/start-tunnel.sh <PORT> &  # background
cat ENDPOINT.txt                              # ALWAYS read the current endpoint here
```

It re-dials forever (5 s pause between sessions) and rewrites
`ENDPOINT.txt` (and appends to `pinggy-tunnel.log` under
`~/.muse-tunnels/<PORT>/`) whenever Pinggy allocates a new endpoint.

## Step 5 — Shut down

Kill the wrapper/ssh process for that port as soon as the tunnel is no
longer needed. A forgotten tunnel is a public, authenticated-or-not copy
of your service sitting on the internet.
