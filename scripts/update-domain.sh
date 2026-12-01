#!/usr/bin/env bash
# Đổi domain gốc (và email Let's Encrypt nếu truyền vào), rồi tạo lại container.
# Dùng: ./scripts/update-domain.sh <domain> [email]
# Trước khi chạy: bản ghi DNS A @ và A * của domain mới phải trỏ về IP server.
# shellcheck source=scripts/_lib.sh
source "$(dirname "$0")/_lib.sh"
need_env
[[ $# -ge 1 && $# -le 2 ]] || die "Usage: $0 <domain> [email]"

domain="$1"; email="${2:-}"
[[ "$domain" =~ ^[A-Za-z0-9]([A-Za-z0-9.-]*[A-Za-z0-9])?$ ]] || die "Domain không hợp lệ: $domain"
[[ -z "$email" || "$email" =~ ^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$ ]] || die "Email không hợp lệ: $email"

old="$(get_env DOMAIN)"
set_env DOMAIN "$domain"
[[ -n "$email" ]] && set_env ACME_EMAIL "$email"
log "DOMAIN: ${old:-<trống>} -> $domain${email:+, ACME_EMAIL: $email}"

ensure_network
docker compose up -d --force-recreate # env chỉ được đọc khi tạo container
log "Xong — Caddy sẽ xin chứng chỉ mới cho *.$domain (xem: ./scripts/logs.sh)"
