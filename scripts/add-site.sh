#!/usr/bin/env bash
# Thêm site bằng 1 lệnh: tạo file, validate, reload (không downtime), kiểm tra truy cập.
# Dùng: ./scripts/add-site.sh <subdomain|domain> <port|container:port>
#   ./scripts/add-site.sh blog ghost:2368         # blog.<DOMAIN> → container ghost, port 2368
#   ./scripts/add-site.sh blog 2368               # chỉ port → container trùng tên (blog:2368)
#   ./scripts/add-site.sh api.khac.com api:8080   # có dấu chấm → domain đầy đủ, không ghép DOMAIN
# Cấu hình lỗi → xoá file vừa tạo, giữ nguyên trạng thái cũ.
# Repo là template: site chỉ nằm trên server (caddy/sites/ không vào git), sync.sh luôn giữ lại.
# shellcheck source=scripts/_lib.sh
source "$(dirname "$0")/_lib.sh"
need_env
[[ $# -eq 2 ]] || die "Usage: $0 <subdomain|domain> <port|container:port>"

name="${1,,}"; target="$2"
label='[a-z0-9]([a-z0-9-]*[a-z0-9])?'

# Host: có dấu chấm = domain đầy đủ, không có = subdomain của DOMAIN
if [[ "$name" == *.* ]]; then
  [[ "$name" =~ ^($label\.)+$label$ ]] || die "Domain không hợp lệ: $name"
  host="$name"; shown="$name"
else
  [[ "$name" =~ ^$label$ ]] || die "Subdomain không hợp lệ: $name (chỉ a-z, 0-9, dấu -)"
  host="${name}.{\$DOMAIN}"; shown="${name}.$(get_env DOMAIN)"
fi

# Upstream: chỉ port → container trùng nhãn đầu của tên
if [[ "$target" =~ ^[0-9]+$ ]]; then
  container="${name%%.*}"; port="$target"
elif [[ "$target" =~ ^([A-Za-z0-9][A-Za-z0-9_.-]*):([0-9]+)$ ]]; then
  container="${BASH_REMATCH[1]}"; port="${BASH_REMATCH[2]}"
else
  die "Upstream không hợp lệ: $target (dạng <port> hoặc <container>:<port>)"
fi
((port >= 1 && port <= 65535)) || die "Port không hợp lệ: $port"

file="caddy/sites/${name}.caddy"
[[ -e "$file" ]] && die "Đã có site: $file"
[[ "$(docker inspect -f '{{.State.Running}}' caddy 2>/dev/null)" == true ]] \
  || die "Caddy chưa chạy — chạy ./scripts/start.sh trước"

# Container phải ở trong network proxy, không thì Caddy trả 502
nets="$(docker inspect -f '{{range $k, $v := .NetworkSettings.Networks}}{{$k}} {{end}}' "$container" 2>/dev/null || true)"
if [[ -z "$nets" ]]; then
  log "Cảnh báo: chưa có container '$container' — site sẽ trả 502 cho tới khi app chạy"
elif [[ " $nets" != *" proxy "* ]]; then
  log "Cảnh báo: container '$container' chưa vào network proxy (đang ở: ${nets% }) — thêm vào compose của app:"
  log "  networks: [proxy]   +   networks: { proxy: { external: true } }"
fi

mkdir -p caddy/sites
cat >"$file" <<CADDY
${host} {
	import common
	reverse_proxy ${container}:${port}
}
CADDY
log "Tạo $file: $shown → $container:$port"

if ! "$ROOT/scripts/reload.sh"; then
  rm -f -- "$file"
  die "Cấu hình lỗi — đã xoá $file, Caddy giữ nguyên cấu hình cũ"
fi

# Kiểm tra qua chính Caddy trên máy này (không phụ thuộc DNS); chờ cấp cert tối đa ~30s
code=000
for _ in $(seq 1 15); do
  code="$(curl -sk -o /dev/null -w '%{http_code}' --max-time 5 \
    --resolve "$shown:443:127.0.0.1" "https://$shown/" || true)"
  [[ "$code" != 000 ]] && break
  sleep 2
done
case "$code" in
  2* | 3* | 401 | 403 | 404) log "OK ($code): https://$shown" ;;
  502) log "Caddy trả 502: kiểm tra container '$container' đang chạy, đúng port $port, có trong network proxy" ;;
  000) log "Chưa có cert/HTTPS sau 30s — DNS đã trỏ về server chưa? Xem: ./scripts/logs.sh" ;;
  *) log "Đã thêm, nhưng app trả $code: https://$shown" ;;
esac
