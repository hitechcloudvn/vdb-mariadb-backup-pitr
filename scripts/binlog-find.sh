#!/usr/bin/env bash
# Find the first transaction whose decoded row events or statements match a pattern and
# print where it starts, so PITR can stop right before it.
#
# usage: binlog-find.sh -p REGEX [--from FILE] [--binlog-dir DIR]
#   -p REGEX       extended regex, e.g. '^### DELETE FROM `shop`.`orders`'
#   --from FILE    first binlog file to search (default: oldest)
#   --binlog-dir   read local binlog files instead of the server (MARIADB_* variables)
# Output: "<binlog-file> <position> <datetime>"   (position = start of the transaction)
set -euo pipefail
# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh"
# shellcheck source=binlog-lib.sh
source "$(dirname "$0")/binlog-lib.sh"

pattern="" from="" dir=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    -p | --pattern) pattern="$2"; shift 2 ;;
    --from) from="$2"; shift 2 ;;
    --binlog-dir) dir="$2"; shift 2 ;;
    *) die "unknown argument: $1" ;;
  esac
done
[[ -n "$pattern" ]] || die "usage: binlog-find.sh -p REGEX"
require mariadb-binlog
decoded="$(mktemp)"
trap 'rm -f "$decoded"' EXIT

while read -r file; do
  if [[ -n "$from" && "$file" < "$from" ]]; then
    continue
  fi
  binlog_decode "$dir" "$file" </dev/null >"$decoded" || die "cannot decode $file"
  hit="$(awk -v pat="$pattern" '
    /^# at [0-9]+/ { at = $3 }
    /GTID [0-9]+-[0-9]+-[0-9]+/ { start = at; when = $1 " " $2 }
    $0 ~ pat { print start, when; exit }' "$decoded")"
  if [[ -n "$hit" ]]; then
    read -r pos when <<<"$hit"
    # mariadb-binlog prints "#YYMMDD HH:MM:SS"; turn it into YYYY-MM-DD HH:MM:SS
    when="20${when:1:2}-${when:3:2}-${when:5:2} ${when:8}"
    echo "$file $pos $when"
    exit 0
  fi
done < <(binlog_list "$dir")
die "pattern not found: $pattern"
