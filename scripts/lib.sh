#!/usr/bin/env bash
# Shared helpers for the backup / PITR scripts. Source it; do not run it.
#
# Connection settings (never pass passwords on the command line):
#   MARIADB_DEFAULTS_FILE  option file with [client] user/password (chmod 600)
#   MARIADB_HOST, MARIADB_PORT, MARIADB_USER
#   MARIADB_SSL_CA         CA certificate (from the customer portal for vDB) -> TLS verified
#   MARIADB_EXTRA_OPTS     extra client options, space separated (e.g. --skip-ssl for a lab)

log() { printf '[%s] %s\n' "$(date -u +%H:%M:%S)" "$*" >&2; }
die() { log "ERROR: $*"; exit 1; }

require() {
  local cmd
  for cmd in "$@"; do
    command -v "$cmd" >/dev/null 2>&1 || die "required command not found: $cmd"
  done
}

# Fill the global array CLIENT_OPTS with connection options for mariadb* tools.
client_opts() {
  CLIENT_OPTS=()
  if [[ -n "${MARIADB_DEFAULTS_FILE:-}" ]]; then
    CLIENT_OPTS+=("--defaults-extra-file=${MARIADB_DEFAULTS_FILE}")
  fi
  CLIENT_OPTS+=("--host=${MARIADB_HOST:-127.0.0.1}" "--port=${MARIADB_PORT:-3306}")
  if [[ -n "${MARIADB_USER:-}" ]]; then
    CLIENT_OPTS+=("--user=${MARIADB_USER}")
  fi
  if [[ -n "${MARIADB_SSL_CA:-}" ]]; then
    CLIENT_OPTS+=("--ssl-ca=${MARIADB_SSL_CA}" "--ssl-verify-server-cert")
  fi
  if [[ -n "${MARIADB_EXTRA_OPTS:-}" ]]; then
    local extra
    read -r -a extra <<<"${MARIADB_EXTRA_OPTS}"
    CLIENT_OPTS+=("${extra[@]}")
  fi
}

# Run a query and print tab-separated rows without headers.
sql() {
  client_opts
  mariadb "${CLIENT_OPTS[@]}" --batch --skip-column-names -e "$1"
}

# Print a dump file to stdout, decompressing .gz transparently.
cat_dump() {
  case "$1" in
    *.gz) gzip -dc -- "$1" ;;
    *.enc | *.age) die "decrypt first: scripts/backup-decrypt.sh $1" ;;
    *) cat -- "$1" ;;
  esac
}
