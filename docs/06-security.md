# 06 — Security Rules (non-negotiable)

1. **Loopback only, before the tunnel.** The local service must bind
   `127.0.0.1`. The tunnel is the only public path, and it must be a
   deliberate one.
2. **A tunnel makes the service public.** Anyone who obtains the endpoint
   link can reach the service for as long as the session lives. Treat the
   link as a secret while it is active.
3. **The service must authenticate itself.** Never expose a service with
   no login/password (or token) through a public tunnel. The tunnel
   provides transport, not access control.
4. **Proxy credentials are secrets.** `$HTTPS_PROXY` contains credentials.
   Read it only from the environment, at runtime. Never write it to a
   file, log, chat message, commit, screenshot, or memory note. When
   checking it, print only whether it is set.
5. **No secrets in the repo.** Endpoints currently in use, tunnel logs,
   keys, and `.env` files are excluded by `.gitignore`. A *historical,
   expired* endpoint may be quoted as evidence (as in
   `04-verification.md`); a live one may not be committed.
6. **Kill tunnels when done.** Every minute a tunnel lives beyond its
   need is unmonitored public exposure of the service behind it.
7. **Short sessions are a feature.** The ±60-minute free expiry limits
   blast radius. Do not defeat it with unattended permanent exposure of
   sensitive services; if you renew automatically, renew consciously and
   keep the service authenticated.
8. **Verify what you expose.** Before sharing an endpoint, fetch it
   yourself and confirm it serves the intended service — not a wrong
   port, not a directory listing you did not mean to publish.
