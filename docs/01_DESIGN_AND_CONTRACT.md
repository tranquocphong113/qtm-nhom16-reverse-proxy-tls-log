# 01. Đề Cương, Thiết Kế Kiến Trúc & Hợp Đồng Giao Tiếp (Infra Contract)

## 1. Phiếu Đề Xuất Đề Tài (Theo Mục 7 — DETAI QTM HKI2627)

| Mục | Nội dung |
| :--- | :--- |
| **Mã đề tài / Tên rút gọn** | Đề tài 16 — Reverse Proxy Linux đa dịch vụ với TLS và nhật ký tập trung |
| **Thành viên và vai trò** | TV 1 — Trần Quốc Phong (`075206006144`, Leader): Kiến trúc, Nginx, Bàn giao; TV 2 — Võ Khánh Phương (`080206013966`, `phuongvo220706@gmail.com`): Backend, TLS/CA, Firewall, Script; TV 3 — Khiếu Hữu Trung Kiên (`034206001112`, `khieutrungkien1807@gmail.com`): Logging (Loki/Grafana), Test Matrix, Runbook |
| **Bối cảnh & Vấn đề** | Doanh nghiệp vận hành nhiều ứng dụng web nội bộ gặp khó khăn khi quản lý chứng chỉ TLS rời rạc, lộ trực tiếp máy chủ backend và thiếu nhật ký tập trung để truy vết sự cố/độ trễ. |
| **Phạm vi tối thiểu cam kết** | 1 Nginx Reverse Proxy + 2 Backend web cô lập bằng `ufw` + Internal CA (TLS 1.2/1.3, redirect HTTPS, security headers) + Rate limiting + Failover/health check + Grafana Loki Dashboard (RED) + Script auto-rollback + Test Matrix có `E01..En`. |
| **Topology & Tài nguyên VM** | Mạng LAB cô lập (`192.168.56.0/24`): `proxy-01` (1 GB RAM), `backend-01` (512 MB–1 GB), `backend-02` (512 MB–1 GB), `log-01` (2 GB RAM, Docker Loki+Grafana), `client-01` (máy host hoặc VM nhẹ). |
| **Các mốc tuần (1 tháng)** | T1: Thiết kế + VM + NTP + Backend; T2: Nginx đa dịch vụ + TLS + Firewall + Script; T3: Loki/Grafana RED + Fault Injection + Test Matrix; T4: Báo cáo + Slide UTH + Video demo + Bàn giao. |
| **Ba rủi ro lớn nhất** | (1) Lộ private key lên Git; (2) Lệch đồng hồ giữa các VM làm sai timeline log; (3) Hỏng cấu hình Nginx hoặc VM trước giờ demo (giảm thiểu bằng `deploy_nginx.sh` + Snapshot sạch). |
| **Kịch bản kiểm thử chính** | Route đa dịch vụ HTTPS; Redirect HTTP; Chặn truy cập thẳng Backend; Rate limit `429` không ảnh hưởng lưu lượng hợp lệ; Tắt `backend-01` kiểm tra failover; Truy vết `X-Request-ID` trên Loki; Rollback cấu hình lỗi. |
| **Công cụ dự kiến** | Ubuntu Server 22.04/24.04 LTS, Nginx, OpenSSL, UFW, Chrony/NTP, Docker Compose, Grafana Loki, Promtail, Rsyslog, `curl`, `ab`/`wrk`, Git. |
| **Xác nhận an toàn** | Chỉ thực nghiệm trong mạng LAB cô lập; không quét/tạo tải ra Internet; không tắt firewall; không lưu secret thật trong repo/báo cáo; luôn chụp snapshot trước fault injection. |

---

## 2. Quy Hoạch IP, DNS & Port (Hợp Đồng Chung Cho 3 Thành Viên)

> **Lưu ý:** Thay đổi subnet `192.168.56.0/24` nếu mạng Host-Only của nhóm dùng dải khác, sau đó cập nhật đồng bộ tại file này.

| Hostname | Vai trò | IP Tĩnh | Port mở (Inbound) | Nguồn được phép (UFW) |
| :--- | :--- | :--- | :--- | :--- |
| `proxy-01` | Nginx Reverse Proxy + TLS + Promtail | `192.168.56.10` | `22/tcp`, `80/tcp`, `443/tcp` | `192.168.56.0/24` |
| `backend-01` | Backend Web Node 1 (`app1`) | `192.168.56.11` | `22/tcp`, `8081/tcp` | SSH: Admin; `8081`: **CHỈ `192.168.56.10`** |
| `backend-02` | Backend Web Node 2 (`app1` failover + `app2`) | `192.168.56.12` | `22/tcp`, `8081/tcp`, `8082/tcp` | SSH: Admin; `8081/8082`: **CHỈ `192.168.56.10`** |
| `log-01` | Centralized Logging (Loki + Grafana + Rsyslog) | `192.168.56.20` | `22/tcp`, `3000/tcp` (Grafana), `3100/tcp` (Loki), `514/tcp` | `3100/514`: chỉ từ `proxy-01` & `backend-*` |
| `client-01` | Máy kiểm thử (Browser, `curl`, `ab`/`wrk`) | `192.168.56.100` | N/A | N/A |

### Tên miền nội bộ (DNS / `/etc/hosts` trên `client-01`)
- `app1.lab.local` → `192.168.56.10` (Load balancing giữa `backend-01:8081` & `backend-02:8081`; có path `/health` và `/api`)
- `app2.lab.local` → `192.168.56.10` (Định tuyến tới `backend-02:8082`)
- `logs.lab.local` → `192.168.56.20` (hoặc qua Proxy tới `192.168.56.20:3000`)

---

## 3. Hợp Đồng Header & Nhật Ký JSON (Log Contract)

### Header chuyển tiếp từ Proxy xuống Backend
- `X-Request-ID`: `$request_id` (Correlation ID duy nhất cho mỗi request, trả về cả phía client để dễ đối chiếu sự cố)
- `X-Real-IP`: `$remote_addr`
- `X-Forwarded-For`: `$proxy_add_x_forwarded_for`
- `X-Forwarded-Proto`: `$scheme`

### Schema JSON Access Log của Nginx (để Grafana Loki tính chỉ số RED)
Mỗi dòng log tại `/var/log/nginx/access_json.log` tuân theo cấu trúc:
```json
{
  "time": "2027-01-15T09:00:00+07:00",
  "request_id": "a1b2c3d4e5f6...",
  "remote_addr": "192.168.56.100",
  "host": "app1.lab.local",
  "method": "GET",
  "uri": "/api/status",
  "status": 200,
  "bytes_sent": 512,
  "request_time": 0.012,
  "upstream_addr": "192.168.56.11:8081",
  "upstream_status": "200",
  "upstream_response_time": "0.010",
  "ssl_protocol": "TLSv1.3",
  "ssl_cipher": "TLS_AES_256_GCM_SHA384"
}
```
- **R (Rate):** `sum by (host) (rate({job="nginx_access"} | json [1m]))`
- **E (Errors):** Tỷ lệ `status >= 400` trên tổng request
- **D (Duration):** Phân vị p50 / p95 của trường `request_time`

---

## 4. Ma Trận Tài Khoản – Nhóm – Quyền (Least Privilege)

| Tài khoản | Máy áp dụng | Quyền hạn | Ghi chú bảo mật |
| :--- | :--- | :--- | :--- |
| `adminops` | Tất cả VM | Nhóm `sudo` có giới hạn | Đăng nhập bằng SSH Key, tắt `PermitRootLogin` |
| `www-data` | `proxy-01` | Worker Nginx (không login shell) | Chỉ đọc config & chứng chỉ công khai; **không sở hữu** private key |
| `root` | `proxy-01` | Sở hữu `/etc/nginx/ssl/*.key` (`chmod 600`) | Master process đọc key khi khởi động, không SSH trực tiếp |
| `promtail` | `proxy-01`, `backend-*` | Nhóm `adm` (chỉ đọc `/var/log/nginx/`) | Không có quyền `sudo` hay sửa file log |

---

## 5. Sơ Đồ Kiến Trúc, Luồng Dữ Liệu & Dependency Map

> Xem bản vẽ vector chất lượng cao để chèn vào Slide/Báo cáo tại [`evidence/architecture_topology.svg`](../evidence/architecture_topology.svg).

### 5.1. Sơ đồ Logic & Luồng Request (Isolated LAB `192.168.56.0/24`)
```mermaid
flowchart LR
    C["client-01\n192.168.56.100\n(Root CA + curl/ab)"]
    P["proxy-01 (Nginx)\n192.168.56.10\n80->443 TLS 1.2/1.3\nRate Limit + X-Request-ID"]
    B1["backend-01\n192.168.56.11\napp1 :8081\nUFW: ONLY .10"]
    B2["backend-02\n192.168.56.12\napp1 :8081 | app2 :8082\nUFW: ONLY .10"]
    L["log-01\n192.168.56.20\nLoki :3100 + Grafana :3000\n(Dashboard RED)"]

    C -- "HTTPS :443 (SNI)\nHTTP :80 -> 301" --> P
    C -. "Direct :8081/:8082\nBLOCKED by UFW" .-> B1
    P -- "HTTP :8081 (LB + Failover)\n+ X-Request-ID" --> B1
    P -- "HTTP :8081 / :8082\n+ X-Request-ID" --> B2
    P -- "Promtail JSON Log\nTCP :3100" --> L
    B1 -- "System/App Log" --> L
    B2 -- "System/App Log" --> L
```

### 5.2. Bản Đồ Phụ Thuộc Dịch Vụ (Dependency Map)

| Thành phần | Phụ thuộc trực tiếp vào | Tác động nếu thành phần phụ thuộc lỗi | Biện pháp giảm thiểu |
| :--- | :--- | :--- | :--- |
| **`proxy-01` (Nginx)** | Chứng chỉ TLS (`/etc/nginx/ssl/lab.crt`, `lab.key`), DNS/hosts, `ufw` | Mất điểm vào HTTPS toàn hệ thống | `scripts/deploy_nginx.sh` kiểm tra `nginx -t` + auto-rollback từ `/var/backups/nginx/` |
| **`app1.lab.local`** | `proxy-01` → `backend-01:8081` & `backend-02:8081` | Nếu 1 node lỗi: tự chuyển mạch; nếu cả 2 lỗi: trả trang `503` kiểm soát | `max_fails=2 fail_timeout=15s` + `proxy_next_upstream` |
| **`app2.lab.local`** | `proxy-01` → `backend-02:8082` | Trả `502/503` kèm mã `X-Request-ID` | Giám sát Error Rate trên Grafana + Runbook 2 |
| **Dashboard RED (Loki)** | `access_json.log`, `promtail`, kết nối tới `log-01:3100`, **NTP (`chrony`)** | Mất log realtime hoặc lệch timeline điều tra sự cố | Bật `chrony` trên 4 VM + giữ log cục bộ xoay vòng bằng `logrotate` |
| **Xác thực TLS phía Client** | File `ca.crt` (Internal Root CA) & khớp SAN | Trình duyệt/curl báo lỗi untrusted certificate | Phân phối `ca.crt` vào Trusted Root Store của `client-01` |

---

## 6. Lập Luận Lựa Chọn Công Nghệ (Technology Decisions)

| Hạng mục | Công nghệ chọn | Phương án thay thế | Lý do lựa chọn cho mô hình LAB Nhóm 16 |
| :--- | :--- | :--- | :--- |
| **Reverse Proxy** | **Nginx** | Apache HTTP Server / HAProxy | Kiến trúc event-driven nhẹ RAM, cấu hình virtual host + path routing + passive health check + `limit_req_zone` + JSON log có `$request_id` gọn và chuẩn thực tế sản xuất. |
| **TLS / PKI** | **Internal CA (OpenSSL + SAN)** | Let's Encrypt (ACME) / Self-signed rời | Mạng LAB cô lập không có domain public/IP tĩnh nên không dùng ACME public; Internal CA cho phép chứng minh **trust chain** đầy đủ (ổ khóa xanh) thay vì tự ký cảnh báo đỏ. |
| **Nhật ký tập trung** | **Grafana Loki + Promtail (+ Rsyslog)** | ELK / OpenSearch Stack | Loki chỉ lập chỉ mục theo label nên tiêu tốn RAM thấp hơn nhiều so với Elasticsearch, chạy mượt trên VM 2 GB RAM nhưng vẫn truy vấn LogQL vẽ Dashboard **RED** trực quan. |
| **Firewall** | **UFW (Ubuntu)** | `iptables` thuần | Quản lý luật tường lửa rõ ràng, ít sai sót cú pháp và dễ chụp bằng chứng `ufw status verbose` đối chiếu trước–sau. |

---

## 7. Đánh Giá Rủi Ro & Phương Án Giảm Thiểu (Risk Register)

| Mã | Rủi ro | Mức độ | Biện pháp phòng ngừa & Xử lý |
| :--- | :--- | :---: | :--- |
| **RK01** | Lộ private key (`*.key`) hoặc mật khẩu Grafana (`.env`) lên GitHub/báo cáo (điểm liệt Mục 5.1) | **Cao** | `.gitignore` chặn tuyệt đối `*.key`, `.env`; `chmod 600` trên `proxy-01`; TV 2 rà soát toàn bộ repo trước khi đóng gói. |
| **RK02** | Lệch thời gian giữa các VM làm sai lệch timeline truy vết `X-Request-ID` | **Trung bình** | Bật `chrony`/`systemd-timesyncd` đồng bộ NTP trên cả 4 VM ngay Tuần 1; kiểm tra `timedatectl status` trước mỗi đợt test. |
| **RK03** | Hỏng cấu hình Nginx hoặc hỏng VM ngay trước buổi bảo vệ | **Trung bình** | Luôn deploy qua `scripts/deploy_nginx.sh` (auto-rollback); chụp Snapshot sạch tại các mốc Tuần 1, 2, 3, 4; quay sẵn video demo dự phòng. |

