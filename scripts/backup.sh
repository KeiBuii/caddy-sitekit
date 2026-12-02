#!/usr/bin/env bash
# Backup volume caddy_data + caddy_config (chứng chỉ, private key, ACME account).
# Không cần chạy định kỳ — dùng khi chuyển VM để khỏi phải xin lại cert (xem README).
# Dùng: ./scripts/backup.sh            → cert-backups/caddy-data-<thời gian>.tar.gz
# Biến môi trường: BACKUP_DIR (mặc định cert-backups/), BACKUP_KEEP (mặc định 14 bản)
# File chứa private key: quyền 600.
# shellcheck source=scripts/_lib.sh
source "$(dirname "$0")/_lib.sh"

dir="${BACKUP_DIR:-$ROOT/cert-backups}"
keep="${BACKUP_KEEP:-14}"
docker inspect caddy >/dev/null 2>&1 || die "Chưa có container caddy — chạy ./scripts/start.sh trước"

umask 077
mkdir -p "$dir"
file="$dir/caddy-data-$(date +%Y%m%d-%H%M%S).tar.gz"

# tar chạy trong container (đọc được volume), ghi ra stdout → file thuộc user hiện tại, không phải root
docker run --rm --volumes-from caddy "$(caddy_image)" tar -czf - -C / data config >"$file.part" \
  || { rm -f "$file.part"; die "Backup lỗi"; }
mv "$file.part" "$file"
log "Backup: $file ($(du -h "$file" | cut -f1))"

# Giữ $keep bản mới nhất
# shellcheck disable=SC2012 # tên file do script tự đặt
ls -1 "$dir"/caddy-data-*.tar.gz | sort -r | tail -n +"$((keep + 1))" | while IFS= read -r f; do
  rm -f -- "$f"
  log "Xoá bản cũ: $(basename "$f")"
done
