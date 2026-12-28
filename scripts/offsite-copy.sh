#!/usr/bin/env bash
# Copy dump files (and their .sha256) to S3-compatible storage, with rclone or the AWS CLI.
#
# usage: offsite-copy.sh [--dry-run] FILE...
#   rclone : OFFSITE_RCLONE_DEST, e.g. "backup-remote:db-dumps/shop"
#   aws cli: OFFSITE_S3_URI, e.g. "s3://<bucket>/db-dumps/shop/", optional
#            OFFSITE_S3_ENDPOINT (S3-compatible endpoint URL); credentials from the usual
#            AWS_* variables or profile — never from arguments.
# Encrypt dumps before they leave your network (backup-dump.sh -e age|openssl).
set -euo pipefail
# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh"

dry=0
if [[ "${1:-}" == "--dry-run" ]]; then
  dry=1
  shift
fi
[[ $# -gt 0 ]] || die "usage: offsite-copy.sh [--dry-run] FILE..."

run() {
  if [[ "$dry" -eq 1 ]]; then
    printf 'DRY-RUN:'
    printf ' %q' "$@"
    printf '\n'
  else
    "$@"
  fi
}

for f in "$@"; do
  [[ -r "$f" ]] || die "cannot read $f"
  case "$f" in
    *.enc | *.age) ;;
    *) log "WARNING: $f is not encrypted" ;;
  esac
  files=("$f")
  if [[ -r "${f}.sha256" ]]; then
    files+=("${f}.sha256")
  fi
  for g in "${files[@]}"; do
    if [[ -n "${OFFSITE_RCLONE_DEST:-}" ]]; then
      run rclone copy --checksum "$g" "$OFFSITE_RCLONE_DEST"
    elif [[ -n "${OFFSITE_S3_URI:-}" ]]; then
      endpoint=()
      if [[ -n "${OFFSITE_S3_ENDPOINT:-}" ]]; then
        endpoint=(--endpoint-url "$OFFSITE_S3_ENDPOINT")
      fi
      run aws "${endpoint[@]}" s3 cp --only-show-errors "$g" "${OFFSITE_S3_URI%/}/$(basename "$g")"
    else
      die "set OFFSITE_RCLONE_DEST or OFFSITE_S3_URI"
    fi
  done
done
