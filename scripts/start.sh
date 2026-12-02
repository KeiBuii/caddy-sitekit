#!/usr/bin/env bash
# Start Caddy (creates the proxy network if missing)
# shellcheck source=scripts/_lib.sh
source "$(dirname "$0")/_lib.sh"
need_env
ensure_network
docker compose up -d
log "Running — domain: $(get_env DOMAIN)"
