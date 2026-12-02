#!/usr/bin/env bash
# Đổi domain gốc (và email Let's Encrypt nếu truyền vào), rồi tạo lại container.
# Dùng: ./scripts/update-domain.sh <domain> [email]
# Trước khi chạy: bản ghi DNS A @ và A * của domain mới phải trỏ về IP server.
# An toàn: validate cấu hình với domain mới trước khi áp dụng; validate lỗi hoặc
# container không lên được → khôi phục .env cũ. Không cần reload sau khi chạy.
# shellcheck source=scripts/_lib.sh
source "$(dirname "$0")/_lib.sh"
need_env
[[ $# -ge 1 && $# -le 2 ]] || die "Usage: $0 <domain> [email]"

domain="${1,,}"; email="${2:-}"
[[ "$domain" =~ ^[a-z0-9]([a-z0-9.-]*[a-z0-9])?$ ]] || die "Domain không hợp lệ: $domain"
[[ -z "$email" || "$email" =~ ^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$ ]] || die "Email không hợp lệ: $email"

old="$(get_env DOMAIN)"
[[ "$domain" == "$old" && ( -z "$email" || "$email" == "$(get_env ACME_EMAIL)" ) ]] \
  && die "Không có gì thay đổi (DOMAIN đã là $domain)"

# Giữ bản .env cũ để khôi phục nếu có lỗi
bak="$(mktemp)"
cp -p .env "$bak"
restore() { cat "$bak" >.env; rm -f "$bak"; }

set_env DOMAIN "$domain"
if [[ -n "$email" ]]; then set_env ACME_EMAIL "$email"; fi

log "Kiểm tra cấu hình với DOMAIN=$domain"
if ! validate_config "$ROOT"; then
  restore
  die "Cấu hình lỗi với domain mới — đã khôi phục .env, Caddy vẫn chạy như cũ"
fi
log "DOMAIN: ${old:-<trống>} -> $domain${email:+, ACME_EMAIL: $email}"

ensure_network
docker compose up -d --force-recreate # env chỉ được đọc khi tạo container

# Container phải còn chạy sau vài giây; không thì quay lại domain cũ
sleep 3
if [[ "$(docker inspect -f '{{.State.Running}}' caddy 2>/dev/null)" != true ]]; then
  docker compose logs --tail=20 caddy >&2 || true
  restore
  docker compose up -d --force-recreate
  die "Caddy không chạy được với domain mới — đã quay lại DOMAIN=$old"
fi
rm -f "$bak"
log "Xong — Caddy đang xin chứng chỉ cho các site *.$domain (xem: ./scripts/logs.sh)"
