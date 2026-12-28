#!/usr/bin/env bash
# Print row count and CHECKSUM TABLE for every base table of a database (TSV), so two
# servers — e.g. the source at dump time and the restore target — can be diffed.
#
# usage: verify-restore.sh -d DB [--expect FILE]
#   --expect FILE  compare with a previous output; exit 1 and show a diff on mismatch
set -euo pipefail
# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh"

database="" expect=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    -d | --database) database="$2"; shift 2 ;;
    --expect) expect="$2"; shift 2 ;;
    *) die "unknown argument: $1" ;;
  esac
done
[[ "$database" =~ ^[A-Za-z0-9_]+$ ]] || die "usage: verify-restore.sh -d DB"
require mariadb

report() {
  local table
  while read -r table; do
    printf '%s\t%s\t%s\n' "$table" \
      "$(sql "SELECT COUNT(*) FROM \`${database}\`.\`${table}\`")" \
      "$(sql "CHECKSUM TABLE \`${database}\`.\`${table}\` EXTENDED" | cut -f2)"
  done < <(sql "SELECT TABLE_NAME FROM information_schema.TABLES WHERE TABLE_SCHEMA='${database}' AND TABLE_TYPE='BASE TABLE' ORDER BY TABLE_NAME")
}

if [[ -z "$expect" ]]; then
  report
  exit 0
fi
if diff -u "$expect" <(report); then
  log "restore matches $expect"
else
  die "restore differs from $expect"
fi
