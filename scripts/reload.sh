#!/usr/bin/env bash
# Kiểm tra cấu hình rồi reload Caddy, không downtime
# shellcheck source=scripts/_lib.sh
source "$(dirname "$0")/_lib.sh"
docker exec caddy caddy validate --config /etc/caddy/Caddyfile --adapter caddyfile
docker exec caddy caddy reload --config /etc/caddy/Caddyfile --adapter caddyfile
log "Reloaded"
