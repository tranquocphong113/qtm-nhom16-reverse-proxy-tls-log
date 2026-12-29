# 03. Runbook Vận Hành & Kế Hoạch Rollback

## Runbook 1: Triển khai & Rollback cấu hình Nginx (`proxy-01`)

- **Điều kiện kích hoạt:** Cần cập nhật routing, chứng chỉ TLS, rate limit hoặc security header trên `proxy-01`.
- **Tiền kiểm tra (Pre-checks):**
  1. Xác nhận đã tạo Snapshot VM (nếu thay đổi lớn).
  2. Kiểm tra dịch vụ hiện tại đang khỏe: `systemctl is-active nginx` và `curl -skI https://app1.lab.local | head -n 1`.
- **Thao tác triển khai an toàn:**
  ```bash
  sudo bash scripts/deploy_nginx.sh configs/nginx/sites-available/lab-services.conf
  ```
- **Kết quả mong đợi (Expected Result):** Backup tự động được tạo tại `/var/backups/nginx/<timestamp>/`, `nginx -t` trả về `syntax is ok`, dịch vụ reload không rớt kết nối, kiểm tra HTTPS trả về `200`.
- **Điểm dừng (Stop Condition):** `nginx -t` báo lỗi cú pháp HOẶC health check sau reload trả về mã khác `200/301`.
- **Quy trình Rollback:**
  - Tự động: `deploy_nginx.sh` tự khôi phục bản backup ngay khi `nginx -t` hoặc `systemctl reload nginx` thất bại.
  - Thủ công (nếu phát hiện lỗi logic sau khi reload):
    ```bash
    LATEST=$(ls -1dt /var/backups/nginx/* | head -n 1)
    sudo cp "$LATEST/lab-services.conf" /etc/nginx/sites-available/lab-services.conf
    sudo nginx -t && sudo systemctl reload nginx
    ```
- **Xác nhận hậu điều kiện:** Chạy `tests/run_verification.sh`, xác nhận toàn bộ test chính `PASS` và không có lỗi `5xx` mới trên Grafana Loki.
- **Escalation:** Nếu không thể khôi phục trong 5 phút, báo TV A (Proxy Lead) và khôi phục VM từ Snapshot sạch gần nhất.

---

## Runbook 2: Xử lý sự cố Backend ngừng hoạt động (`502 Bad Gateway` / Failover)

- **Điều kiện kích hoạt:** Dashboard Grafana RED báo Error Rate (`5xx`) tăng đột biến hoặc người dùng báo `502 Bad Gateway` kèm mã `X-Request-ID`.
- **Bước kiểm tra & khoanh vùng:**
  1. Trên Grafana Loki, lọc theo `request_id="<X-Request-ID>"` để xác định `upstream_addr` bị lỗi (ví dụ `192.168.56.11:8081`).
  2. Trên `proxy-01`, kiểm tra kết nối tới backend: `curl -Iv --max-time 3 http://192.168.56.11:8081/health`.
  3. Đăng nhập SSH vào backend lỗi, kiểm tra tiến trình & log: `systemctl status <service>` hoặc `docker ps -a`, `journalctl -xe -n 50`.
- **Thao tác khôi phục:**
  1. Khởi động lại dịch vụ backend (`sudo systemctl restart <service>` hoặc `docker compose up -d`).
  2. Nếu backend không thể lên ngay, xác nhận `backend-02` đang gánh tải bình thường (`upstream_addr="192.168.56.12:8081"` trên Loki).
- **Điểm dừng & Escalation:** Không tắt `ufw` để thử kết nối. Nếu dịch vụ crash lặp lại sau 2 lần restart, chuyển TV B (Backend Lead) kiểm tra tài nguyên đĩa/RAM (`df -h`, `free -m`) và log ứng dụng.
- **Xác nhận hậu điều kiện:** `curl -s http://192.168.56.11:8081/health` trả `200`, `proxy-01` tự động đưa node trở lại pool sau `fail_timeout=15s`, tỷ lệ lỗi trên Grafana về `0%`.
