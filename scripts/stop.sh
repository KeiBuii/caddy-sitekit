#!/usr/bin/env bash
# Stop and remove the Caddy container. The caddy_data volume (certificates) and the proxy network are kept.
# shellcheck source=scripts/_lib.sh
source "$(dirname "$0")/_lib.sh"
need_env
docker compose down
log "Stopped — all sites are offline until ./scripts/start.sh"
