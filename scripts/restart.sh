#!/usr/bin/env bash
# Tạo lại container Caddy (đọc lại .env, docker-compose.yml). Mất kết nối vài giây.
# Chỉ sửa file trong caddy/ thì dùng ./scripts/reload.sh (không downtime).
# shellcheck source=scripts/_lib.sh
source "$(dirname "$0")/_lib.sh"
need_env
ensure_network
docker compose up -d --force-recreate
log "Đã restart"
