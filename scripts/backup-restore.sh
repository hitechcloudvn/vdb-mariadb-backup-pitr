#!/usr/bin/env bash
# Restore a (decrypted) dump into the server given by MARIADB_* variables.
#
# usage: backup-restore.sh FILE.sql[.gz]
# The dump contains CREATE DATABASE / USE statements (made with --databases), so restore
# into a NEW instance or a scratch server — never over the live database by accident.
set -euo pipefail
# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh"

in="${1:?usage: backup-restore.sh FILE}"
[[ -r "$in" ]] || die "cannot read $in"
require mariadb
client_opts
log "restoring $in into ${MARIADB_HOST:-127.0.0.1}:${MARIADB_PORT:-3306}"
cat_dump "$in" | mariadb "${CLIENT_OPTS[@]}" --default-character-set=utf8mb4
log "restore finished"
