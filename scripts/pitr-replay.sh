#!/usr/bin/env bash
# Produce the SQL needed to roll a restored dump forward to a point in time.
#
# usage: pitr-replay.sh --from-dump DUMP | --start FILE:POS
#                       (--stop FILE:POS | --stop-datetime 'YYYY-MM-DD HH:MM:SS')
#                       [--binlog-dir DIR] [--database DB]
#
# Binlogs are read from the server in MARIADB_* (needs REPLICATION SLAVE/REPLICA) or from
# --binlog-dir. The SQL goes to stdout: review it, then pipe it into the RESTORE TARGET:
#   pitr-replay.sh --from-dump d.sql.gz --stop mysql-bin.000002:1234 > replay.sql
#   MARIADB_PORT=<target-port> mariadb ... < replay.sql
# --stop FILE:POS stops before the event at POS (use binlog-find.sh to get it).
set -euo pipefail
# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh"
# shellcheck source=binlog-lib.sh
source "$(dirname "$0")/binlog-lib.sh"

start="" stop="" stop_dt="" dir="" database=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --from-dump) start="$("$(dirname "$0")/binlog-coords.sh" "$2" | tr ' ' ':')"; shift 2 ;;
    --start) start="$2"; shift 2 ;;
    --stop) stop="$2"; shift 2 ;;
    --stop-datetime) stop_dt="$2"; shift 2 ;;
    --binlog-dir) dir="$2"; shift 2 ;;
    --database) database="$2"; shift 2 ;;
    *) die "unknown argument: $1" ;;
  esac
done
[[ "$start" == *:* ]] || die "need --from-dump or --start FILE:POS"
[[ -n "$stop" || -n "$stop_dt" ]] || die "need --stop FILE:POS or --stop-datetime"
[[ -z "$stop" || "$stop" == *:* ]] || die "--stop must be FILE:POS"
require mariadb-binlog

start_file="${start%%:*}" start_pos="${start##*:}"
stop_file="${stop%%:*}" stop_pos="${stop##*:}"
common=()
if [[ -n "$database" ]]; then
  common+=("--database=${database}")
fi
if [[ -n "$stop_dt" ]]; then
  common+=("--stop-datetime=${stop_dt}")
fi

log "replay from ${start_file}:${start_pos} to ${stop:-$stop_dt}"
echo "-- pitr-replay: from ${start_file}:${start_pos} to ${stop:-$stop_dt}"
while read -r file; do
  [[ "$file" < "$start_file" ]] && continue
  args=("${common[@]}")
  if [[ "$file" == "$start_file" ]]; then
    args+=("--start-position=${start_pos}")
  fi
  if [[ -n "$stop" && "$file" == "$stop_file" ]]; then
    args+=("--stop-position=${stop_pos}")
  fi
  binlog_sql "$dir" "$file" "${args[@]}" </dev/null
  if [[ -n "$stop" && "$file" == "$stop_file" ]]; then
    break
  fi
done < <(binlog_list "$dir")
