# Changelog

All notable changes to this project are documented here. Format: [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

### Added
- Backup scripts: consistent dump, age/openssl encryption, checksums, restore, offsite copy.
- PITR scripts: binlog coordinates, binlog search, replay by position or datetime.
- Restore verification (row counts + CHECKSUM TABLE).
- CI: shellcheck and an end-to-end PITR scenario with bats on MariaDB 10.11, 11.4, 11.8.
