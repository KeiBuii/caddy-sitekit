#!/usr/bin/env bash
# First-time setup: create .env, then start Caddy.
# Usage: ./scripts/init.sh <domain> <email>   e.g. ./scripts/init.sh example.com you@example.com
#        ./scripts/init.sh                    → prompts for the domain and email
# Also installs the `csk` command (~/.local/bin/csk) with tab-completion.
# Stops if .env already exists (never overwrites) — use ./scripts/update-domain.sh to change the domain.
# shellcheck source=scripts/_lib.sh
source "$(dirname "$0")/_lib.sh"
[[ $# -le 2 ]] || die "Usage: $ME [domain] [email]"
[[ -e .env ]] && die ".env already exists (DOMAIN=$(get_env DOMAIN)) — to change the domain: $(cmd_name update-domain) <domain> [email]"

# Check the environment before asking anything
command -v docker >/dev/null || die "Docker is not installed"
docker info >/dev/null 2>&1 || die "Docker is not running, or this user is not in the docker group"
docker compose version >/dev/null 2>&1 || die "The docker compose plugin is missing"

# ask <var> <prompt> <validator> → keep asking until the answer is valid
ask() {
  local value
  while true; do
    read -rp "$2: " value || die "Cancelled"
    value="${value// /}"
    [[ "$1" == domain ]] && value="${value,,}"
    if "$3" "$value"; then printf -v "$1" '%s' "$value"; return; fi
    printf '!! Invalid, please try again\n' >&2
  done
}

domain="${1:-}"; email="${2:-}"
if [[ -z "$domain" || -z "$email" ]] && [[ ! -t 0 ]]; then
  die "Usage: $ME <domain> <email> (no terminal to prompt on)"
fi
if [[ -z "$domain" ]]; then
  ask domain "Base domain (e.g. example.com — needs A @ and A * records pointing to this server)" valid_domain
fi
domain="${domain,,}"
valid_domain "$domain" || die "Invalid domain: $domain"
if [[ -z "$email" ]]; then
  ask email "Email for Let's Encrypt notices" valid_email
fi
valid_email "$email" || die "Invalid email: $email"

cp .env.example .env
set_env DOMAIN "$domain"
set_env ACME_EMAIL "$email"
log "Created .env: DOMAIN=$domain, ACME_EMAIL=$email"

log "Validating config"
if ! validate_config "$ROOT"; then
  rm -f .env
  die "Invalid config — removed .env, nothing was started"
fi

"$ROOT/scripts/start.sh"
# Put `csk` on PATH (+ tab-completion). Caddy is already running, so a failure here is only a warning.
"$ROOT/scripts/csk.sh" install || log "Warning: could not install the csk command — retry: ./scripts/csk.sh install"
log "Next: put your app on the proxy network, then: csk add-site <sub> <container:port>"
