#!/usr/bin/env bash
# Collect the calls of all finished samples (see collect_calls.py).
# Usage: scripts/collect_calls.sh   -> <OUT>/calls/all_calls.tsv, all_calls_annotated.tsv, per_sample.tsv
set -euo pipefail
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib.sh"
OUT=$OUT SHEET=$SHEET BED=$BED MIN_ALT=$MIN_ALT MIN_P=$MIN_P MAX_VAF=$MAX_VAF LABEL=$LABEL \
  python3 "$REPO/scripts/collect_calls.py"
