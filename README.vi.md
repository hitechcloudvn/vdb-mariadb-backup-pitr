<p align="center"><img src="docs/presentation/images/banner-vi.png" alt="Sao lưu và khôi phục MariaDB về một thời điểm: Bộ script dump, mã hoá, sao chép, khôi phục và phát lại MariaDB tới ngay trước lúc xảy ra lỗi"></p>

# Sao lưu và khôi phục MariaDB về một thời điểm

[English](README.md) · **Tiếng Việt**

Bộ script shell để sao lưu logic và khôi phục MariaDB về một thời điểm (PITR), dành cho người quản trị máy chủ tự vận hành và khách hàng vDB MariaDB muốn giữ thêm bản xuất riêng. Script dùng `mariadb-dump` và `mariadb-binlog`, mã hoá bằng `age` hoặc `openssl`, chép ra kho tương thích S3. CI chạy trọn kịch bản khôi phục trên MariaDB 10.11, 11.4 và 11.8.

> Dự án độc lập của HiTechCloud. Không phải sản phẩm chính thức của, và không được MariaDB Foundation hay MariaDB plc bảo trợ. MariaDB là nhãn hiệu của MariaDB plc / MariaDB Foundation.

**Showcase**: [tính năng, luồng xử lý, thành phần](docs/presentation/SHOWCASE.vi.md) · **Bài giới thiệu**: [PowerPoint](docs/presentation/vdb-mariadb-backup-pitr-vi.pptx), [PDF](docs/presentation/vdb-mariadb-backup-pitr-vi.pdf)

<p align="center"><img src="docs/presentation/images/features-vi.png" alt="Tám script, mỗi script một việc: Dump nhất quán; Hai cách mã hoá; Phát lại tới một vị trí; Tìm giao dịch gây lỗi; Sao chép ra ngoài; Kiểm tra bản khôi phục"></p>

## Cách hoạt động

<p align="center"><img src="docs/presentation/images/flow-vi.png" alt="Dump → Tìm → Khôi phục → Phát lại → Kiểm tra"></p>

## vDB MariaDB: phần đã được quản lý và phần bạn có thể bổ sung

| HiTechCloud vDB MariaDB (được quản lý) | Phần bạn có thể bổ sung bằng các script này |
|---|---|
| Sao lưu được quản lý theo thời gian lưu bạn đặt: 7 ngày (đã gồm), 14 hoặc 30 ngày | Bản xuất logic của riêng bạn, lưu lâu hơn (lưu trữ, kiểm toán, yêu cầu pháp lý) |
| Sao lưu và giám sát do HiTechCloud vận hành | Một bản sao ở kho bạn kiểm soát (nhà cung cấp/vùng khác), mã hoá bằng khoá của bạn |
| Khôi phục dịch vụ được quản lý: dùng cổng khách hàng https://my.hitechcloud.vn hoặc liên hệ bộ phận hỗ trợ | Diễn tập khôi phục vào instance tạm, trích xuất dữ liệu, di chuyển |

Trên dịch vụ được quản lý, tài khoản của bạn có thể không có quyền `RELOAD` hay quyền
replication, nên `--master-data` và việc đọc binlog từ xa có thể không dùng được: hãy dùng
`backup-dump.sh --no-binlog-coords` để xuất dữ liệu và liên hệ bộ phận hỗ trợ khi cần khôi
phục dịch vụ về một thời điểm. Các script PITR dùng cho MariaDB tự vận hành (dev, staging,
on-premises) và mọi máy chủ mà bạn có quyền truy cập binlog.

## Các script

| Script | Mục đích |
|---|---|
| `scripts/backup-dump.sh -d DB -o DIR [-e age\|openssl]` | `mariadb-dump --single-transaction --master-data=2 --gtid`, nén gzip, mã hoá, tạo `.sha256` |
| `scripts/backup-decrypt.sh FILE` | kiểm tra checksum, giải mã `.age` / `.enc`, kiểm tra gzip |
| `scripts/backup-restore.sh FILE` | nạp bản dump vào máy chủ trong `MARIADB_*` |
| `scripts/binlog-coords.sh FILE` | file/vị trí binlog được ghi trong bản dump |
| `scripts/binlog-find.sh -p REGEX` | file + vị trí + thời điểm của giao dịch đầu tiên khớp REGEX |
| `scripts/pitr-replay.sh --from-dump FILE --stop FILE:POS` | SQL để phát lại tiếp (có cả `--stop-datetime`, `--binlog-dir`) |
| `scripts/verify-restore.sh -d DB [--expect FILE]` | số dòng + `CHECKSUM TABLE` từng bảng; so với báo cáo trước đó |
| `scripts/offsite-copy.sh [--dry-run] FILE…` | sao chép dump + checksum bằng `rclone` hoặc `aws s3 cp` (endpoint tương thích S3) |

Thông tin kết nối lấy từ biến môi trường, không bao giờ qua tham số dòng lệnh:

```sh
export MARIADB_HOST='<your-db-host>' MARIADB_PORT=3306
export MARIADB_DEFAULTS_FILE=~/.config/mariadb/backup.cnf   # [client] user=... password=...  (chmod 600)
export MARIADB_SSL_CA=~/vdb-ca.pem                          # TLS, có xác minh chứng chỉ máy chủ
```

## Bắt đầu nhanh: xuất dữ liệu hằng ngày có mã hoá

```sh
age-keygen -o backup.key                        # giữ khoá riêng NGOÀI máy chủ cơ sở dữ liệu
export AGE_RECIPIENT="$(age-keygen -y backup.key)"
dump=$(scripts/backup-dump.sh -d shop -o /var/backups/mariadb -e age --no-binlog-coords)
OFFSITE_S3_URI='s3://<bucket>/mariadb/shop/' OFFSITE_S3_ENDPOINT='https://<s3-endpoint>' \
  scripts/offsite-copy.sh "$dump"
```

Cách dùng `openssl`: `-e openssl` với `BACKUP_PASSPHRASE_FILE=/đường/dẫn/passphrase`
(AES-256-CBC, PBKDF2 200 nghìn vòng lặp).

## Từng bước khôi phục về một thời điểm

Yêu cầu ở máy chủ nguồn: bật `log_bin`, `binlog_format=ROW`, giữ binlog ít nhất bằng khoảng
cách giữa hai lần dump (`binlog_expire_logs_seconds`).

```sh
# 1. hằng đêm: dump kèm toạ độ binlog
dump=$(scripts/backup-dump.sh -d shop -o /backups -e openssl)

# 2. sau sự cố: tìm giao dịch gây lỗi
scripts/binlog-find.sh -p '^### DELETE FROM `shop`.`orders`'
#    -> mysql-bin.000003 81234 2026-12-29 10:41:07

# 3. nạp bản dump vào một instance MỚI (không bao giờ nạp đè lên instance đang hỏng)
plain=$(scripts/backup-decrypt.sh "$dump")
MARIADB_HOST=<restore-host> scripts/backup-restore.sh "$plain"

# 4. phát lại binlog từ vị trí của bản dump tới ngay trước giao dịch gây lỗi
scripts/pitr-replay.sh --from-dump "$plain" --stop mysql-bin.000003:81234 > replay.sql
less replay.sql                                     # đọc kỹ!
MARIADB_HOST=<restore-host> bash -c 'source scripts/lib.sh; client_opts; mariadb "${CLIENT_OPTS[@]}" < replay.sql'

# 5. kiểm tra, rồi chép các dòng cứu được về hoặc chuyển ứng dụng sang
MARIADB_HOST=<restore-host> scripts/verify-restore.sh -d shop
```

Theo thời gian: `--stop-datetime '2026-12-29 10:41:00'` (múi giờ của máy chủ; độ chính xác
đến giây; dùng vị trí thì chính xác tuyệt đối). Ngoại tuyến: chép các file binlog và dùng
`--binlog-dir DIR`.

## Diễn tập khôi phục

Diễn tập ít nhất mỗi quý: nạp bản dump đêm qua vào một instance tạm, chạy
`verify-restore.sh`, đo thời gian. Bản sao lưu chưa từng được khôi phục thử chỉ là hy vọng,
chưa phải bản sao lưu.

## Kiểm thử

[![CI](https://github.com/hitechcloudvn/vdb-mariadb-backup-pitr/actions/workflows/ci.yml/badge.svg)](https://github.com/hitechcloudvn/vdb-mariadb-backup-pitr/actions/workflows/ci.yml)

CI chạy trọn kịch bản trên MariaDB **10.11, 11.4 và 11.8**: tạo dữ liệu → dump → ghi thêm →
lỡ tay `DELETE` → khôi phục về ngay trước lệnh đó → so số dòng và checksum.

```sh
sudo apt-get install bats age     # cùng với Docker
MARIADB_VERSION=11.4 bats tests/
```

Kiểm thử chạy các công cụ client từ cùng image `mariadb:<version>` với máy chủ
(`tests/shims/`), nên máy chạy chỉ cần Docker, `bats`, `openssl` và `age`.

## Giấy phép

Apache-2.0, xem [LICENSE](LICENSE).

## Tài liệu dự án

[Giấy phép](LICENSE) · [Thông báo pháp lý](NOTICE) · [Chính sách bảo mật](SECURITY.md) · [Đóng góp](CONTRIBUTING.md) · [Quy tắc ứng xử](CODE_OF_CONDUCT.md) · [Hỗ trợ](SUPPORT.md) · [Nhật ký thay đổi](CHANGELOG.md)
