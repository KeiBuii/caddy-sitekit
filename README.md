# proxy-service

Caddy reverse proxy chạy trên Docker. Tự động cấp HTTPS cho từng subdomain và chuyển request tới các app Docker khác qua network dùng chung `proxy`.

```
Internet ──443──> caddy ──(network "proxy")──> app1, app2, ...
```

## Phát hành (CI/CD)

- Push/PR vào `main` → workflow **CI**: `bash -n`, ShellCheck, validate Caddyfile + compose, đóng gói, chạy thử package (start → HTTPS → sync → backup → xoá volume → restore → kiểm tra đúng cert cũ → stop).
- Push tag `v*` → workflow **Release**: chạy CI rồi tạo GitHub Release kèm `proxy-service-<tag>.tar.gz` (+ `.sha256`).

```bash
git tag v1.0.0 && git push origin v1.0.0
```

- Dependabot (`.github/dependabot.yml`) mở PR hằng tuần khi có bản Caddy hoặc GitHub Action mới.

Package gồm `docker-compose.yml`, `.env.example`, `caddy/`, `scripts/` (trừ `setup-oracle.sh`), `VERSION`, `REPO`, `.MANIFEST`. Đóng gói thử trên máy: `tools/package.sh`.

## Cài đặt lần đầu (trên server Oracle)

1. Oracle Console → VCN → Security List: thêm Ingress Rule `0.0.0.0/0`, TCP 80 và 443 (thêm UDP 443 nếu muốn dùng HTTP/3).
2. DNS: tạo bản ghi `A @` và `A *` trỏ về IP public (nên dùng Reserved IP).
3. Chuẩn bị server (Rocky Linux) — `setup-oracle.sh` **không có trong package**, lấy từ repo:
   ```bash
   # trên máy local
   scp scripts/setup-oracle.sh <server>:~ && ssh <server> ./setup-oracle.sh
   ssh <server> sudo dnf -y install jq   # sync.sh cần jq
   ```
4. Đưa package lên server (repo private nên tải bằng `gh` trên máy local):
   ```bash
   gh release download v1.0.0 -p 'proxy-service-*'   # tarball + .sha256
   scp proxy-service-v1.0.0.tar.gz* <server>:~
   ssh <server>
   tar -xzf proxy-service-v1.0.0.tar.gz && cd proxy-service
   cp .env.example .env && nano .env
   ./scripts/start.sh
   ```
5. (Tuỳ chọn) Để server tự tải bản mới bằng `./scripts/sync.sh`: tạo GitHub **fine-grained PAT**, chỉ chọn repo này, quyền `Contents: Read-only`, rồi:
   ```bash
   printf 'GH_TOKEN=github_pat_xxx\n' > .sync.env && chmod 600 .sync.env
   ```

## Vận hành (trong thư mục package trên server)

| Lệnh | Việc làm |
|---|---|
| `./scripts/start.sh` | Khởi động (tạo network `proxy` nếu thiếu) |
| `./scripts/stop.sh` | Dừng, giữ chứng chỉ |
| `./scripts/restart.sh` | Tạo lại container, đọc lại `.env` (mất kết nối vài giây) |
| `./scripts/reload.sh` | Validate + reload `caddy/`, không downtime |
| `./scripts/status.sh` | Phiên bản, trạng thái, danh sách site |
| `./scripts/logs.sh [n]` | Xem log |
| `./scripts/new-site.sh <sub> <container:port>` | Thêm site (rồi `reload.sh`) |
| `./scripts/remove-site.sh <sub>` | Xoá site (rồi `reload.sh`) |
| `./scripts/update-domain.sh <domain> [email]` | Đổi domain gốc / email ACME rồi restart |
| `./scripts/sync.sh [tag\|file.tar.gz]` | Cập nhật lên release mới nhất / tag / file có sẵn |
| `./scripts/backup.sh` | Backup chứng chỉ vào `cert-backups/` (giữ 14 bản) |
| `./scripts/restore.sh <file>` | Khôi phục chứng chỉ (Caddy dừng vài giây) |

`sync.sh`: kiểm tra checksum `.sha256` (tải từ GitHub thì bắt buộc; truyền file thì kiểm tra nếu có `<file>.sha256` cạnh nó), validate cấu hình mới trước khi áp dụng (lỗi thì giữ nguyên bản cũ), backup bản cũ vào `.backup/` (giữ 5 bản), giữ `.env`, `.sync.env` và site tự tạo trên server, xoá file mà bản mới đã bỏ. Rollback: `./scripts/sync.sh <tag cũ>`.

## Backup chứng chỉ

Volume `caddy_data` chứa chứng chỉ, private key và ACME account. Mất nó thì Caddy phải xin lại toàn bộ cert (dễ đụng rate limit của Let's Encrypt).

1. Backup hằng ngày bằng cron trên server (`crontab -e`):
   ```
   0 3 * * * $HOME/proxy-service/scripts/backup.sh >> $HOME/proxy-service/cert-backups/backup.log 2>&1
   ```
2. **Chép ra ngoài VM**, vì backup nằm trên cùng VM thì mất VM là mất luôn. Chọn một:
   - Kéo về máy local: `scp '<server>:proxy-service/cert-backups/*.tar.gz' ~/backups/proxy/`
   - Đẩy lên OCI Object Storage (Always Free 20 GB) bằng `rclone copy` trong cùng cron.
3. Dựng VM mới: cài như phần trên, chép file backup lên, `./scripts/restore.sh <file>` **trước** khi trỏ DNS sang.

File backup chứa private key: quyền 600, đừng commit hay để chỗ công khai.

## Nâng cấp Caddy

Image được pin trong `docker-compose.yml` (VD `caddy:2.11.9`). Flow: Dependabot mở PR → CI test bản mới → merge → tag release → `sync.sh` trên server. Image đổi nên container được tạo lại, mất kết nối vài giây.

## Cài đặt trên GitHub (làm 1 lần, bằng tay)

1. **Branch ruleset cho `main`** (Settings → Rules → Rulesets → New branch ruleset): Require a pull request, Require status checks (`lint`, `package`), Block force pushes.
2. **Tag ruleset** cho pattern `v*`: Restrict creations / updates / deletions, chỉ bạn được bypass.
3. Settings → Code security: bật **Dependabot version updates** (file cấu hình đã có).

## Giám sát

Dùng dịch vụ **bên ngoài VM** (VM chết thì monitor trên VM cũng chết): UptimeRobot (free) hoặc Uptime Kuma ở máy khác.
- Mỗi site: monitor HTTP(s), kỳ vọng 2xx/3xx, chu kỳ 5 phút.
- Bật cảnh báo **SSL certificate expiry** (VD trước 14 ngày). Caddy tự gia hạn trước ~30 ngày, nên cảnh báo này kêu nghĩa là gia hạn đang lỗi.
- Kênh báo: email, Telegram.

## Thêm app mới

1. Trong `docker-compose.yml` của app: cho app vào network `proxy` (external), **không** khai báo `ports`, đặt `container_name`, và giới hạn log (`logging.options.max-size`) như compose của Caddy. Xem mẫu ở `examples/whoami/`.
2. Lâu dài: thêm `caddy/sites/<sub>.caddy` vào repo (`./scripts/new-site.sh <sub> <container>:<port>`), release, rồi `sync.sh` trên server.
   Nhanh: chạy `new-site.sh` + `reload.sh` thẳng trên server (site này được giữ qua các lần sync).

## Cấu trúc

- `caddy/Caddyfile`: cấu hình chung, import snippets và sites
- `caddy/snippets/`: đoạn cấu hình dùng lại (`common`, `admin_auth`)
- `caddy/sites/`: mỗi subdomain một file `*.caddy`
- `scripts/`: script vận hành (vào package) + `setup-oracle.sh` (không vào package)
- `tools/package.sh`: đóng gói; `.github/workflows/`: CI + Release

## Lưu ý

- Volume `caddy_data` chứa chứng chỉ: đừng xoá (`docker compose down -v` sẽ xoá nó), backup như phần trên.
- Log container giới hạn 5 × 10 MB (`logging` trong compose).
- Muốn bảo vệ một site bằng mật khẩu: tạo hash bằng `docker exec -it caddy caddy hash-password`, dán vào `caddy/snippets/auth.caddy`, rồi thêm `import admin_auth` vào file site đó.
