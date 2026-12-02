#!/usr/bin/env bash
# Remove a site in one command: delete the file, then reload (zero downtime). Reload fails → restore the file.
# Usage: ./scripts/remove-site.sh <subdomain|domain>   (the same name used with add-site.sh)
# shellcheck source=scripts/_lib.sh
source "$(dirname "$0")/_lib.sh"
[[ $# -eq 1 ]] || die "Usage: $ME <subdomain|domain>"

name="${1,,}"
[[ "$name" =~ ^[a-z0-9]([a-z0-9.-]*[a-z0-9])?$ ]] || die "Invalid name: $1"
file="caddy/sites/${name}.caddy"
[[ -e "$file" ]] || die "Not found: $file"

bak="$(mktemp)"
cp -p "$file" "$bak"
rm -f -- "$file"
if ! "$ROOT/scripts/reload.sh"; then
  mv "$bak" "$file"
  die "Reload failed — restored $file"
fi
rm -f "$bak"
log "Removed site $name"
