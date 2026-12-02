#!/usr/bin/env bash
# Add a site in one command: create the file, validate, reload (zero downtime), probe it.
# Usage: ./scripts/add-site.sh <subdomain|domain> <port|container:port>
#   ./scripts/add-site.sh blog ghost:2368          # blog.<DOMAIN> → container ghost, port 2368
#   ./scripts/add-site.sh blog 2368                # port only → container with the same name (blog:2368)
#   ./scripts/add-site.sh api.other.com api:8080   # contains a dot → full domain, DOMAIN not appended
# Invalid config → the new file is removed and the previous state is kept.
# Sites live only on the server (caddy/sites/ is not in git); sync.sh always keeps them.
# shellcheck source=scripts/_lib.sh
source "$(dirname "$0")/_lib.sh"
need_env
[[ $# -eq 2 ]] || die "Usage: $0 <subdomain|domain> <port|container:port>"

name="${1,,}"; target="$2"
label='[a-z0-9]([a-z0-9-]*[a-z0-9])?'

# Host: with a dot = full domain, without = subdomain of DOMAIN
if [[ "$name" == *.* ]]; then
  [[ "$name" =~ ^($label\.)+$label$ ]] || die "Invalid domain: $name"
  host="$name"; shown="$name"
else
  [[ "$name" =~ ^$label$ ]] || die "Invalid subdomain: $name (only a-z, 0-9 and -)"
  host="${name}.{\$DOMAIN}"; shown="${name}.$(get_env DOMAIN)"
fi

# Upstream: port only → container named after the first label of the name
if [[ "$target" =~ ^[0-9]+$ ]]; then
  container="${name%%.*}"; port="$target"
elif [[ "$target" =~ ^([A-Za-z0-9][A-Za-z0-9_.-]*):([0-9]+)$ ]]; then
  container="${BASH_REMATCH[1]}"; port="${BASH_REMATCH[2]}"
else
  die "Invalid upstream: $target (expected <port> or <container>:<port>)"
fi
((port >= 1 && port <= 65535)) || die "Invalid port: $port"

file="caddy/sites/${name}.caddy"
[[ -e "$file" ]] && die "Site already exists: $file"
[[ "$(docker inspect -f '{{.State.Running}}' caddy 2>/dev/null)" == true ]] \
  || die "Caddy is not running — run ./scripts/start.sh first"

# The container must be on the proxy network, otherwise Caddy returns 502
nets="$(docker inspect -f '{{range $k, $v := .NetworkSettings.Networks}}{{$k}} {{end}}' "$container" 2>/dev/null || true)"
if [[ -z "$nets" ]]; then
  log "Warning: no container '$container' yet — the site will return 502 until the app runs"
elif [[ " $nets" != *" proxy "* ]]; then
  log "Warning: container '$container' is not on the proxy network (it is on: ${nets% }) — add to the app's compose:"
  log "  networks: [proxy]   +   networks: { proxy: { external: true } }"
fi

mkdir -p caddy/sites
cat >"$file" <<CADDY
${host} {
	import common
	reverse_proxy ${container}:${port}
}
CADDY
log "Created $file: $shown → $container:$port"

if ! "$ROOT/scripts/reload.sh"; then
  rm -f -- "$file"
  die "Invalid config — removed $file, Caddy keeps the previous config"
fi

# Probe through the local Caddy (independent of DNS); wait up to ~30s for the certificate
code=000
for _ in $(seq 1 15); do
  code="$(curl -sk -o /dev/null -w '%{http_code}' --max-time 5 \
    --resolve "$shown:443:127.0.0.1" "https://$shown/" || true)"
  [[ "$code" != 000 ]] && break
  sleep 2
done
case "$code" in
  2* | 3* | 401 | 403 | 404) log "OK ($code): https://$shown" ;;
  502) log "Caddy returned 502: check that container '$container' is running, listens on port $port and is on the proxy network" ;;
  000) log "No certificate/HTTPS after 30s — does DNS point to this server? See: ./scripts/logs.sh" ;;
  *) log "Added, but the app returned $code: https://$shown" ;;
esac
