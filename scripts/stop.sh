#!/usr/bin/env bash
# Dừng và xoá container Caddy. Volume caddy_data (chứng chỉ) và network proxy được giữ lại.
# shellcheck source=scripts/_lib.sh
source "$(dirname "$0")/_lib.sh"
docker compose down
log "Đã dừng — mọi site đang offline cho tới khi chạy ./scripts/start.sh"
