# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this repo is

A Caddy reverse proxy for a single Oracle Cloud VM, run with Docker Compose. It gives each subdomain automatic HTTPS and routes it to app containers. **The apps themselves live in other repos/compose projects.** This repo holds only the proxy. Its README and comments are in Vietnamese.

## Architecture

- **Shared external Docker network `proxy`.** Caddy (`docker-compose.yml`) and every app container join it. Caddy reaches an app by its `container_name:port`. Apps must not publish `ports`, because only Caddy exposes 80/443/443-udp. The network is created outside compose (`docker network create proxy`, also done in `scripts/setup-oracle.sh`), so `docker compose up` fails if it doesn't exist.
- **Caddyfile composition.** `caddy/Caddyfile` holds the global options, then `import snippets/*.caddy`, then `import sites/*.caddy`. Snippets must be imported before sites. Each subdomain is one file in `caddy/sites/<name>.caddy`, in the form `<name>.{$DOMAIN} { import common; reverse_proxy <container>:<port> }`.
- **Env substitution.** `{$DOMAIN}` and `{$ACME_EMAIL}` come from `.env` (via `env_file`) and are substituted when the Caddyfile is parsed. Changing `.env` needs `docker compose up -d` (container recreate), not just a reload.
- **Snippets.** `(common)` covers compression, security headers and stdout logs. `(admin_auth)` is basic auth, and its hash in `auth.caddy` is a **placeholder**. Config is only valid because nothing imports it yet. A real hash (`docker exec -it caddy caddy hash-password`) must go in before any site uses `import admin_auth`.
- **TLS.** By default each subdomain gets its own certificate via HTTP-01. Wildcard certs would need a custom `caddy/Dockerfile` built with `xcaddy` plus a DNS plugin (cloudflare/duckdns). That is not implemented yet. With `DOMAIN=localhost`, Caddy uses its internal self-signed CA (local testing).
- **State.** The `caddy_data` volume holds the issued certs and ACME keys. Never remove it casually, because reissuing risks Let's Encrypt rate limits.
- `caddy/` is mounted read-only at `/etc/caddy`. Edits on the host take effect after a reload.

## Commands

```bash
docker network create proxy                     # once per host
docker compose up -d                            # start Caddy
./scripts/new-site.sh <sub> <container:port>    # scaffold caddy/sites/<sub>.caddy
./scripts/reload.sh                             # validate + zero-downtime reload
docker compose logs -f caddy

# Validate Caddyfile without a running stack
docker run --rm -e DOMAIN=example.com -e ACME_EMAIL=a@b.com \
  -v "$PWD/caddy:/etc/caddy:ro" caddy:2 \
  caddy validate --config /etc/caddy/Caddyfile --adapter caddyfile

# Local end-to-end test (DOMAIN=localhost in .env)
docker compose -f examples/whoami/docker-compose.yml up -d
curl -k https://whoami.localhost

bash -n scripts/*.sh                            # syntax-check scripts
```

There is no build step and no test suite. Locally, Docker runs via Colima (`colima start`).

## Deployment target notes (Oracle Cloud)

- The server runs **Rocky Linux** (not Ubuntu): `firewalld`, `dnf`, SELinux enforcing.
- Two firewall layers must allow 80/443: the OCI VCN Security List/NSG (console, manual) **and** the VM's `firewalld`. `setup-oracle.sh` handles firewalld only, plus installing Docker from the docker-ce CentOS repo.
- SELinux: bind mounts need the `z` option (`./caddy:/etc/caddy:ro,z`), or the container gets permission denied. Apply the same to app repos that bind-mount host dirs.
- Always Free Ampere A1 VMs are arm64, so images must have arm64 variants.
- Caddyfiles use tabs for indentation, and scripts and Caddyfiles must keep LF line endings (enforced by `.gitattributes`).
