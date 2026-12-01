#!/usr/bin/env bash
# Khởi động Caddy (tạo network proxy nếu chưa có)
# shellcheck source=scripts/_lib.sh
source "$(dirname "$0")/_lib.sh"
need_env
ensure_network
docker compose up -d
log "Đã chạy — domain: $(get_env DOMAIN)"
