# proxy-service

Caddy reverse proxy chạy trên Docker. Tự động cấp HTTPS cho từng subdomain và chuyển request tới các app Docker khác qua network dùng chung `proxy`.

```
Internet ──443──> caddy ──(network "proxy")──> app1, app2, ...
```

## Cài đặt lần đầu (trên server Oracle)

1. Oracle Console → VCN → Security List: thêm Ingress Rule `0.0.0.0/0`, TCP 80 và 443 (thêm UDP 443 nếu muốn dùng HTTP/3).
2. DNS: tạo bản ghi `A @` và `A *` trỏ về IP public (nên dùng Reserved IP).
3. Trên server (Rocky Linux):
   ```bash
   ./scripts/setup-oracle.sh      # mở firewalld, cài Docker, tạo network proxy
   cp .env.example .env && nano .env
   docker compose up -d
   ```
4. Test bằng app demo:
   ```bash
   docker compose -f examples/whoami/docker-compose.yml up -d
   curl https://whoami.<DOMAIN>
   ```

## Thêm app mới

1. Trong `docker-compose.yml` của app: cho app vào network `proxy` (external), **không** khai báo `ports`, đặt `container_name`. Xem mẫu ở `examples/whoami/`.
2. `./scripts/new-site.sh <subdomain> <container>:<port>`
3. `./scripts/reload.sh`

## Cấu trúc

- `caddy/Caddyfile`: cấu hình chung, import snippets và sites
- `caddy/snippets/`: đoạn cấu hình dùng lại (`common`, `admin_auth`)
- `caddy/sites/`: mỗi subdomain một file `*.caddy`
- `scripts/`: setup, reload, tạo site mới

## Lưu ý

- Volume `caddy_data` chứa chứng chỉ, cần backup và đừng xoá (nếu mất, Caddy phải xin lại và dễ đụng giới hạn của Let's Encrypt).
- Muốn bảo vệ một site bằng mật khẩu: tạo hash bằng `docker exec -it caddy caddy hash-password`, dán vào `caddy/snippets/auth.caddy`, rồi thêm `import admin_auth` vào file site đó.
