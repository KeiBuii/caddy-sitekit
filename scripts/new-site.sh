#!/usr/bin/env bash
# Tạo site mới. Dùng: ./scripts/new-site.sh <subdomain> <container:port>
# Ví dụ:            ./scripts/new-site.sh blog ghost:2368
# shellcheck source=scripts/_lib.sh
source "$(dirname "$0")/_lib.sh"
[[ $# -eq 2 ]] || die "Usage: $0 <subdomain> <container:port>"

name="$1"; upstream="$2"
[[ "$name" =~ ^[a-z0-9]([a-z0-9-]*[a-z0-9])?$ ]] || die "Subdomain không hợp lệ: $name"
file="caddy/sites/${name}.caddy"
mkdir -p caddy/sites # repo không track thư mục rỗng
[[ -e "$file" ]] && die "Đã tồn tại: $file"

cat >"$file" <<CADDY
${name}.{\$DOMAIN} {
	import common
	reverse_proxy ${upstream}
}
CADDY
log "Đã tạo $file — chạy ./scripts/reload.sh để áp dụng"
