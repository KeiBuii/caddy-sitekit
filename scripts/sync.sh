#!/usr/bin/env bash
# Cập nhật package lên bản release mới rồi áp dụng (không downtime nếu compose không đổi).
# Dùng: ./scripts/sync.sh                      # bản release mới nhất
#       ./scripts/sync.sh v1.2.0               # tag cụ thể (cũng dùng để rollback)
#       ./scripts/sync.sh ./proxy-service-v1.2.0.tar.gz   # file có sẵn, không cần token
#
# Checksum: bản tải từ GitHub luôn được so với file .sha256 của release (thiếu là dừng).
# Truyền file thì kiểm tra nếu cạnh nó có <file>.sha256, không có thì cảnh báo rồi bỏ qua.
#
# Tải từ GitHub: repo public không cần cấu hình gì. Tuỳ chọn, file .sync.env (chmod 600)
# cạnh docker-compose.yml:
#   GH_TOKEN=github_pat_...   # CHỈ cần khi repo private: fine-grained PAT, chỉ repo này,
#                             # quyền Contents: Read-only
#   GH_REPO=owner/proxy-service   # mặc định lấy từ file REPO trong package
#
# Giữ nguyên: .env, .sync.env, site tự tạo trên server (không có trong package).
# Xoá: file có ở bản cũ nhưng bản mới bỏ đi. Bản cũ được backup vào .backup/.

# Đổi đường dẫn file thành tuyệt đối trước khi _lib.sh cd vào thư mục gốc
target="${1:-latest}"
[[ -f "$target" ]] && target="$(cd "$(dirname "$target")" && pwd)/$(basename "$target")"

# shellcheck source=scripts/_lib.sh
source "$(dirname "$0")/_lib.sh"

# verify_checksum <file> <file .sha256> — dừng nếu mã băm không khớp
verify_checksum() {
  local want got
  want="$(awk 'NR == 1 { print $1 }' "$2")"
  if command -v sha256sum >/dev/null; then
    got="$(sha256sum "$1" | awk '{ print $1 }')"
  else
    got="$(shasum -a 256 "$1" | awk '{ print $1 }')"
  fi
  [[ -n "$want" && "$want" == "$got" ]] \
    || die "Sai checksum — file hỏng hoặc không phải bản đã build (cần ${want:-?}, được $got)"
  log "Checksum OK"
}

download() { # download <tag|latest> <file tarball đích> <file .sha256 đích>
  if [[ -f .sync.env ]]; then
    set -a
    # shellcheck disable=SC1091
    source .sync.env
    set +a
  fi
  local repo="${GH_REPO:-$(cat REPO 2>/dev/null || true)}"
  [[ -n "$repo" ]] || die "Thiếu GH_REPO trong .sync.env"
  # Đọc JSON bằng python3: có sẵn trên Rocky (dnf chạy bằng Python), khỏi cài jq
  local py
  py="$(command -v python3 || true)"
  [[ -z "$py" && -x /usr/libexec/platform-python ]] && py=/usr/libexec/platform-python
  [[ -n "$py" ]] || die "Cần python3: sudo dnf -y install python3"

  local api="https://api.github.com/repos/$repo/releases" json info tag name asset sum hint
  local auth=() # repo public: gọi không cần token (giới hạn 60 request/giờ/IP, sync dùng 3)
  if [[ -n "${GH_TOKEN:-}" ]]; then
    # Header chứa token nằm trong file để không lộ qua `ps`
    (umask 077; printf 'Authorization: Bearer %s\n' "$GH_TOKEN" >"$tmp/auth.hdr")
    auth=(-H @"$tmp/auth.hdr")
    hint="sai tag, token hết hạn hoặc thiếu quyền?"
  else
    hint="sai tag? repo private thì cần GH_TOKEN trong .sync.env"
  fi
  if [[ "$1" == latest ]]; then api="$api/latest"; else api="$api/tags/$1"; fi

  json="$(curl -fsSL "${auth[@]}" -H 'Accept: application/vnd.github+json' "$api")" \
    || die "Không lấy được release '$1' của $repo ($hint)"
  # JSON → 4 dòng: tag, tên tarball, URL tarball, URL .sha256 (dòng rỗng nếu không có)
  info="$("$py" -I -c '
import json, re, sys
r = json.load(sys.stdin)
assets = {a["name"]: a["url"] for a in r.get("assets", [])}
name = next((n for n in assets if re.fullmatch(r"proxy-service-.*\.tar\.gz", n)), "")
print(r.get("tag_name", ""), name, assets.get(name, ""), assets.get(name + ".sha256", ""), sep="\n")
' <<<"$json")" || die "Không đọc được dữ liệu release từ GitHub"
  local f
  mapfile -t f <<<"$info" # $(...) cắt dòng rỗng cuối → dùng mapfile thay cho read (read lỗi ở EOF)
  tag="${f[0]:-}" name="${f[1]:-}" asset="${f[2]:-}" sum="${f[3]:-}"
  [[ -n "$name" ]] || die "Release $tag không có file proxy-service-*.tar.gz"
  [[ -n "$sum" ]] || die "Release thiếu $name.sha256 — không kiểm tra được, dừng"

  log "Tải $tag từ $repo"
  curl -fsSL "${auth[@]}" -H 'Accept: application/octet-stream' -o "$2" "$asset"
  curl -fsSL "${auth[@]}" -H 'Accept: application/octet-stream' -o "$3" "$sum"
}

main() {
  need_env
  # Thư mục tạm nằm trong ROOT để docker mount được (Colima/remote host không thấy /tmp)
  tmp="$(mktemp -d "$ROOT/.sync.XXXXXX")"
  trap 'rm -rf "$tmp"' EXIT

  if [[ -f "$target" ]]; then
    cp "$target" "$tmp/pkg.tar.gz"
    if [[ -f "$target.sha256" ]]; then
      verify_checksum "$tmp/pkg.tar.gz" "$target.sha256"
    else
      log "Cảnh báo: không có $(basename "$target").sha256 cạnh file — bỏ qua kiểm tra checksum"
    fi
  else
    download "$target" "$tmp/pkg.tar.gz" "$tmp/pkg.sha256"
    verify_checksum "$tmp/pkg.tar.gz" "$tmp/pkg.sha256"
  fi

  tar -xzf "$tmp/pkg.tar.gz" -C "$tmp"
  local new="$tmp/proxy-service" f
  [[ -f "$new/.MANIFEST" && -f "$new/docker-compose.yml" ]] || die "Package không hợp lệ"

  local old_ver new_ver
  old_ver="$(cat VERSION 2>/dev/null || echo '?')"
  new_ver="$(cat "$new/VERSION")"

  # Site tự tạo trên server = có trong caddy/sites nhưng không thuộc bản cũ.
  # Chép vào bản mới để validate cùng lúc.
  for f in caddy/sites/*.caddy; do
    [[ -e "$f" ]] || continue
    if [[ -f .MANIFEST ]] && grep -qxF "$f" .MANIFEST; then continue; fi
    [[ -e "$new/$f" ]] && continue
    log "Giữ site local: $f"
    cp "$f" "$new/$f"
  done

  log "Kiểm tra cấu hình $new_ver"
  validate_config "$new" || die "Cấu hình mới lỗi — giữ nguyên bản $old_ver"

  # Backup bản hiện tại, giữ 5 bản gần nhất
  local bak
  bak=".backup/$(date +%Y%m%d-%H%M%S)-$old_ver"
  mkdir -p "$bak"
  cp -R caddy scripts docker-compose.yml "$bak"/
  for f in VERSION REPO .MANIFEST .env.example README.md; do
    if [[ -e "$f" ]]; then cp "$f" "$bak"/; fi
  done
  # shellcheck disable=SC2012 # tên thư mục do script tự đặt, không có ký tự lạ
  ls -1d .backup/*/ | sort -r | tail -n +6 | while IFS= read -r f; do rm -rf -- "$f"; done

  # Xoá file bản mới đã bỏ đi
  if [[ -f .MANIFEST ]]; then
    while IFS= read -r f; do
      [[ -n "$f" && -e "$f" ]] || continue
      log "Xoá $f"
      rm -f -- "$f"
    done < <(comm -23 <(sort .MANIFEST) <(sort "$new/.MANIFEST"))
  fi

  cp -R "$new"/. "$ROOT"/

  ensure_network
  docker compose up -d # chỉ tạo lại container nếu docker-compose.yml đổi
  "$ROOT/scripts/reload.sh"
  log "Đã sync: $old_ver -> $new_ver (backup: $bak)"
}

# Gọi main trên cùng dòng với exit: bash đã đọc xong script trước khi cp ghi đè chính nó
main "$@"; exit
