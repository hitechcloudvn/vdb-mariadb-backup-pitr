#!/usr/bin/env bash
# Consistent logical dump of one or more databases with mariadb-dump.
#
# usage: backup-dump.sh -d db1[,db2] -o OUTDIR [-e openssl|age] [--no-binlog-coords]
#
# Output: OUTDIR/<dbs>-<UTC timestamp>.sql.gz[.enc|.age] plus a .sha256 file; the path
# of the dump is printed on stdout.
#   --single-transaction  consistent InnoDB snapshot without locking writes
#   --master-data=2       binlog file/position written as a comment (needed for PITR;
#                         requires binary logging and the RELOAD privilege)
# Encryption: -e openssl needs BACKUP_PASSPHRASE_FILE; -e age needs AGE_RECIPIENT
# (public key, e.g. age1...) or AGE_RECIPIENTS_FILE.
set -euo pipefail
# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh"

databases="" outdir="" encrypt="" coords=1
while [[ $# -gt 0 ]]; do
  case "$1" in
    -d | --databases) databases="$2"; shift 2 ;;
    -o | --output-dir) outdir="$2"; shift 2 ;;
    -e | --encrypt) encrypt="$2"; shift 2 ;;
    --no-binlog-coords) coords=0; shift ;;
    -h | --help) sed -n '2,15p' "$0"; exit 0 ;;
    *) die "unknown argument: $1" ;;
  esac
done
[[ -n "$databases" && -n "$outdir" ]] || die "usage: backup-dump.sh -d DB[,DB] -o OUTDIR"
[[ "$databases" =~ ^[A-Za-z0-9_,]+$ ]] || die "invalid database list: $databases"
require mariadb-dump gzip sha256sum
mkdir -p "$outdir"

IFS=',' read -r -a dbs <<<"$databases"
stamp="$(date -u +%Y%m%dT%H%M%SZ)"
file="${outdir}/${databases//,/_}-${stamp}.sql.gz"

opts=(--single-transaction --quick --routines --triggers --events --hex-blob
  --default-character-set=utf8mb4)
if [[ "$coords" -eq 1 ]]; then
  opts+=(--master-data=2 --gtid)
fi

client_opts
log "dumping ${databases} -> ${file}"
mariadb-dump "${CLIENT_OPTS[@]}" "${opts[@]}" --databases "${dbs[@]}" | gzip -6 >"$file"

case "$encrypt" in
  "") ;;
  openssl)
    [[ -r "${BACKUP_PASSPHRASE_FILE:-}" ]] || die "set BACKUP_PASSPHRASE_FILE"
    require openssl
    openssl enc -aes-256-cbc -pbkdf2 -iter 200000 -salt \
      -pass "file:${BACKUP_PASSPHRASE_FILE}" -in "$file" -out "${file}.enc"
    rm -f -- "$file"
    file="${file}.enc"
    ;;
  age)
    require age
    if [[ -n "${AGE_RECIPIENT:-}" ]]; then
      age -r "$AGE_RECIPIENT" -o "${file}.age" "$file"
    elif [[ -r "${AGE_RECIPIENTS_FILE:-}" ]]; then
      age -R "$AGE_RECIPIENTS_FILE" -o "${file}.age" "$file"
    else
      die "set AGE_RECIPIENT or AGE_RECIPIENTS_FILE"
    fi
    rm -f -- "$file"
    file="${file}.age"
    ;;
  *) die "unknown encryption: $encrypt (openssl|age)" ;;
esac

(cd "$(dirname "$file")" && sha256sum "$(basename "$file")" >"$(basename "$file").sha256")
log "done: $(du -h "$file" | cut -f1)"
echo "$file"
