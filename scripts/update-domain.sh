#!/usr/bin/env bash
# Change the base domain (and the Let's Encrypt email if given), then recreate the container.
# Usage: ./scripts/update-domain.sh <domain> [email]
# Before running: the new domain's DNS A @ and A * records must point to the server IP.
# Safety: the config is validated with the new domain before applying; if validation fails
# or the container doesn't stay up → the old .env is restored. No reload needed afterwards.
# shellcheck source=scripts/_lib.sh
source "$(dirname "$0")/_lib.sh"
need_env
[[ $# -ge 1 && $# -le 2 ]] || die "Usage: $ME <domain> [email]"

domain="${1,,}"; email="${2:-}"
valid_domain "$domain" || die "Invalid domain: $domain"
[[ -z "$email" ]] || valid_email "$email" || die "Invalid email: $email"

old="$(get_env DOMAIN)"
[[ "$domain" == "$old" && ( -z "$email" || "$email" == "$(get_env ACME_EMAIL)" ) ]] \
  && die "Nothing to change (DOMAIN is already $domain)"

# Keep the old .env to restore on failure
bak="$(mktemp)"
cp -p .env "$bak"
restore() { cat "$bak" >.env; rm -f "$bak"; }

set_env DOMAIN "$domain"
if [[ -n "$email" ]]; then set_env ACME_EMAIL "$email"; fi

log "Validating config with DOMAIN=$domain"
if ! validate_config "$ROOT"; then
  restore
  die "Config is invalid with the new domain — restored .env, Caddy keeps running as before"
fi
log "DOMAIN: ${old:-<empty>} -> $domain${email:+, ACME_EMAIL: $email}"

ensure_network
# env is only read when the container is created. If recreating fails, or the container
# doesn't stay up for a few seconds, revert to the old domain.
up_ok=1
docker compose up -d --force-recreate || up_ok=0
[[ $up_ok == 1 ]] && sleep 3
if [[ $up_ok == 0 || "$(docker inspect -f '{{.State.Running}}' caddy 2>/dev/null)" != true ]]; then
  docker compose logs --tail=20 caddy >&2 || true
  restore
  docker compose up -d --force-recreate || true
  die "Caddy failed to run with the new domain — reverted to DOMAIN=$old"
fi
rm -f "$bak"
log "Done — Caddy is obtaining certificates for the *.$domain sites (see: $(cmd_name logs))"
