# Shared setup for the end-to-end PITR tests (bats). Requires Docker.
# MARIADB_VERSION selects the server image (default 11.4).

export MARIADB_IMAGE="mariadb:${MARIADB_VERSION:-11.4}"
export ROOT_PW="ci-root-pw"
export SRC_PORT=3316 TGT_PORT=3317
SCRIPTS="${BATS_TEST_DIRNAME}/../scripts"

src() { MARIADB_PORT=$SRC_PORT "$@"; }
tgt() { MARIADB_PORT=$TGT_PORT "$@"; }

# shellcheck disable=SC2016 # the inner scripts expand their own positional arguments
q() { # q PORT SQL
  MARIADB_PORT=$1 bash -c 'source "$0/lib.sh"; sql "$1"' "$SCRIPTS" "$2"
}

# shellcheck disable=SC2016
apply_sql_file() { # apply_sql_file PORT FILE
  MARIADB_PORT=$1 bash -c 'source "$0/lib.sh"; client_opts; mariadb "${CLIENT_OPTS[@]}" < "$1"' \
    "$SCRIPTS" "$2"
}

start_server() { # name port [extra server args]
  local name=$1 port=$2
  shift 2
  docker rm -f "$name" >/dev/null 2>&1 || true
  docker run -d --name "$name" -p "127.0.0.1:${port}:3306" \
    -e MARIADB_ROOT_PASSWORD="$ROOT_PW" "$MARIADB_IMAGE" "$@" >/dev/null

  for _ in $(seq 1 60); do
    if docker exec "$name" healthcheck.sh --connect --innodb_initialized >/dev/null 2>&1; then
      return 0
    fi
    sleep 2
  done
  docker logs "$name" >&2
  return 1
}

setup_environment() {
  export WORK="${BATS_FILE_TMPDIR}/work"
  mkdir -p "$WORK/dumps"
  cd "$WORK" || return 1
  export PATH="${BATS_TEST_DIRNAME}/shims:${PATH}"
  export MARIADB_HOST=127.0.0.1
  export MARIADB_DEFAULTS_FILE="$WORK/client.cnf"
  printf '[client]\nuser=root\npassword=%s\n' "$ROOT_PW" >"$MARIADB_DEFAULTS_FILE"
  chmod 600 "$MARIADB_DEFAULTS_FILE"
  printf 'test-passphrase-not-secret\n' >"$WORK/passphrase"
  export BACKUP_PASSPHRASE_FILE="$WORK/passphrase"
}
