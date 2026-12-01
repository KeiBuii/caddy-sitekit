#!/usr/bin/env bash
# Xem log Caddy. Dùng: ./scripts/logs.sh [số dòng, mặc định 100]
# shellcheck source=scripts/_lib.sh
source "$(dirname "$0")/_lib.sh"
docker compose logs -f --tail="${1:-100}" caddy
