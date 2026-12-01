#!/usr/bin/env bash
# Xoá site. Dùng: ./scripts/remove-site.sh <subdomain>
# Lưu ý: site nằm trong repo sẽ quay lại ở lần sync sau — muốn xoá hẳn thì xoá trong repo.
# shellcheck source=scripts/_lib.sh
source "$(dirname "$0")/_lib.sh"
[[ $# -eq 1 ]] || die "Usage: $0 <subdomain>"

file="caddy/sites/$1.caddy"
[[ -e "$file" ]] || die "Không có: $file"
rm -f -- "$file"
log "Đã xoá $file — chạy ./scripts/reload.sh để áp dụng"
