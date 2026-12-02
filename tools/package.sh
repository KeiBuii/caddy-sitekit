#!/usr/bin/env bash
# Đóng gói bản deploy: dist/caddy-sitekit-<version>.tar.gz (+ .sha256)
# Dùng: tools/package.sh [version]     (mặc định: git describe)
# Không gồm: scripts trong EXCLUDE, examples/, tools/, .github/, CLAUDE.md
set -euo pipefail
cd "$(dirname "$0")/.."

EXCLUDE=(setup-oracle.sh) # chốt chặn: script setup server để ngoài git (local/), không bao giờ vào package

version="${1:-$(git describe --tags --always --dirty 2>/dev/null || echo dev)}"
name=caddy-sitekit
stage="dist/$name"
tarball="$name-$version.tar.gz"

rm -rf dist
mkdir -p "$stage/scripts"
cp -R docker-compose.yml .env.example README.md LICENSE caddy "$stage/"
# Site chỉ nằm trên server: không bao giờ đóng gói site (kể cả site test còn sót trên máy build)
rm -rf "$stage/caddy/sites"
mkdir -p "$stage/caddy/sites"
for f in scripts/*.sh; do
  [[ " ${EXCLUDE[*]} " == *" $(basename "$f") "* ]] && continue
  cp "$f" "$stage/scripts/"
done
chmod 755 "$stage"/scripts/*.sh
chmod 644 "$stage/scripts/_lib.sh"

echo "$version" >"$stage/VERSION"
# owner/repo để sync.sh biết tải release từ đâu (GitHub Actions tự set biến này)
[[ -n "${GITHUB_REPOSITORY:-}" ]] && echo "$GITHUB_REPOSITORY" >"$stage/REPO"
# Danh sách file của bản này — sync.sh dùng để biết file nào bị bỏ ở bản sau
(cd "$stage" && find . -type f ! -name .MANIFEST | sed 's|^\./||' | LC_ALL=C sort) >"$stage/.MANIFEST"

COPYFILE_DISABLE=1 tar -C dist -czf "dist/$tarball" "$name"
if command -v sha256sum >/dev/null; then
  (cd dist && sha256sum "$tarball" >"$tarball.sha256")
else
  (cd dist && shasum -a 256 "$tarball" >"$tarball.sha256")
fi

echo ">> dist/$tarball"
tar -tzf "dist/$tarball" | sed 's/^/   /'
