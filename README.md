<p align="center"><img src="docs/presentation/images/banner-en.png" alt="MariaDB backup and point-in-time recovery: Shell scripts to dump, encrypt, copy, restore and replay MariaDB up to just before a mistake"></p>

# MariaDB backup and point-in-time recovery

**English** · [Tiếng Việt](README.vi.md)

Shell scripts for logical backups and point-in-time recovery (PITR) of MariaDB, written for administrators of self-managed servers and for vDB MariaDB customers who want an extra export of their own. They use `mariadb-dump` and `mariadb-binlog`, encrypt with `age` or `openssl`, and copy to S3-compatible storage. CI runs the full recovery story on MariaDB 10.11, 11.4 and 11.8.

> Independent project by HiTechCloud. Not an official product of, and not endorsed by, the MariaDB Foundation or MariaDB plc. MariaDB is a trademark of MariaDB plc / MariaDB Foundation.

**Showcase**: [features, flow, components](docs/presentation/SHOWCASE.md) · **Overview deck**: [PowerPoint](docs/presentation/vdb-mariadb-backup-pitr-en.pptx), [PDF](docs/presentation/vdb-mariadb-backup-pitr-en.pdf)

<p align="center"><img src="docs/presentation/images/features-en.png" alt="Eight scripts, one job each: Consistent dump; Two ways to encrypt; Replay to a position; Find the bad transaction; Offsite copy; Restore verification"></p>

## How it works

<p align="center"><img src="docs/presentation/images/flow-en.png" alt="Dump → Find → Restore → Replay → Verify"></p>

## vDB MariaDB: what is already managed, what you may add

| HiTechCloud vDB MariaDB (managed) | What you may add with these scripts |
|---|---|
| Managed backups with the retention you order: 7 days (included), 14 or 30 days | Your own logical exports kept longer (archives, audits, legal holds) |
| Backups and monitoring operated by HiTechCloud | A copy in storage you control (another provider / region), encrypted with your keys |
| Restores of the managed service: use the customer portal https://my.hitechcloud.vn or contact support | Restore drills into a scratch instance, data extracts, migrations |

On a managed service your account may not have `RELOAD` or replication privileges, so
`--master-data` and remote binlog reading can be unavailable: use
`backup-dump.sh --no-binlog-coords` for exports and ask support for point-in-time
restores of the service itself. The PITR scripts apply to self-managed MariaDB (dev,
staging, on-premises) and to any server where you have binlog access.

## Scripts

| Script | Purpose |
|---|---|
| `scripts/backup-dump.sh -d DB -o DIR [-e age\|openssl]` | `mariadb-dump --single-transaction --master-data=2 --gtid`, gzip, encrypt, `.sha256` |
| `scripts/backup-decrypt.sh FILE` | verify checksum, decrypt `.age` / `.enc`, test gzip |
| `scripts/backup-restore.sh FILE` | restore a dump into the server in `MARIADB_*` |
| `scripts/binlog-coords.sh FILE` | binlog file/position recorded in the dump |
| `scripts/binlog-find.sh -p REGEX` | file + position + time of the first transaction matching REGEX |
| `scripts/pitr-replay.sh --from-dump FILE --stop FILE:POS` | SQL to roll forward (also `--stop-datetime`, `--binlog-dir`) |
| `scripts/verify-restore.sh -d DB [--expect FILE]` | row counts + `CHECKSUM TABLE` per table; diff with a previous report |
| `scripts/offsite-copy.sh [--dry-run] FILE…` | copy dump + checksum with `rclone` or `aws s3 cp` (S3-compatible endpoints) |

Connection settings come from environment variables, never from arguments:

```sh
export MARIADB_HOST='<your-db-host>' MARIADB_PORT=3306
export MARIADB_DEFAULTS_FILE=~/.config/mariadb/backup.cnf   # [client] user=... password=...  (chmod 600)
export MARIADB_SSL_CA=~/vdb-ca.pem                          # TLS with server certificate verification
```

## Quick start: encrypted daily export

```sh
age-keygen -o backup.key                        # keep the private key OFF the database host
export AGE_RECIPIENT="$(age-keygen -y backup.key)"
dump=$(scripts/backup-dump.sh -d shop -o /var/backups/mariadb -e age --no-binlog-coords)
OFFSITE_S3_URI='s3://<bucket>/mariadb/shop/' OFFSITE_S3_ENDPOINT='https://<s3-endpoint>' \
  scripts/offsite-copy.sh "$dump"
```

`openssl` alternative: `-e openssl` with `BACKUP_PASSPHRASE_FILE=/path/to/passphrase`
(AES-256-CBC, PBKDF2 200k iterations).

## Point-in-time recovery walkthrough

Requirements on the source: `log_bin` on, `binlog_format=ROW`, binlogs retained at least
as long as your dump interval (`binlog_expire_logs_seconds`).

```sh
# 1. nightly: dump with binlog coordinates
dump=$(scripts/backup-dump.sh -d shop -o /backups -e openssl)

# 2. after the incident: find the bad transaction
scripts/binlog-find.sh -p '^### DELETE FROM `shop`.`orders`'
#    -> mysql-bin.000003 81234 2026-12-29 10:41:07

# 3. restore the dump into a NEW instance (never over the damaged one)
plain=$(scripts/backup-decrypt.sh "$dump")
MARIADB_HOST=<restore-host> scripts/backup-restore.sh "$plain"

# 4. replay binlogs from the dump position up to just before the bad transaction
scripts/pitr-replay.sh --from-dump "$plain" --stop mysql-bin.000003:81234 > replay.sql
less replay.sql                                     # review!
MARIADB_HOST=<restore-host> bash -c 'source scripts/lib.sh; client_opts; mariadb "${CLIENT_OPTS[@]}" < replay.sql'

# 5. verify, then copy the rescued rows back or switch the application
MARIADB_HOST=<restore-host> scripts/verify-restore.sh -d shop
```

Time-based alternative: `--stop-datetime '2026-12-29 10:41:00'` (server time zone;
second precision; the position is exact). Offline: copy binlog files and use
`--binlog-dir DIR`.

## Restore drills

Run a drill at least quarterly: restore last night's dump into a scratch instance, run
`verify-restore.sh`, measure the time. A backup that has never been restored is a hope,
not a backup.

## Tests

[![CI](https://github.com/hitechcloudvn/vdb-mariadb-backup-pitr/actions/workflows/ci.yml/badge.svg)](https://github.com/hitechcloudvn/vdb-mariadb-backup-pitr/actions/workflows/ci.yml)

CI runs the whole scenario end to end on MariaDB **10.11, 11.4 and 11.8**: create data →
dump → more writes → accidental `DELETE` → restore to just before it → compare row counts
and checksums.

```sh
sudo apt-get install bats age     # plus Docker
MARIADB_VERSION=11.4 bats tests/
```

The tests run the client tools from the same `mariadb:<version>` image as the server
(`tests/shims/`), so only Docker, `bats`, `openssl` and `age` are needed on the host.

## License

Apache-2.0, see [LICENSE](LICENSE).

## Project documents

[License](LICENSE) · [Notices](NOTICE) · [Security policy](SECURITY.md) · [Contributing](CONTRIBUTING.md) · [Code of conduct](CODE_OF_CONDUCT.md) · [Support](SUPPORT.md) · [Changelog](CHANGELOG.md)
