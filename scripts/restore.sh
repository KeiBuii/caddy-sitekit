#!/usr/bin/env bash
# Khôi phục chứng chỉ từ file của backup.sh (VD: dựng lại VM mới, không phải xin lại cert).
# Dùng: ./scripts/restore.sh <cert-backups/caddy-data-....tar.gz>
# Caddy sẽ dừng trong lúc khôi phục; dữ liệu hiện có trong volume bị THAY THẾ.
file="${1:-}"
[[ -f "$file" ]] && file="$(cd "$(dirname "$file")" && pwd)/$(basename "$file")"

# shellcheck source=scripts/_lib.sh
source "$(dirname "$0")/_lib.sh"
[[ -f "$file" ]] || die "Usage: $0 <file backup .tar.gz>"
need_env
tar -tzf "$file" >/dev/null 2>&1 || die "File backup hỏng: $file"

ensure_network
docker compose create >/dev/null 2>&1 # VM mới: tạo container + volume nếu chưa có
docker compose stop

log "Khôi phục từ $(basename "$file")"
docker run --rm -i --volumes-from caddy "$(caddy_image)" \
  sh -c 'find /data /config -mindepth 1 -delete && tar -xzf - -C /' <"$file"

docker compose up -d
log "Xong — kiểm tra: ./scripts/logs.sh"
