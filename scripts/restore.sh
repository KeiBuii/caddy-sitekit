#!/usr/bin/env bash
# Restore certificates from a backup.sh file (e.g. on a new VM, to avoid re-issuing certs).
# Usage: ./scripts/restore.sh <cert-backups/caddy-data-....tar.gz>
# Caddy is stopped during the restore; existing volume data is REPLACED.
file="${1:-}"
[[ -f "$file" ]] && file="$(cd "$(dirname "$file")" && pwd)/$(basename "$file")"

# shellcheck source=scripts/_lib.sh
source "$(dirname "$0")/_lib.sh"
[[ -f "$file" ]] || die "Usage: $0 <file backup .tar.gz>"
need_env
tar -tzf "$file" >/dev/null 2>&1 || die "Corrupt backup file: $file"

ensure_network
docker compose create >/dev/null # new VM: create the container + volumes if missing
docker compose stop
# Whatever happens next, start Caddy again on exit
trap 'docker compose up -d >/dev/null 2>&1 || true' EXIT

log "Restoring from $(basename "$file")"
docker run --rm -i --volumes-from caddy "$(caddy_image)" \
  sh -c 'find /data /config -mindepth 1 -delete && tar -xzf - -C /' <"$file" \
  || die "Restore failed — Caddy is restarting and will re-issue certificates as needed"

docker compose up -d
log "Done — check: ./scripts/logs.sh"
