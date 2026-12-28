#!/usr/bin/env bats
# End-to-end: dump -> more writes -> accidental DELETE -> restore to just before it.
# Tests run in order and share state through files in $WORK.

load helpers

setup_file() {
  setup_environment
  start_server pitr-src "$SRC_PORT" --log-bin=mysql-bin --binlog-format=ROW --server-id=1
  start_server pitr-tgt "$TGT_PORT"
  q "$SRC_PORT" "CREATE DATABASE shop;
    CREATE TABLE shop.orders (
      id INT AUTO_INCREMENT PRIMARY KEY,
      customer VARCHAR(50) NOT NULL,
      amount DECIMAL(10,2) NOT NULL,
      created_at DATETIME(6) NOT NULL DEFAULT NOW(6));
    INSERT INTO shop.orders (customer, amount)
      SELECT CONCAT('khach-', seq), seq * 1.5 FROM seq_1_to_100;"
}

teardown_file() {
  docker rm -f pitr-src pitr-tgt >/dev/null 2>&1 || true
}

setup() {
  setup_environment
}

reset_target() {
  q "$TGT_PORT" "DROP DATABASE IF EXISTS shop"
}

@test "dump is encrypted and checksummed" {
  run src "$SCRIPTS/backup-dump.sh" -d shop -o "$WORK/dumps" -e openssl
  [ "$status" -eq 0 ]
  dump="${lines[-1]}"
  [[ "$dump" == *.sql.gz.enc ]]
  [ -f "${dump}.sha256" ]
  run ! gzip -t "$dump"
  echo "$dump" >"$WORK/dump.path"
  src "$SCRIPTS/verify-restore.sh" -d shop >"$WORK/at-dump.tsv"
  grep -q $'^orders\t100\t' "$WORK/at-dump.tsv"
}

@test "decrypt refuses a tampered file" {
  dump="$(cat "$WORK/dump.path")"
  cp "$dump" "$WORK/tampered.sql.gz.enc"
  sed "s/$(basename "$dump")/tampered.sql.gz.enc/" "${dump}.sha256" >"$WORK/tampered.sql.gz.enc.sha256"
  printf 'x' >>"$WORK/tampered.sql.gz.enc"
  run "$SCRIPTS/backup-decrypt.sh" "$WORK/tampered.sql.gz.enc"
  [ "$status" -ne 0 ]
  [[ "$output" == *"checksum mismatch"* ]]
}

@test "decrypt restores a valid gzip dump with binlog coordinates" {
  run "$SCRIPTS/backup-decrypt.sh" "$(cat "$WORK/dump.path")"
  [ "$status" -eq 0 ]
  plain="${lines[-1]}"
  gzip -t "$plain"
  echo "$plain" >"$WORK/plain.path"
  run "$SCRIPTS/binlog-coords.sh" "$plain"
  [ "$status" -eq 0 ]
  [[ "$output" =~ ^mysql-bin\.[0-9]{6}\ [0-9]+$ ]]
}

@test "age encryption round trip" {
  command -v age >/dev/null || skip "age not installed"
  age-keygen -o "$WORK/age.key" 2>/dev/null
  run src env AGE_RECIPIENT="$(age-keygen -y "$WORK/age.key")" \
    "$SCRIPTS/backup-dump.sh" -d shop -o "$WORK/dumps-age" -e age
  [ "$status" -eq 0 ]
  [[ "${lines[-1]}" == *.sql.gz.age ]]
  run env AGE_IDENTITY_FILE="$WORK/age.key" "$SCRIPTS/backup-decrypt.sh" "${lines[-1]}"
  [ "$status" -eq 0 ]
  gzip -t "${lines[-1]}"
}

@test "plain restore matches the source at dump time" {
  reset_target
  tgt "$SCRIPTS/backup-restore.sh" "$(cat "$WORK/plain.path")"
  tgt "$SCRIPTS/verify-restore.sh" -d shop --expect "$WORK/at-dump.tsv"
}

@test "more writes, then an accidental DELETE" {
  q "$SRC_PORT" "INSERT INTO shop.orders (customer, amount)
      SELECT CONCAT('moi-', seq), seq FROM seq_1_to_50;
    UPDATE shop.orders SET amount = amount + 100 WHERE id <= 10;"
  src "$SCRIPTS/verify-restore.sh" -d shop >"$WORK/before-delete.tsv"
  grep -q $'^orders\t150\t' "$WORK/before-delete.tsv"
  sleep 1
  q "$SRC_PORT" "SELECT NOW()" >"$WORK/stop-datetime"
  sleep 2
  q "$SRC_PORT" "DELETE FROM shop.orders WHERE id > 20"
  q "$SRC_PORT" "INSERT INTO shop.orders (customer, amount) VALUES ('sau-su-co', 1)"
  [ "$(q "$SRC_PORT" "SELECT COUNT(*) FROM shop.orders")" -eq 21 ]
}

@test "binlog-find locates the DELETE transaction" {
  # shellcheck disable=SC2016 # backticks are part of the binlog text, not expansions
  run src "$SCRIPTS/binlog-find.sh" -p '^### DELETE FROM `shop`.`orders`'
  [ "$status" -eq 0 ]
  read -r file pos _ <<<"$output"
  [[ "$file" =~ ^mysql-bin\.[0-9]{6}$ ]]
  [[ "$pos" =~ ^[0-9]+$ ]]
  echo "${file}:${pos}" >"$WORK/stop-position"
}

@test "PITR to the position just before the DELETE (remote binlogs)" {
  reset_target
  tgt "$SCRIPTS/backup-restore.sh" "$(cat "$WORK/plain.path")"
  src "$SCRIPTS/pitr-replay.sh" --from-dump "$(cat "$WORK/plain.path")" \
    --stop "$(cat "$WORK/stop-position")" >"$WORK/replay-pos.sql"
  tgt bash -c 'source "$0/lib.sh"; client_opts; mariadb "${CLIENT_OPTS[@]}" < "$1"' \
    "$SCRIPTS" "$WORK/replay-pos.sql"
  tgt "$SCRIPTS/verify-restore.sh" -d shop --expect "$WORK/before-delete.tsv"
  [ "$(q "$TGT_PORT" "SELECT COUNT(*) FROM shop.orders WHERE customer = 'sau-su-co'")" -eq 0 ]
}

@test "PITR by datetime from local binlog files" {
  mkdir -p "$WORK/binlogs"
  q "$SRC_PORT" "FLUSH BINARY LOGS"
  for f in $(q "$SRC_PORT" "SHOW BINARY LOGS" | cut -f1); do
    docker cp "pitr-src:/var/lib/mysql/$f" "$WORK/binlogs/$f"
  done
  reset_target
  tgt "$SCRIPTS/backup-restore.sh" "$(cat "$WORK/plain.path")"
  "$SCRIPTS/pitr-replay.sh" --from-dump "$(cat "$WORK/plain.path")" \
    --stop-datetime "$(cat "$WORK/stop-datetime")" --binlog-dir "$WORK/binlogs" \
    >"$WORK/replay-dt.sql"
  tgt bash -c 'source "$0/lib.sh"; client_opts; mariadb "${CLIENT_OPTS[@]}" < "$1"' \
    "$SCRIPTS" "$WORK/replay-dt.sql"
  tgt "$SCRIPTS/verify-restore.sh" -d shop --expect "$WORK/before-delete.tsv"
}

@test "offsite copy dry run builds an aws s3 command" {
  run env OFFSITE_S3_URI="s3://example-bucket/db/" OFFSITE_S3_ENDPOINT="https://s3.example.com" \
    "$SCRIPTS/offsite-copy.sh" --dry-run "$(cat "$WORK/dump.path")"
  [ "$status" -eq 0 ]
  [[ "${lines[0]}" == "DRY-RUN: aws --endpoint-url https://s3.example.com s3 cp"* ]]
  [ "${#lines[@]}" -eq 2 ]
}

@test "offsite copy uploads to S3-compatible storage (MinIO)" {
  [ -n "${MINIO_ENDPOINT:-}" ] || skip "MINIO_ENDPOINT not set"
  aws --endpoint-url "$MINIO_ENDPOINT" s3 mb s3://pitr-test >/dev/null 2>&1 || true
  run env OFFSITE_S3_URI="s3://pitr-test/shop/" OFFSITE_S3_ENDPOINT="$MINIO_ENDPOINT" \
    "$SCRIPTS/offsite-copy.sh" "$(cat "$WORK/dump.path")"
  [ "$status" -eq 0 ]
  aws --endpoint-url "$MINIO_ENDPOINT" s3 ls s3://pitr-test/shop/ | grep -q '.sql.gz.enc.sha256'
}
