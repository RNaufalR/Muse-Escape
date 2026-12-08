# 01 — Concepts & VM Architecture

## The mental model

A Muse VM is a sealed room with exactly one door, and the door only opens
**outward**, through a guard (the egress proxy) who only allows one kind of
trip: an HTTP `CONNECT` to port **443**.

```
                        ┌──────────────────────── Muse VM ────────────────────────┐
                        │                                                           │
   ✗ no inbound         │   Local service            ssh client                     │
   ✗ no public IP  ──►  │   127.0.0.1:<PORT>  ◄────  (reverse forward -R)           │
                        │        ▲                            │                     │
                        │        │                            │ ProxyCommand        │
                        │        │                            ▼                     │
                        │        │                     proxy-connect.py             │
                        │        │                            │ HTTP CONNECT :443   │
                        └────────│────────────────────────────│─────────────────────┘
                                 │                            ▼
                                 │                   Egress proxy (from $HTTPS_PROXY)
                                 │                            │
                                 │                            ▼
                                 │                   free.pinggy.io:443
                                 │                            │
   Outside user ──► public endpoint (host:port at Pinggy) ────┘
                    traffic returns DOWN the VM's outbound SSH connection
```

Key insight: **the VM is never dialed.** The VM dials out once, keeps that
connection alive, and the rendezvous server lends the connection its
direction in reverse. Every "inbound" feature in this environment — tunnels,
relays, mesh networks — is built from this single trick.

## Measured VM specification (re-measure on your VM)

Observed 2026-12-07/08 on one production Muse VM:

- **CPU/RAM:** ~1.5 vCPU effective in the runtime report (4 vCPU visible to
  the OS), ~6–8 GiB RAM shared with the Muse runtime, 1 GiB host swap.
  Adding swap (`swapon`) → *Operation not permitted*. Remounting `/tmp`
  larger → refused. These limits are structural, not configuration bugs.
- **Disk:** ~150 GiB volume, ~134 GiB free, mounted at the home directory.
  `/tmp` is a separate 512 MiB tmpfs — do not put logs/state there if you
  can avoid it.
- **Kernel/OS:** Linux (Ubuntu userland), Python 3.12, OpenSSH 9.6.
- **Capabilities:** `CAP_NET_ADMIN` absent from the bounding set → no TUN/TAP,
  no `ip_forward` routing designs.
- **Network:**
  - No public IP, no inbound connectivity of any kind.
  - Egress only via the HTTP proxy named by `$HTTPS_PROXY` / `$HTTP_PROXY`
    (the URL contains credentials — treat the whole value as a secret).
  - Proxy passes HTTP `CONNECT` reliably **only to port 443**. Other ports
    time out rather than refuse, which makes naive probing misleading:
    a direct socket connect may even appear to "open" and then deliver
    zero bytes. **A socket that opens is not proof. A protocol banner or a
    full response is proof.**
  - DNS returns fake-IP placeholder addresses (198.18.0.0/15 style).
    Hostnames are the only stable identifiers.
- **Lifecycle:** The VM/runtime restarts periodically. All processes die;
  the home directory persists. Any long-lived setup must be restartable
  by a single command and must not depend on state in `/tmp` or in RAM.

## Design rules that follow from the architecture

1. **Outbound-persistent only.** If a design needs an inbound listener on a
   public address, a UDP flow, or a TUN device, it is dead on arrival here.
2. **Port 443 or nothing.** Any external rendezvous must listen on 443.
3. **Hostnames, never IPs.**
4. **Tiny, stdlib-only tooling.** RAM is shared and precious; Python stdlib
   plus OpenSSH is enough for the whole pattern.
5. **Proof = protocol response.** Banner, HTTP status, or real payload —
   never "connected", never "process is running".
6. **Endpoints are ephemeral.** Any design that hard-codes a public address
   is broken by design; publish the current endpoint from a state file.
