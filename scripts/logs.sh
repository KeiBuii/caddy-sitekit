#!/usr/bin/env bash
# Follow Caddy logs (Ctrl+C to quit). Usage: ./scripts/logs.sh [lines, default 100]
# shellcheck source=scripts/_lib.sh
source "$(dirname "$0")/_lib.sh"
need_env
docker inspect caddy >/dev/null 2>&1 || die "No caddy container yet — run $(cmd_name start) first"
docker compose logs -f --tail="${1:-100}" caddy
