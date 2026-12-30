<p align="center"><img src="images/banner-en.png" alt="MariaDB backup and point-in-time recovery"></p>

# MariaDB backup and point-in-time recovery: showcase

**English** · [Tiếng Việt](SHOWCASE.vi.md) · [Back to README](../../README.md)

Shell scripts to dump, encrypt, copy, restore and replay MariaDB up to just before a mistake.

Download: [PowerPoint](vdb-mariadb-backup-pitr-en.pptx) · [PDF](vdb-mariadb-backup-pitr-en.pdf)

## A backup is only useful if you can restore it

| Before | With this project |
| --- | --- |
| An accidental DELETE means losing everything since last night | Restore the dump, then replay the binlog to the transaction before it |
| Dump files sit in plain text on the same host | Encryption with age or openssl, a checksum and an offsite copy |
| Nobody knows if last night's dump can be restored | verify-restore.sh reports row counts and table checksums |

## Eight scripts, one job each

<img src="images/features-en.png" alt="Consistent dump; Two ways to encrypt; Replay to a position; Find the bad transaction; Offsite copy; Restore verification">

## How a lost table comes back

<img src="images/flow-en.png" alt="Dump → Find → Restore → Replay → Verify">

## The scripts

| Part | What it does |
| --- | --- |
| backup-dump.sh, backup-decrypt.sh | Create, encrypt, check and decrypt a dump |
| backup-restore.sh | Load a dump into the server set in MARIADB_* |
| binlog-coords.sh, binlog-find.sh | Read the dump position and find a transaction |
| pitr-replay.sh | Produce the roll-forward SQL |
| verify-restore.sh | Row counts and checksums per table |
| offsite-copy.sh | Copy the dump and its checksum to object storage |
| tests/pitr.bats | The whole recovery scenario against a real server |

## A first encrypted export

1. Set MARIADB_HOST, MARIADB_DEFAULTS_FILE and MARIADB_SSL_CA
2. Dump with -e age --no-binlog-coords, then run offsite-copy.sh
3. Restore into a scratch instance and run verify-restore.sh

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

## Where PITR works and where it does not

- **Binlog access needed for PITR.** Source needs log_bin, binlog_format=ROW and binlogs kept as long as the dump interval
- **Managed vDB is different.** Your account may lack RELOAD or replication rights. Ask support for point-in-time restores
- **Never restore over the damaged server.** The walkthrough restores into a new instance, then copies data back

## Deck preview

[<img src="images/deck-en.png" alt="Deck preview">](vdb-mariadb-backup-pitr-en.pdf)
