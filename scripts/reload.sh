#!/usr/bin/env bash
# Kiểm tra cấu hình rồi reload Caddy, không downtime
set -euo pipefail
docker exec caddy caddy validate --config /etc/caddy/Caddyfile --adapter caddyfile
docker exec caddy caddy reload --config /etc/caddy/Caddyfile --adapter caddyfile
echo ">> Reloaded"
