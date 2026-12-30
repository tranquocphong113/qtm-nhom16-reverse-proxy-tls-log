# QTM — Nhóm 16: Reverse Proxy Linux Đa Dịch Vụ với TLS và Nhật Ký Tập Trung

> **Học phần:** Quản trị mạng (`123005`, HKI 2026–2027 — UTH)  
> **Đề tài 16:** Reverse Proxy Linux đa dịch vụ với TLS và nhật ký tập trung *(Nhóm Linux & ứng dụng — Mức độ: Nâng cao)*  
> **Nhóm thực hiện:** Nhóm 16 (3 thành viên)

---

## 1. Mục Tiêu & Phạm Vi Hệ Thống

Xây dựng hạ tầng **Reverse Proxy Linux (Nginx)** làm điểm vào duy nhất cho nhiều dịch vụ web nội bộ trong mạng LAB cô lập:
- **Định tuyến đa dịch vụ** theo hostname (`app1.lab.local`, `app2.lab.local`) và path (`/api`, `/health`), tích hợp **Load Balancing & Health Check / Failover**.
- **Bảo mật kênh truyền & cô lập mạng:** Internal CA cấp chứng chỉ **TLS 1.2/1.3 (SAN)**, ép `HTTP → HTTPS`, Security Headers, Rate Limiting; Firewall (`ufw`) chặn truy cập trực tiếp từ Client tới Backend.
- **Nhật ký tập trung & Quan sát (Observability):** Nginx xuất **JSON log có Correlation ID (`X-Request-ID`)**, đẩy qua Promtail/rsyslog về **Grafana Loki** để trực quan hóa **chỉ số RED (Rate, Errors, Duration)**.
- **Vận hành an toàn:** Script deploy cấu hình có guardrail (`nginx -t`) và **auto-rollback**, kèm Test Matrix, minh chứng trước–sau (`E01..En`) và Runbook.

---

## 2. Phân Công 3 Thành Viên (Gộp vai trò D vào TV 1 & TV 3)

| Thành viên | Họ tên, MSSV & Email | Nhánh Git | Thư mục sở hữu | Nhiệm vụ chính |
| :--- | :--- | :--- | :--- | :--- |
| **TV 1 (Leader)** | Trần Quốc Phong (`075206006144` — `phongtq063@gmail.com`) | `main`, `feat/tv1-proxy` | `docs/01_*`, `configs/nginx/` | Thiết kế Topology/IP/DNS, cấu hình Nginx Reverse Proxy, Load Balancing/Failover, Báo cáo lý thuyết & Bàn giao |
| **TV 2** | Võ Khánh Phương (`080206013966` — `phuongvo220706@gmail.com`) | `feat/tv2-tls-backend` | `configs/backends/`, `configs/firewall/`, `scripts/` | Dựng 2 Backend, Firewall `ufw`, Internal CA & TLS hardening, script `deploy_nginx.sh` (auto-rollback) & kiểm soát secret |
| **TV 3** | Khiếu Hữu Trung Kiên (`034206001112` — `khieutrungkien1807@gmail.com`) | `feat/tv3-logging-qa` | `configs/logging/`, `docs/02_*`, `docs/03_*`, `tests/` | Dựng Grafana Loki + Promtail/rsyslog, Dashboard RED, Test Matrix (`E01..E09`), Fault Injection & Runbook |

---

## 3. Cấu Trúc Thư Mục

```text
qtm-nhom16-reverse-proxy-tls-log/
├── .gitignore                      # Chặn tuyệt đối *.key, *.env, file VM/log nặng
├── README.md                       # Tài liệu tổng quan & hướng dẫn tái lập
├── docs/
│   ├── 01_DESIGN_AND_CONTRACT.md   # Phiếu đề xuất, Topology, IP/DNS/Port, JSON Log Contract
│   ├── 02_TEST_MATRIX.md           # Ma trận kiểm thử (Yêu cầu -> TC -> E01..En -> Pass/Fail)
│   └── 03_RUNBOOK_AND_ROLLBACK.md  # Quy trình xử lý sự cố (502/failover/rate-limit) & Rollback
├── configs/
│   ├── nginx/                      # nginx.conf & sites-available/lab-services.conf
│   ├── firewall/                   # Rule ufw chuẩn cho proxy-01 và backend-01/02
│   └── logging/                    # Docker Compose (Loki + Grafana) & promtail-config.yml
├── scripts/
│   ├── deploy_nginx.sh             # Guardrail: backup -> nginx -t -> reload -> auto-rollback
│   └── gen_internal_ca.sh          # Tạo Internal CA & chứng chỉ SAN (chmod 600 private key)
├── tests/
│   └── run_verification.sh         # Kiểm thử tự động (curl/openssl) sinh kết quả Pass/Fail
└── evidence/                       # Sơ đồ & log trích xuất gọn (ảnh gốc/video lưu Google Drive)
```

---

## 4. Quy Tắc Làm Việc Git & An Toàn Bắt Buộc

1. **Không commit trực tiếp vào `main`** sau tuần 1: làm trên nhánh cá nhân (`feat/tv1-...`, `feat/tv2-...`, `feat/tv3-...`) và mở Pull Request để thành viên khác review.
2. **Tuyệt đối không push bí mật:** Luôn chạy `git status` trước khi commit; không đưa `*.key`, mật khẩu, token hay file VM lên Git.
3. **Không tắt Firewall để sửa lỗi:** Mọi lỗi kết nối phải kiểm tra bằng `ufw status`, `ss -tulpn`, `curl -Iv` và log.
4. **Đồng bộ thời gian (NTP):** Đảm bảo `chrony`/`systemd-timesyncd` hoạt động trên tất cả các VM trước khi thu thập minh chứng `E01..En`.

---

## 5. Quy Trình Tái Lập Nhanh (Quickstart)

1. Dựng các VM theo bảng IP trong [`docs/01_DESIGN_AND_CONTRACT.md`](docs/01_DESIGN_AND_CONTRACT.md) và bật NTP.
2. Trên `backend-01`, `backend-02`: chạy dịch vụ web cổng `8081/8082` và áp dụng tường lửa trong [`configs/firewall/ufw-rules.sh`](configs/firewall/ufw-rules.sh).
3. Trên `proxy-01`: chạy [`scripts/gen_internal_ca.sh`](scripts/gen_internal_ca.sh) để tạo chứng chỉ TLS nội bộ, sau đó triển khai cấu hình Nginx bằng [`scripts/deploy_nginx.sh`](scripts/deploy_nginx.sh).
4. Trên `log-01`: chạy `docker compose -f configs/logging/docker-compose.yml up -d` để khởi động **Grafana + Loki**.
5. Trên `client-01`: cài đặt file `ca.crt` vào Trusted Root CA và chạy [`tests/run_verification.sh`](tests/run_verification.sh) để kiểm chứng hệ thống.

---

## 6. Quy Cách Nộp Bài LMS (Hạn: 17/02/2027 — 02:09)

- **File nộp chính:** Slide PowerPoint sử dụng `UTH-Slide-Theme.thmx`, đặt tên `Nhom16_ReverseProxyLinuxDaDichVuTLSLog.pptx`.
- **Liên kết trong Slide Bàn giao:** Đính kèm link & QR trỏ tới **GitHub Repo này** và **Thư mục Google Drive** (chứa ảnh minh chứng gốc `E01..En`, log gốc và video demo dự phòng).
