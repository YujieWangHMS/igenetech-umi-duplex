#!/usr/bin/env bash
# ---------------------------------------------------------------------------
# Fingerprints of the results, for checking that two installations give identical output.
#
#   scripts/checksums.sh [SAMPLE ...]          (default: every sample in the sheet)
#
# Prints sample, md5 of MH.tsv (sorted), md5 of calls.tsv (sorted), candidate sites, calls.
# Only checksums and counts are printed, no sequence data, so the output can be shared or
# committed. Compare two installations with:  diff <(scripts/checksums.sh S) reference.tsv
# ---------------------------------------------------------------------------
set -euo pipefail
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib.sh"
if [ $# -gt 0 ]; then SAMPLES=("$@"); else mapfile -t SAMPLES < <(grep -v '^#' "$SHEET" | cut -f1 | grep .); fi
printf "sample\tMH_md5\tcalls_md5\tcandidate_sites\tcalls\n"
for s in "${SAMPLES[@]}"; do
  d=$OUT/$s/call; mh=$d/$s.$LABEL.MH.tsv; cl=$d/$s.$LABEL.calls.tsv
  if [ ! -e "$mh" ]; then printf "%s\tNA\tNA\tNA\tNA\n" "$s"; continue; fi
  printf "%s\t%s\t%s\t%s\t%s\n" "$s" "$(LC_ALL=C sort "$mh" | md5sum | cut -d' ' -f1)" \
    "$(LC_ALL=C sort "$cl" | md5sum | cut -d' ' -f1)" "$(wc -l < "$mh")" "$(wc -l < "$cl")"
done
