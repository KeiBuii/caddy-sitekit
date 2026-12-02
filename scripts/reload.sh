#!/usr/bin/env bash
# Validate the config, then reload Caddy with zero downtime
# shellcheck source=scripts/_lib.sh
source "$(dirname "$0")/_lib.sh"
need_running
docker exec caddy caddy validate --config /etc/caddy/Caddyfile --adapter caddyfile
docker exec caddy caddy reload --config /etc/caddy/Caddyfile --adapter caddyfile
log "Reloaded"
