# shellcheck shell=bash
# Shared helpers for all scripts — sourced, not executed directly.
# Every script runs from the root folder (repo or package), wherever it is called from.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

# cmd_name <command> → how the user calls a command, for messages: "csk <command>" when
# started through csk (it exports CSK_VIA=1), otherwise "./scripts/<command>.sh"
cmd_name() { if [[ -n "${CSK_VIA:-}" ]]; then echo "csk $1"; else echo "./scripts/$1.sh"; fi; }
# shellcheck disable=SC2034 # used by the scripts that source this file
ME="$(cmd_name "$(basename "$0" .sh)")" # this script, as the user called it (for usage lines)

log() { printf '>> %s\n' "$*"; }
die() { printf '!! %s\n' "$*" >&2; exit 1; }

need_env() {
  [[ -f .env ]] || die "Missing .env — run: $(cmd_name init) <domain> <email>"
}

# get_env KEY → print the value of KEY in .env (empty if missing)
get_env() {
  sed -n "s/^$1=//p" .env | tail -n1
}

# set_env KEY VALUE → update (or append) the KEY=VALUE line in .env
set_env() {
  local tmp
  tmp="$(mktemp)"
  # Pass key/value via the environment: awk -v would interpret backslash escapes
  K="$1" V="$2" awk '
    BEGIN { k = ENVIRON["K"]; v = ENVIRON["V"] }
    index($0, k "=") == 1 { print k "=" v; done = 1; next }
    { print }
    END { if (!done) print k "=" v }
  ' .env >"$tmp"
  cat "$tmp" >.env # overwrite contents, keep .env permissions/owner
  rm -f "$tmp"
}

# valid_domain / valid_email <value> → exit 0 if valid (domain must be lowercase)
valid_domain() { [[ "$1" =~ ^[a-z0-9]([a-z0-9.-]*[a-z0-9])?$ ]]; }
valid_email() { [[ "$1" =~ ^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$ && "$1" != *[\\\"\']* ]]; }

need_running() {
  [[ "$(docker inspect -f '{{.State.Running}}' caddy 2>/dev/null)" == true ]] \
    || die "Caddy is not running — run $(cmd_name start) first"
}

ensure_network() {
  docker network inspect proxy >/dev/null 2>&1 || {
    log "Creating network proxy"
    docker network create proxy >/dev/null
  }
}

# caddy_image [root dir] → the Caddy image declared in docker-compose.yml
caddy_image() {
  local img
  img="$(sed -n 's/^[[:space:]]*image:[[:space:]]*\([^[:space:]#]*\).*/\1/p' "${1:-.}/docker-compose.yml" | head -n1)"
  [[ -n "$img" ]] || die "Cannot read the image from ${1:-.}/docker-compose.yml"
  echo "$img"
}

# validate_config <package root dir> → validate caddy/ in a throwaway container,
# using the exact image that package declares
validate_config() {
  local out img
  img="$(caddy_image "$1")"
  out="$(docker run --rm --env-file .env -v "$1/caddy:/etc/caddy:ro,z" "$img" \
    caddy validate --config /etc/caddy/Caddyfile --adapter caddyfile 2>&1)" || {
    printf '%s\n' "$out" >&2
    return 1
  }
}
