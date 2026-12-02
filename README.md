# caddy-sitekit

Caddy reverse proxy chạy trên Docker. Tự động cấp HTTPS cho từng subdomain và chuyển request tới các app Docker khác qua network dùng chung `proxy`.

Đây là **template**: repo chỉ chứa cấu hình chung + script. Site (`caddy/sites/*.caddy`) **không commit lên git**, chỉ tồn tại trên server và được quản lý bằng `add-site.sh` / `remove-site.sh`.

```
Internet ──443──> caddy ──(network "proxy")──> app1, app2, ...
```

## Phát hành (CI/CD)

- Push/PR vào `main` → workflow **CI**: `bash -n`, ShellCheck, validate Caddyfile + compose, đóng gói, chạy thử package (start → HTTPS → sync → backup → xoá volume → restore → kiểm tra đúng cert cũ → stop).
- Push tag `v*` → workflow **Release**: chạy CI rồi tạo GitHub Release kèm `caddy-sitekit-<tag>.tar.gz` (+ `.sha256`).

```bash
git tag v1.0.0 && git push origin v1.0.0
```

- Dependabot (`.github/dependabot.yml`) mở PR hằng tuần khi có bản Caddy hoặc GitHub Action mới.

Package gồm `docker-compose.yml`, `.env.example`, `caddy/`, `scripts/`, `VERSION`, `REPO`, `.MANIFEST`. Đóng gói thử trên máy: `tools/package.sh`.

## Cài đặt lần đầu (trên server Oracle)

1. Oracle Console → VCN → Security List: thêm Ingress Rule `0.0.0.0/0`, TCP 80 và 443 (thêm UDP 443 nếu muốn dùng HTTP/3).
2. DNS: tạo bản ghi `A @` và `A *` trỏ về IP public (nên dùng Reserved IP).
3. Chuẩn bị server (Rocky Linux). Script setup server để riêng ngoài git (VD `local/setup-oracle.sh`, đã gitignore); server cần có:
   - firewalld mở `http`, `https`, `443/udp`
   - Docker CE + `docker-compose-plugin` (repo docker-ce CentOS), user thuộc group `docker`
   - `python3` (để `sync.sh` đọc thông tin release; Rocky có sẵn vì `dnf` dùng nó)
   - network `proxy`: `start.sh` tự tạo nếu chưa có
4. Đưa package lên server:
   ```bash
   # Repo public: tải thẳng trên server
   curl -fsSL --remote-name-all \
     https://github.com/<owner>/caddy-sitekit/releases/download/v1.0.0/caddy-sitekit-v1.0.0.tar.gz{,.sha256}
   sha256sum -c caddy-sitekit-v1.0.0.tar.gz.sha256

   # Repo private: tải bằng `gh` trên máy local rồi chép lên
   gh release download v1.0.0 -p 'caddy-sitekit-*'   # tarball + .sha256
   scp caddy-sitekit-v1.0.0.tar.gz* <server>:~

   # Trên server
   tar -xzf caddy-sitekit-v1.0.0.tar.gz && cd caddy-sitekit
   cp .env.example .env && nano .env
   ./scripts/start.sh
   ```
5. Cập nhật về sau bằng `./scripts/sync.sh`:
   - Repo **public**: không cần cấu hình gì.
   - Repo **private**: tạo GitHub **fine-grained PAT**, chỉ chọn repo này, quyền `Contents: Read-only`, rồi:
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
| `./scripts/add-site.sh <sub> <port\|container:port>` | Thêm site bằng 1 lệnh: tạo, validate, reload, kiểm tra truy cập |
| `./scripts/remove-site.sh <sub>` | Xoá site bằng 1 lệnh: xoá file rồi reload |
| `./scripts/update-domain.sh <domain> [email]` | Đổi domain gốc / email ACME: validate trước, tạo lại container (lỗi thì tự khôi phục), không cần reload |
| `./scripts/sync.sh [tag\|file.tar.gz]` | Cập nhật lên release mới nhất / tag / file có sẵn |
| `./scripts/backup.sh` | Backup chứng chỉ vào `cert-backups/` (dùng khi chuyển VM) |
| `./scripts/restore.sh <file>` | Khôi phục chứng chỉ (Caddy dừng vài giây) |

`sync.sh`: kiểm tra checksum `.sha256` (tải từ GitHub thì bắt buộc; truyền file thì kiểm tra nếu có `<file>.sha256` cạnh nó), validate cấu hình mới trước khi áp dụng (lỗi thì giữ nguyên bản cũ), backup bản cũ vào `.backup/` (giữ 5 bản), giữ `.env`, `.sync.env` và site tự tạo trên server, xoá file mà bản mới đã bỏ. Rollback: `./scripts/sync.sh <tag cũ>`.

## Backup chứng chỉ (tuỳ chọn)

Volume `caddy_data` chứa chứng chỉ, private key và ACME account. Mất nó cũng **không sao**: Caddy tự xin lại cert khi khởi động (vài giây tới 1 phút mỗi site, khi DNS đã trỏ đúng). Với vài chục subdomain thì còn xa giới hạn của Let's Encrypt (50 cert mới/tuần/domain), và nếu Let's Encrypt từ chối, Caddy tự chuyển sang ZeroSSL. Vì vậy **không cần backup định kỳ**.

Khi nào dùng `backup.sh` / `restore.sh`: **chuyển sang VM mới** mà không muốn chờ xin lại cert.
```bash
# VM cũ
./scripts/backup.sh                       # → cert-backups/caddy-data-<thời gian>.tar.gz
# chép file sang VM mới (đã cài package + .env), rồi:
./scripts/restore.sh caddy-data-....tar.gz   # chạy trước khi trỏ DNS sang
```
File backup chứa private key: quyền 600, đừng commit hay để chỗ công khai.

Lưới an toàn cho **cả VM** (volume Docker, `.env`, `.sync.env`, ...): bật **Backup Policy cho Boot Volume** trên OCI Console (Block Storage → Boot Volumes → Backup Policy). Always Free có 5 bản backup, không cần script.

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

1. Trong `docker-compose.yml` của app: cho app vào network `proxy` (external), **không** khai báo `ports`, đặt `container_name`, và giới hạn log (`logging.options.max-size`) như compose của Caddy. Xem mẫu ở `examples/whoami/` (compose + file site demo `whoami.caddy`, chỉ dùng để test, không vào package).
2. Thêm site bằng một lệnh trên server (site được giữ qua các lần sync):
   ```bash
   ./scripts/add-site.sh blog ghost:2368        # blog.<DOMAIN> → container ghost, port 2368
   ./scripts/add-site.sh blog 2368              # chỉ port → container trùng tên subdomain
   ./scripts/add-site.sh api.khac.com api:8080  # có dấu chấm → domain đầy đủ
   ```
   Script cảnh báo nếu container chưa có hoặc chưa vào network `proxy`; cấu hình lỗi thì tự xoá file vừa tạo. Chạy từ máy local: `ssh <server> '~/caddy-sitekit/scripts/add-site.sh blog ghost:2368'`.
3. Xoá: `./scripts/remove-site.sh blog`. Xem danh sách: `./scripts/status.sh`.

Site chỉ nằm trên server nên không có trong git: chúng được backup cùng `caddy/` mỗi lần `sync.sh` (`.backup/`) và nằm trong Boot Volume backup của OCI (xem phần Backup).

## Cấu trúc

- `caddy/Caddyfile`: cấu hình chung, import snippets và sites
- `caddy/snippets/`: đoạn cấu hình dùng lại (`common`, `admin_auth`)
- `caddy/sites/`: mỗi subdomain một file `*.caddy` — **chỉ trên server**, gitignore, không vào package
- `scripts/`: script vận hành (vào package)
- `tools/package.sh`: đóng gói; `.github/workflows/`: CI + Release

## Lưu ý

- Volume `caddy_data` chứa chứng chỉ: không nên xoá bừa (`docker compose down -v` sẽ xoá nó). Mất thì Caddy tự xin lại, nhưng xoá đi xoá lại nhiều lần trong tuần có thể đụng giới hạn 5 cert trùng tên/tuần.
- Log container giới hạn 5 × 10 MB (`logging` trong compose).
- Muốn bảo vệ một site bằng mật khẩu: tạo hash bằng `docker exec -it caddy caddy hash-password`, dán vào `caddy/snippets/auth.caddy`, rồi thêm `import admin_auth` vào file site đó.

## License

[MIT](LICENSE) © 2026 Kei Bui
