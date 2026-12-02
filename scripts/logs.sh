#!/usr/bin/env bash
# Show Caddy logs. Usage: ./scripts/logs.sh [lines, default 100]
# shellcheck source=scripts/_lib.sh
source "$(dirname "$0")/_lib.sh"
need_env
docker inspect caddy >/dev/null 2>&1 || die "No caddy container yet — run ./scripts/start.sh first"
docker compose logs -f --tail="${1:-100}" caddy
