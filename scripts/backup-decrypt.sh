#!/usr/bin/env bash
# Verify the checksum (if present) and decrypt a dump made by backup-dump.sh.
#
# usage: backup-decrypt.sh FILE.sql.gz.enc|FILE.sql.gz.age
#   .enc  needs BACKUP_PASSPHRASE_FILE
#   .age  needs AGE_IDENTITY_FILE (private key)
# Prints the path of the decrypted .sql.gz file.
set -euo pipefail
# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh"

in="${1:?usage: backup-decrypt.sh FILE}"
[[ -r "$in" ]] || die "cannot read $in"
if [[ -r "${in}.sha256" ]]; then
  (cd "$(dirname "$in")" && sha256sum -c --quiet "$(basename "$in").sha256") \
    || die "checksum mismatch for $in"
  log "checksum OK"
fi

case "$in" in
  *.enc)
    [[ -r "${BACKUP_PASSPHRASE_FILE:-}" ]] || die "set BACKUP_PASSPHRASE_FILE"
    out="${in%.enc}"
    openssl enc -d -aes-256-cbc -pbkdf2 -iter 200000 \
      -pass "file:${BACKUP_PASSPHRASE_FILE}" -in "$in" -out "$out"
    ;;
  *.age)
    [[ -r "${AGE_IDENTITY_FILE:-}" ]] || die "set AGE_IDENTITY_FILE"
    out="${in%.age}"
    age -d -i "$AGE_IDENTITY_FILE" -o "$out" "$in"
    ;;
  *) die "not an encrypted dump: $in" ;;
esac
gzip -t "$out" || die "decrypted file is not a valid gzip stream"
echo "$out"
