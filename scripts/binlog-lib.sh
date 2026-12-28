#!/usr/bin/env bash
# Binlog helpers shared by binlog-find.sh and pitr-replay.sh. Source after lib.sh.

# List binlog files in order: from a local directory, or SHOW BINARY LOGS on the server.
binlog_list() {
  local dir="$1"
  if [[ -n "$dir" ]]; then
    find "$dir" -maxdepth 1 -type f -name '*-bin.[0-9]*' -printf '%f\n' | sort
  else
    sql "SHOW BINARY LOGS" | cut -f1
  fi
}

# Decode one binlog file (rows shown as pseudo-SQL comments) to stdout.
binlog_decode() {
  local dir="$1" file="$2"
  shift 2
  if [[ -n "$dir" ]]; then
    mariadb-binlog --verbose --base64-output=DECODE-ROWS "$@" "${dir}/${file}"
  else
    client_opts
    mariadb-binlog "${CLIENT_OPTS[@]}" --read-from-remote-server --verbose \
      --base64-output=DECODE-ROWS "$@" "$file"
  fi
}

# Emit replayable SQL for one binlog file (no decoding) to stdout.
binlog_sql() {
  local dir="$1" file="$2"
  shift 2
  if [[ -n "$dir" ]]; then
    mariadb-binlog "$@" "${dir}/${file}"
  else
    client_opts
    mariadb-binlog "${CLIENT_OPTS[@]}" --read-from-remote-server "$@" "$file"
  fi
}
