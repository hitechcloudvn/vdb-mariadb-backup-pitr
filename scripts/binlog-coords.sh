#!/usr/bin/env bash
# Print the binlog file and position recorded in a dump made with --master-data=2.
#
# usage: binlog-coords.sh FILE.sql[.gz]   ->   "<binlog-file> <position>"
set -euo pipefail
# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh"

in="${1:?usage: binlog-coords.sh FILE}"
line="$(grep -m1 -E "(MASTER|SOURCE)_LOG_FILE=" < <(cat_dump "$in" | head -n 200) || true)"
[[ -n "$line" ]] || die "no binlog coordinates in $in (dump made without --master-data?)"
file="$(sed -E "s/.*(MASTER|SOURCE)_LOG_FILE='([^']+)'.*/\2/" <<<"$line")"
pos="$(sed -E 's/.*(MASTER|SOURCE)_LOG_POS=([0-9]+).*/\2/' <<<"$line")"
[[ -n "$file" && "$pos" =~ ^[0-9]+$ ]] || die "cannot parse: $line"
echo "$file $pos"
