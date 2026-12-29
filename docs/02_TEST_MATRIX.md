# 02. Ma Trận Kiểm Thử & Truy Vết Minh Chứng (Test Matrix)

> **Quy ước minh chứng (Mục 2.1):** Mỗi minh chứng mang mã `E01, E02...`, ghi rõ thời gian (đã đồng bộ NTP), nguồn tạo, trạng thái **Trước → Thao tác → Sau** và tiêu chí xác nhận độc lập.

| Mã TC | Yêu cầu liên kết | Loại kiểm thử | Dữ liệu đầu vào / Lệnh kiểm thử | Kết quả mong đợi (Expected) | Kết quả thực tế (Actual) | Mã minh chứng | Trạng thái |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **TC01** | Route đa dịch vụ theo Hostname & Path | Positive | `curl -s https://app1.lab.local`, `https://app1.lab.local/api`, `https://app2.lab.local` | HTTP `200`, nội dung đúng từng backend, có header `X-Request-ID` | `[Điền kết quả]` | `E01` | `PENDING` |
| **TC02** | Cô lập Backend (Firewall Segmentation) | Negative | Từ `client-01`: `curl -m 3 http://192.168.56.11:8081` & `:8082` | Kết nối bị chặn (Timeout / Dropped bởi `ufw`); từ `proxy-01` vẫn gọi được | `[Điền kết quả]` | `E02` | `PENDING` |
| **TC03** | Ép chuyển hướng HTTP → HTTPS | Positive | `curl -I http://app1.lab.local` | Trả `301 Moved Permanently` với `Location: https://app1.lab.local/` | `[Điền kết quả]` | `E03` | `PENDING` |
| **TC04** | Bảo mật TLS 1.2/1.3 & Security Headers | Security | `openssl s_client -connect app1.lab.local:443 -servername app1.lab.local`; `curl -I https://app1.lab.local` | Giao thức TLS 1.2/1.3, chứng chỉ SAN khớp, có `Strict-Transport-Security`, `X-Content-Type-Options`, `X-Frame-Options`, ẩn `Server` version | `[Điền kết quả]` | `E04` | `PENDING` |
| **TC05** | Rate Limit (lưu lượng hợp lệ vs vượt ngưỡng) | Positive + Negative | Tải nhẹ hợp lệ (`ab -n 20 -c 2`) vs gửi liên tục vượt ngưỡng (`ab -n 100 -c 20`) | Tải hợp lệ 100% `200`; vượt ngưỡng trả `429 Too Many Requests` và ghi log | `[Điền kết quả]` | `E05` | `PENDING` |
| **TC06** | Fault Injection: Tắt 1 Backend (Failover) | Failure | Dừng dịch vụ trên `backend-01`, tiếp tục gọi `https://app1.lab.local` | Nginx chuyển lưu lượng sang `backend-02`, client vẫn nhận `200`; log ghi nhận `upstream_addr` đổi | `[Điền kết quả]` | `E06` | `PENDING` |
| **TC07** | Fault Injection: Tắt toàn bộ Backend (`502`) | Failure | Dừng cả `backend-01` & `backend-02`, gọi `https://app1.lab.local` | Hiển thị trang lỗi kiểm soát `502/503`, không lộ stack trace; Grafana RED tăng Error Rate realtime | `[Điền kết quả]` | `E07` | `PENDING` |
| **TC08** | Truy vết tập trung bằng Correlation ID | Observability | Lấy `X-Request-ID` từ response lỗi `TC07`, truy vấn trên Grafana Loki | Tìm thấy đúng dòng log trên `proxy-01` khớp thời gian (NTP), IP, status và latency | `[Điền kết quả]` | `E08` | `PENDING` |
| **TC09** | Triển khai & Rollback cấu hình Nginx | Operational | Cố ý nạp file config sai cú pháp qua `scripts/deploy_nginx.sh` | `nginx -t` chặn reload, script tự động rollback bản backup gần nhất, dịch vụ không gián đoạn | `[Điền kết quả]` | `E09` | `PENDING` |

---

## Nhật Ký Kiểm Chứng Trước – Sau (Ghi mẫu khi chạy thực tế)
- **Trước kiểm thử:** Kiểm tra `timedatectl status` đồng bộ NTP trên 4 máy, chụp `ufw status verbose`, chụp Snapshot VM.
- **Sau kiểm thử:** Khôi phục dịch vụ về trạng thái sạch (`backend-01` & `backend-02` đều `UP`), xác nhận tỷ lệ lỗi trên Grafana về `0%`.
