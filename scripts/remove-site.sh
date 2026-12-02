#!/usr/bin/env bash
# Xoá site bằng 1 lệnh: xoá file rồi reload (không downtime). Reload lỗi → khôi phục file.
# Dùng: ./scripts/remove-site.sh <subdomain|domain>   (đúng tên đã dùng với add-site.sh)
# shellcheck source=scripts/_lib.sh
source "$(dirname "$0")/_lib.sh"
[[ $# -eq 1 ]] || die "Usage: $0 <subdomain|domain>"

name="${1,,}"
[[ "$name" =~ ^[a-z0-9]([a-z0-9.-]*[a-z0-9])?$ ]] || die "Tên không hợp lệ: $1"
file="caddy/sites/${name}.caddy"
[[ -e "$file" ]] || die "Không có: $file"

bak="$(mktemp)"
cp -p "$file" "$bak"
rm -f -- "$file"
if ! "$ROOT/scripts/reload.sh"; then
  mv "$bak" "$file"
  die "Reload lỗi — đã khôi phục $file"
fi
rm -f "$bak"
log "Đã xoá site $name"
