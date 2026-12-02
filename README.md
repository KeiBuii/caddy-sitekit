# caddy-sitekit

[![CI](https://github.com/KeiBuii/caddy-sitekit/actions/workflows/ci.yml/badge.svg)](https://github.com/KeiBuii/caddy-sitekit/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

Template reverse proxy **Caddy + Docker** cho một VM: mỗi subdomain tự có HTTPS và được chuyển tới đúng container app qua network dùng chung `proxy`. Thêm hoặc xoá site chỉ bằng **một lệnh**.

```
Internet ──80/443──> caddy ──(network "proxy")──> blog:2368, api:8080, ...
```

## Tính năng

- **HTTPS tự động** cho từng subdomain (Let's Encrypt, tự chuyển ZeroSSL khi cần), HTTP/3.
- **Một lệnh thêm/xoá site**: `add-site.sh blog ghost:2368` → tạo, validate, reload không downtime, kiểm tra truy cập; lỗi thì tự rollback.
- **Site chỉ nằm trên server**: repo là template, `caddy/sites/` không commit, không vào package.
- **Release có version**: tag `v*` → GitHub Release kèm tarball + `.sha256`.
- **Cập nhật an toàn** bằng `sync.sh`: kiểm tra checksum, validate trước khi áp dụng, backup, rollback bằng tag, reload không downtime.
- **Đổi domain một lệnh** (`update-domain.sh`): validate trước, lỗi thì tự khôi phục.
- **Không cần Docker socket**: container mở ra internet không có quyền điều khiển Docker.
- Image Caddy chính thức được **pin version**, Dependabot mở PR nâng cấp; log container có giới hạn kích thước.
- Ghi chú sẵn cho **Rocky Linux / SELinux / Oracle Cloud arm64**.

## Bắt đầu nhanh

**1. Mạng và DNS**
- Mở TCP 80, 443 (và UDP 443 cho HTTP/3) ở firewall của nhà cung cấp (VD Oracle: VCN → Security List) **và** trên VM (VD `firewalld`).
- DNS: bản ghi `A @` và `A *` trỏ về IP public của server.

**2. Server cần có**
- Docker CE + `docker-compose-plugin`, user thuộc group `docker`
- `curl`, `python3` (Rocky/RHEL có sẵn vì `dnf` dùng nó)

**3. Tải bản release và chạy**
```bash
V=v1.0.0   # xem bản mới nhất ở trang Releases
curl -fsSL --remote-name-all \
  https://github.com/KeiBuii/caddy-sitekit/releases/download/$V/caddy-sitekit-$V.tar.gz{,.sha256}
sha256sum -c caddy-sitekit-$V.tar.gz.sha256
tar -xzf caddy-sitekit-$V.tar.gz && cd caddy-sitekit
cp .env.example .env && nano .env     # DOMAIN=example.com, ACME_EMAIL=you@example.com
./scripts/start.sh
```

**4. Cho app vào network `proxy`** (trong `docker-compose.yml` của app, **không** khai báo `ports`):
```yaml
services:
  ghost:
    image: ghost:5
    container_name: ghost
    restart: unless-stopped
    networks: [proxy]
    logging:
      driver: json-file
      options: { max-size: "10m", max-file: "3" }

networks:
  proxy:
    external: true
```

**5. Thêm site**
```bash
./scripts/add-site.sh blog ghost:2368     # → https://blog.example.com
```

## Lệnh vận hành

Chạy trong thư mục package trên server (VD `~/caddy-sitekit`). Từ máy local: `ssh <server> '~/caddy-sitekit/scripts/add-site.sh blog ghost:2368'`.

| Lệnh | Việc làm |
|---|---|
| `./scripts/add-site.sh <sub\|domain> <port\|container:port>` | Thêm site: tạo, validate, reload, kiểm tra truy cập (lỗi thì tự xoá file) |
| `./scripts/remove-site.sh <sub\|domain>` | Xoá site rồi reload (lỗi thì khôi phục file) |
| `./scripts/status.sh` | Phiên bản, trạng thái, danh sách site |
| `./scripts/logs.sh [n]` | Xem log Caddy |
| `./scripts/start.sh` / `stop.sh` | Khởi động (tạo network `proxy` nếu thiếu) / dừng (giữ chứng chỉ) |
| `./scripts/restart.sh` | Tạo lại container, đọc lại `.env` (mất kết nối vài giây) |
| `./scripts/reload.sh` | Validate + reload `caddy/`, không downtime |
| `./scripts/update-domain.sh <domain> [email]` | Đổi domain gốc / email ACME: validate trước, lỗi thì tự khôi phục |
| `./scripts/sync.sh [tag\|file.tar.gz]` | Cập nhật lên release mới nhất / tag cụ thể / file có sẵn |
| `./scripts/backup.sh` / `restore.sh <file>` | Backup / khôi phục chứng chỉ (dùng khi chuyển VM) |

`add-site.sh`:
```bash
./scripts/add-site.sh blog ghost:2368        # blog.<DOMAIN> → container ghost, port 2368
./scripts/add-site.sh blog 2368              # chỉ port → container trùng tên subdomain (blog:2368)
./scripts/add-site.sh api.khac.com api:8080  # có dấu chấm → domain đầy đủ, không ghép DOMAIN
```
Script cảnh báo nếu container chưa có hoặc chưa vào network `proxy` (nguyên nhân 502 hay gặp nhất).

## Cập nhật

```bash
./scripts/sync.sh            # bản release mới nhất
./scripts/sync.sh v1.2.0     # tag cụ thể — cũng là cách rollback
```
`sync.sh` kiểm tra checksum `.sha256`, validate cấu hình mới **kèm các site đang có** (lỗi thì giữ nguyên bản cũ), backup bản cũ vào `.backup/` (giữ 5 bản), giữ nguyên `.env`, `.sync.env` và **toàn bộ site**, xoá file mà bản mới đã bỏ.

Repo **private** thì cần token: tạo fine-grained PAT (chỉ repo này, `Contents: Read-only`), rồi
`printf 'GH_TOKEN=github_pat_xxx\n' > .sync.env && chmod 600 .sync.env`.
Hoặc tải trên máy local bằng `gh release download <tag> -p 'caddy-sitekit-*'`, `scp` lên và chạy `./scripts/sync.sh <file.tar.gz>`.

## Dùng làm template cho repo của bạn

1. Bấm **Use this template** (hoặc fork) để tạo repo riêng.
2. Sửa cấu hình chung nếu cần: `caddy/Caddyfile`, `caddy/snippets/`, image trong `docker-compose.yml`.
3. Tag release: `git tag v1.0.0 && git push origin v1.0.0`. Package tự ghi tên repo của bạn (file `REPO`), nên `sync.sh` trên server tải từ đúng repo đó.

## CI/CD

- Push/PR vào `main` → **CI**: `bash -n`, ShellCheck, validate Caddyfile + compose, đóng gói, rồi chạy thử package thật: start → HTTPS → `add-site` → `remove-site` → `sync` → backup → xoá volume → restore → kiểm tra đúng cert cũ → stop.
- Push tag `v*` (semver, commit phải nằm trên `main`) → **Release**: chạy CI rồi tạo GitHub Release kèm `caddy-sitekit-<tag>.tar.gz` + `.sha256`.
- **Dependabot** mở PR hằng tuần khi có bản Caddy hoặc GitHub Action mới.
- Deploy lên server làm bằng tay (`sync.sh`).

Package gồm `docker-compose.yml`, `.env.example`, `caddy/` (không có site), `scripts/`, `README.md`, `LICENSE`, `VERSION`, `REPO`, `.MANIFEST`. Đóng gói thử: `tools/package.sh`.

Cài đặt GitHub nên bật (làm 1 lần, bằng tay):
1. **Branch ruleset** cho `main`: Require a pull request, Require status checks (`lint`, `package`), Block force pushes.
2. **Tag ruleset** cho `v*`: Restrict creations / updates / deletions.
3. **Dependabot version updates** (Settings → Code security).

## So với các lựa chọn khác

| | caddy-sitekit | [caddy-docker-proxy](https://github.com/lucaslorentz/caddy-docker-proxy) | Traefik / nginx-proxy |
|---|---|---|---|
| Cấu hình site | File Caddyfile, 1 lệnh `add-site.sh` | Label trong compose của từng app | Label / biến môi trường |
| Docker socket trong container public | **Không** | Bắt buộc | Cần khi dùng label |
| Validate + rollback khi đổi cấu hình | Có | Bỏ qua site lỗi | Tuỳ |
| Phát hành có version | Tarball + checksum | — | — |
| Thêm app không cần đụng proxy | Không (1 lệnh trên server) | **Có** | **Có** |

Chọn caddy-sitekit nếu muốn proxy tường minh, an toàn (không lộ Docker socket) và thêm app không thường xuyên. Chọn công cụ dùng label nếu muốn mỗi app tự khai báo route.

## Vận hành dài hạn

**Backup chứng chỉ (tuỳ chọn).** Mất volume `caddy_data` thì Caddy tự xin lại cert (còn xa giới hạn 50 cert/tuần/domain của Let's Encrypt), nên không cần backup định kỳ. Khi **chuyển VM**: `backup.sh` ở VM cũ → chép file sang → `restore.sh <file>` ở VM mới **trước** khi trỏ DNS. File backup chứa private key: quyền 600, đừng commit.

**Site và `.env` chỉ nằm trên server**, nên hãy bật backup cho cả VM (VD Oracle: Boot Volume → Backup Policy, Always Free có 5 bản). Mỗi lần `sync.sh` cũng lưu `caddy/` (gồm site) vào `.backup/`.

**Nâng cấp Caddy.** Image pin trong `docker-compose.yml` (VD `caddy:2.11.9`). Flow: Dependabot PR → CI → merge → tag release → `sync.sh`. Image đổi nên container được tạo lại, mất kết nối vài giây.

**Giám sát.** Dùng dịch vụ bên ngoài VM (UptimeRobot, Uptime Kuma ở máy khác): monitor HTTP(s) từng site, bật cảnh báo **SSL certificate expiry** (VD trước 14 ngày; Caddy gia hạn trước ~30 ngày nên cảnh báo kêu nghĩa là gia hạn đang lỗi).

## Ghi chú Rocky Linux / Oracle Cloud

- Hai lớp firewall đều phải mở 80/443: VCN Security List/NSG **và** `firewalld` trên VM.
- SELinux enforcing: bind mount cần option `z` (`./caddy:/etc/caddy:ro,z`, đã có sẵn). App của bạn bind mount thư mục host cũng phải thêm.
- Ampere A1 (Always Free) là **arm64**: image app phải có bản arm64.

## Phát triển và test local

```bash
cp .env.example .env && sed -i '' 's/^DOMAIN=.*/DOMAIN=localhost/' .env   # macOS; Linux bỏ ''
./scripts/start.sh
docker compose -f examples/whoami/docker-compose.yml up -d
./scripts/add-site.sh whoami 80
curl -k https://whoami.localhost
```

## Cấu trúc

- `caddy/Caddyfile`: cấu hình chung, import `snippets/` rồi `sites/`
- `caddy/snippets/`: đoạn cấu hình dùng lại (`common`: nén, security headers, log; `admin_auth`: basic auth)
- `caddy/sites/`: mỗi site một file `*.caddy`, **chỉ trên server** (gitignore, không vào package)
- `scripts/`: script vận hành (vào package)
- `examples/whoami/`: app demo + file site mẫu, dùng cho test
- `tools/package.sh`: đóng gói; `.github/`: CI, Release, Dependabot

## Lưu ý

- `docker compose down -v` xoá volume chứng chỉ. Xoá đi xoá lại nhiều lần trong tuần có thể đụng giới hạn 5 cert trùng tên/tuần.
- Log container giới hạn 5 × 10 MB.
- Bảo vệ site bằng mật khẩu: tạo hash bằng `docker exec -it caddy caddy hash-password`, dán vào `caddy/snippets/auth.caddy`, rồi thêm `import admin_auth` vào file site.

## License

[MIT](LICENSE) © 2026 Kei Bui
