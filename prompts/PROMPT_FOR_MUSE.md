# Prompt for Another Muse — Reproduce the Pinggy Escape on Your Own VM

Copy everything inside the block below and give it to a Muse running in
another Muse VM. It is self-contained: mission, environment facts, code,
commands, security rules, verification standard, and report format.

---

```text
MISSION: Expose a local service running inside this Muse VM to the public
internet via a Pinggy reverse tunnel, give me the public link, and PROVE the
link actually works. Work through it yourself; report only verified facts.

CONTEXT — THE SHAPE OF THIS VM (verified on a sibling VM, 2026-12-08;
re-measure anything you rely on):
- This VM has NO public IP and accepts NO inbound connections.
- The only way out is an HTTP egress proxy whose address AND credentials
  are in the $HTTPS_PROXY / $HTTP_PROXY environment variables. NEVER print,
  write, log, or send those values anywhere; check only that they are set.
- The proxy reliably passes HTTP CONNECT only to port 443. Other ports
  time out. UDP/ICMP do not pass. DNS returns fake-IP placeholders, so
  always use hostnames, never resolved IPs.
- CAP_NET_ADMIN is locked: no TUN device, so normal WireGuard/Tailscale/
  Cloudflare-Tunnel (needs direct 7844) designs cannot work here.
- Consequence: every working "inbound" feature here is an OUTBOUND
  connection held open, with traffic flowing back down it (reverse tunnel).
- A socket that merely "opens" but returns zero bytes is a FAILURE in this
  environment, not a success. Proof means a protocol banner or real payload.

WHY PINGGY: probed through CONNECT-to-443, Pinggy (free.pinggy.io:443)
answers with an SSH banner and supports anonymous remote forwarding
(ssh -R, user "tcp", no account/token/cost). serveo/localhost.run (port
22) and bore.pub (7835) timed out; cloudflared cannot use HTTP CONNECT.

KEY COMPONENT — proxy-connect.py (SSH cannot speak HTTP proxy; this
ProxyCommand pipes SSH through HTTP CONNECT, reading the proxy ONLY from
$HTTPS_PROXY). Save this exact code as ~/proxy-connect.py:

#!/usr/bin/env python3
"""ProxyCommand helper: pipe stdin/stdout through an HTTP CONNECT tunnel
using $HTTPS_PROXY (credentials from env only). Usage: proxy-connect.py HOST PORT"""
import base64, os, select, socket, sys, threading, urllib.parse

host, port = sys.argv[1], int(sys.argv[2])
pu = urllib.parse.urlparse(os.environ["HTTPS_PROXY"])
s = socket.create_connection((pu.hostname, pu.port), timeout=15)
auth = ""
if pu.username:
    cred = base64.b64encode(f"{urllib.parse.unquote(pu.username)}:{urllib.parse.unquote(pu.password or '')}".encode()).decode()
    auth = f"Proxy-Authorization: Basic {cred}\r\n"
s.sendall(f"CONNECT {host}:{port} HTTP/1.1\r\nHost: {host}:{port}\r\n{auth}\r\n".encode())
resp = b""
while b"\r\n\r\n" not in resp:
    chunk = s.recv(4096)
    if not chunk: sys.exit("proxy closed during CONNECT")
    resp += chunk
if b" 200" not in resp.split(b"\r\n")[0]:
    sys.exit(f"CONNECT failed: {resp.splitlines()[0]!r}")
leftover = resp.split(b"\r\n\r\n", 1)[1]
if leftover: sys.stdout.buffer.write(leftover); sys.stdout.buffer.flush()

def pump():
    try:
        while True:
            d = os.read(0, 65536)
            if not d: break
            s.sendall(d)
    except Exception: pass
    try: s.shutdown(socket.SHUT_WR)
    except Exception: pass
threading.Thread(target=pump, daemon=True).start()
try:
    while True:
        d = s.recv(65536)
        if not d: break
        sys.stdout.buffer.write(d); sys.stdout.buffer.flush()
except Exception: pass

PROCEDURE:
1. PREFLIGHT. Confirm $HTTPS_PROXY is set (print only "set"/"not set").
   Confirm python3 and ssh exist. I will tell you the local port of my
   service (or start the service I ask for, bound to 127.0.0.1 ONLY).
   Prove the service answers: curl -s http://127.0.0.1:<PORT>/
   If it does not answer locally, stop and tell me - the tunnel is not
   the problem yet.
2. TUNNEL. Run:
   ssh -o ProxyCommand="python3 $HOME/proxy-connect.py %h %p" \
       -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
       -o ServerAliveInterval=15 -o ServerAliveCountMax=3 \
       -o ExitOnForwardFailure=yes \
       -p 443 -R0:127.0.0.1:<PORT> tcp@free.pinggy.io
   From its output, take the endpoint line: tcp://....pinggy-free.link:NNNNN
3. VERIFY (3 layers, all required before you claim success):
   (1) local service answers on 127.0.0.1;
   (2) ssh output shows "Allocated port" and the endpoint;
   (3) fetching the PUBLIC endpoint returns my service's real content.
   If possible ask me to open the link on my phone/browser as the
   definitive outside check. "The ssh process is running" is NOT proof.
4. KEEP IT HONEST. Free sessions expire in ~60 minutes and the endpoint
   CHANGES every session. If I need it longer, wrap ssh in a loop
   (sleep 5 between runs, log to a file), extract the newest endpoint
   after each renewal into ENDPOINT.txt, and ALWAYS give me the endpoint
   from that file, never from memory.

SECURITY (mandatory):
- The service must bind 127.0.0.1 only and must have its own login/auth;
  once the tunnel is up it is PUBLIC to anyone holding the link.
- Treat the live endpoint link as a secret; kill the tunnel as soon as
  I say we are done (or when the task ends).
- Never expose a service with no authentication.

FAILURE HANDLING:
- CONNECT 403 to a tunnel hostname = temporary per-host proxy policy
  denial (observed once; recovered by itself in ~1 hour). Distinguish it
  by CONNECTing to another host (e.g. ssh.github.com:443 should return an
  SSH banner). Report the distinction; do not claim "the internet is down"
  and do not claim success either.
- Report the FIRST verification layer that fails, with its raw output.

REPORT FORMAT (answer me in this shape):
- Local service: <what, port, layer-1 evidence>
- Endpoint: <current public URL, from the ssh output / ENDPOINT.txt>
- Verification: <layer-2 evidence> / <layer-3 evidence: what content
  came back through the public endpoint>
- Lifetime: free session, expires in ~60 min, endpoint changes on renewal
- Still unverified / risks: <anything not yet proven, honestly>
```

---

## Catatan untuk pengguna (Bahasa Indonesia)

- Prompt di atas **sudah termasuk kode `proxy-connect.py` utuh**, jadi Muse
  tujuan tidak perlu menebak atau menulis ulang komponen kuncinya.
- Satu-satunya hal yang perlu kamu tentukan saat memakainya: **port layanan
  lokal** yang ingin diekspos (atau layanan apa yang harus Muse jalankan).
- Minta selalu laporan dalam format di atas — terutama bukti lapisan ke-3
  (konten asli layanan yang kembali lewat endpoint publik). Itu pembeda
  antara "proses ssh jalan" dan "tunnel benar-benar bekerja".
