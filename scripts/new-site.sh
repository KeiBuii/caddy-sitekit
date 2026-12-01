#!/usr/bin/env bash
# Tạo site mới. Dùng: ./scripts/new-site.sh <subdomain> <container:port>
# Ví dụ:            ./scripts/new-site.sh blog ghost:2368
set -euo pipefail
[[ $# -eq 2 ]] || { echo "Usage: $0 <subdomain> <container:port>"; exit 1; }

name="$1"; upstream="$2"
file="$(dirname "$0")/../caddy/sites/${name}.caddy"
[[ -e "$file" ]] && { echo "Đã tồn tại: $file"; exit 1; }

cat > "$file" <<CADDY
${name}.{\$DOMAIN} {
	import common
	reverse_proxy ${upstream}
}
CADDY
echo ">> Đã tạo $file — chạy ./scripts/reload.sh để áp dụng"
