# 07 — Limitations & Alternatives

## Hard limitations of the Pinggy pattern

- **TCP only.** No UDP, no ICMP, no raw IP. Protocols that require UDP
  (WireGuard, QUIC, most game/VoIP stacks) cannot ride this tunnel.
- **One port per forward.** One `ssh -R` forwards one local port. For
  many services, either run several tunnels or forward one *relay* port
  and multiplex above it (the source VM runs a small relay behind a
  single Pinggy endpoint so many nodes × ports share one tunnel).
- **Ephemeral addressing.** Free anonymous endpoints change every
  session (±60 min). Anything needing a stable public hostname needs a
  paid tunnel plan or a different architecture (e.g. a cheap VPS as a
  fixed rendezvous that the VM dials out to).
- **No permanence across VM restarts.** Processes die with the VM; only
  `$HOME` persists. Design for one-command restart.
- **Throughput/latency** are bounded by the proxy + tunnel path; fine for
  dashboards, APIs, SSH, file services — not for bulk transfer.
- **Third-party dependency.** Pinggy's free terms, and the proxy's
  per-host policy, can change without notice. The verification layer
  exists precisely to detect that honestly.

## Alternatives, and why they lose *in this specific environment*

| Alternative | Verdict here | Why |
|---|---|---|
| Cloudflare Tunnel | ❌ | `cloudflared` needs direct connectivity to port 7844 and cannot be configured to dial via HTTP CONNECT |
| Tailscale / WireGuard (normal mode) | ❌ | Needs a TUN device; `CAP_NET_ADMIN` is locked. (Tailscale can still join as a *client* via its own proxying in some setups, but VM→device inbound was observed blackholed on the source setup.) |
| serveo / localhost.run | ❌ | SSH endpoints not on port 443 in their free forms → CONNECT times out |
| bore.pub | ❌ | Custom port (7835) → CONNECT times out |
| ngrok (agent) | ⚠️ Untested here | Agent typically dials 443 — plausible; verify with the same 3-layer model before trusting it, and mind account/token requirements |
| A VPS you control + `ssh -R` to it | ✅ Strong upgrade path | Same pattern, your rendezvous: fixed address, your rules. Costs money; the ProxyCommand trick in this repo is still how you get SSH out of the VM |
| OpenTunnel-style pairing services | ✅ Proven on the source VM | Same outbound-to-443 principle, packaged for app pairing |

## Choosing

- Quick, free, temporary public access to one service → **this repo**.
- Permanent public address → VPS rendezvous + the same ProxyCommand.
- Many services / bidirectional node access → one tunnel + a relay
  you multiplex yourself.
