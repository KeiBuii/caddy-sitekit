#!/usr/bin/env bash
# Recreate the Caddy container (re-reads .env and docker-compose.yml). A few seconds of downtime.
# For changes inside caddy/ only, use ./scripts/reload.sh instead (zero downtime).
# shellcheck source=scripts/_lib.sh
source "$(dirname "$0")/_lib.sh"
need_env
ensure_network
docker compose up -d --force-recreate
log "Restarted"
