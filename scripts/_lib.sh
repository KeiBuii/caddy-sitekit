# shellcheck shell=bash
# Hàm dùng chung cho các script — được source, không chạy trực tiếp.
# Mọi script chạy từ thư mục gốc (repo hoặc package), dù gọi từ đâu.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

log() { printf '>> %s\n' "$*"; }
die() { printf '!! %s\n' "$*" >&2; exit 1; }

need_env() {
  [[ -f .env ]] || die "Thiếu .env — chạy: cp .env.example .env && nano .env"
}

# get_env KEY → in giá trị của KEY trong .env (rỗng nếu không có)
get_env() {
  sed -n "s/^$1=//p" .env | tail -n1
}

# set_env KEY VALUE → sửa (hoặc thêm) dòng KEY=VALUE trong .env
set_env() {
  local tmp
  tmp="$(mktemp)"
  awk -v k="$1" -v v="$2" '
    index($0, k "=") == 1 { print k "=" v; done = 1; next }
    { print }
    END { if (!done) print k "=" v }
  ' .env >"$tmp"
  cat "$tmp" >.env # ghi đè nội dung, giữ nguyên quyền/owner của .env
  rm -f "$tmp"
}

ensure_network() {
  docker network inspect proxy >/dev/null 2>&1 || {
    log "Tạo network proxy"
    docker network create proxy >/dev/null
  }
}

# caddy_image [thư mục gốc] → image Caddy khai báo trong docker-compose.yml
caddy_image() {
  local img
  img="$(sed -n 's/^[[:space:]]*image:[[:space:]]*\([^[:space:]#]*\).*/\1/p' "${1:-.}/docker-compose.yml" | head -n1)"
  [[ -n "$img" ]] || die "Không đọc được image trong ${1:-.}/docker-compose.yml"
  echo "$img"
}

# validate_config <thư mục gốc package> → kiểm tra caddy/ bằng container tạm,
# dùng đúng image mà package đó khai báo
validate_config() {
  local out img
  img="$(caddy_image "$1")"
  out="$(docker run --rm --env-file .env -v "$1/caddy:/etc/caddy:ro,z" "$img" \
    caddy validate --config /etc/caddy/Caddyfile --adapter caddyfile 2>&1)" || {
    printf '%s\n' "$out" >&2
    return 1
  }
}
