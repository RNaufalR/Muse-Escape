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
