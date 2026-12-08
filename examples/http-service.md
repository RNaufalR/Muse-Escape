# Examples — Exposing HTTP Services

All examples assume the preflight in `docs/02-step-by-step.md` passed and
`~/proxy-connect.py` exists.

## 1. Static files / a project folder

```bash
cd ~/my-project
python3 -m http.server 8080 --bind 127.0.0.1 &
bash scripts/start-tunnel.sh 8080
cat ~/.muse-tunnels/8080/ENDPOINT.txt
# -> tcp://xxxxx-....run.pinggy-free.link:NNNNN
# Open as: http://xxxxx-....run.pinggy-free.link:NNNNN/
```

⚠️ `http.server` has **no authentication**. Use it only for content you
are willing to make public, and kill the tunnel immediately afterwards.

## 2. A dev server (Node, Vite, Flask, …)

```bash
npm run dev -- --host 127.0.0.1 --port 5173     # bind loopback!
bash scripts/start-tunnel.sh 5173
```

Some dev servers reject unknown `Host` headers; if the public endpoint
returns `403 Invalid Host`, allow the `*.pinggy-free.link` host in the
dev server's config for the duration of the test.

## 3. A dashboard / API with its own login

The pattern used in production on the source VM (ports anonymised here
only by being examples — use your own):

```bash
# service already running on 127.0.0.1:20128 with its own login page
bash scripts/start-tunnel.sh 20128
cat ~/.muse-tunnels/20128/ENDPOINT.txt   # share THIS, with the expiry warning
```

Checklist before sharing: service answers locally → service requires
login → endpoint fetched once by you and shows the login page → share
endpoint + "expires in ±60 minutes, ask me for the new link after that".

## 4. A non-HTTP TCP service (e.g. SSH on 127.0.0.1:8022)

The same tunnel works — the endpoint is `tcp://host:port`, and clients
connect with a normal TCP client:

```bash
bash scripts/start-tunnel.sh 8022
ssh -p <NNNNN> user@xxxxx-....run.pinggy-free.link
```
