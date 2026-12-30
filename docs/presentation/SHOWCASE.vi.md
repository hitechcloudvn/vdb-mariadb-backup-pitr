<p align="center"><img src="images/banner-vi.png" alt="Sao lưu và khôi phục MariaDB về một thời điểm"></p>

# Showcase: Sao lưu và khôi phục MariaDB về một thời điểm

[English](SHOWCASE.md) · **Tiếng Việt** · [Về README](../../README.vi.md)

Bộ script dump, mã hoá, sao chép, khôi phục và phát lại MariaDB tới ngay trước lúc xảy ra lỗi.

Tải về: [PowerPoint](vdb-mariadb-backup-pitr-vi.pptx) · [PDF](vdb-mariadb-backup-pitr-vi.pdf)

## Bản sao lưu chỉ có ích khi khôi phục được

| Trước đây | Với dự án này |
| --- | --- |
| Lỡ tay DELETE là mất mọi thay đổi từ đêm qua | Khôi phục bản dump rồi phát lại binlog tới giao dịch ngay trước đó |
| Tệp dump nằm dạng văn bản thường trên cùng máy chủ | Mã hoá bằng age hoặc openssl, có checksum và bản sao ở nơi khác |
| Không ai biết bản dump đêm qua có khôi phục được không | verify-restore.sh báo số dòng và checksum từng bảng |

## Tám script, mỗi script một việc

<img src="images/features-vi.png" alt="Dump nhất quán; Hai cách mã hoá; Phát lại tới một vị trí; Tìm giao dịch gây lỗi; Sao chép ra ngoài; Kiểm tra bản khôi phục">

## Lấy lại dữ liệu đã xoá nhầm như thế nào

<img src="images/flow-vi.png" alt="Dump → Tìm → Khôi phục → Phát lại → Kiểm tra">

## Các script

| Thành phần | Nhiệm vụ |
| --- | --- |
| backup-dump.sh, backup-decrypt.sh | Tạo, mã hoá, kiểm tra và giải mã bản dump |
| backup-restore.sh | Nạp bản dump vào máy chủ khai báo trong MARIADB_* |
| binlog-coords.sh, binlog-find.sh | Đọc vị trí của bản dump và tìm giao dịch |
| pitr-replay.sh | Sinh SQL để chạy tiếp từ bản dump |
| verify-restore.sh | Số dòng và checksum từng bảng |
| offsite-copy.sh | Chép bản dump và checksum lên object storage |
| tests/pitr.bats | Toàn bộ kịch bản khôi phục trên máy chủ thật |

## Bản xuất mã hoá đầu tiên

1. Đặt MARIADB_HOST, MARIADB_DEFAULTS_FILE và MARIADB_SSL_CA
2. Dump với -e age --no-binlog-coords, sau đó chạy offsite-copy.sh
3. Khôi phục vào instance tạm rồi chạy verify-restore.sh

```bash
# nightly dump with binlog coordinates
dump=$(scripts/backup-dump.sh -d shop -o /backups -e openssl)

# after the incident
scripts/binlog-find.sh -p '^### DELETE FROM `shop`.`orders`'
plain=$(scripts/backup-decrypt.sh "$dump")
MARIADB_HOST=<restore-host> scripts/backup-restore.sh "$plain"
scripts/pitr-replay.sh --from-dump "$plain" \
  --stop mysql-bin.000003:81234 > replay.sql
```

## PITR dùng được ở đâu

- **PITR cần đọc được binlog.** Máy nguồn bật log_bin, binlog_format=ROW và giữ binlog ít nhất bằng chu kỳ dump
- **vDB được quản lý thì khác.** Tài khoản có thể thiếu RELOAD hoặc quyền replication. Hãy nhờ hỗ trợ khôi phục về một thời điểm
- **Không khôi phục đè lên máy hỏng.** Hướng dẫn khôi phục vào instance mới rồi mới chép dữ liệu về

## Xem trước bài giới thiệu

[<img src="images/deck-vi.png" alt="Xem trước bài giới thiệu">](vdb-mariadb-backup-pitr-vi.pdf)
