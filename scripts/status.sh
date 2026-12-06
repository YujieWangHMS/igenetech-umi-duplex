#!/usr/bin/env bash
# ---------------------------------------------------------------------------
# Progress of every sample in the sheet: the last finished step, the number of calls once called,
# and whether the calls have been annotated.
#   scripts/status.sh
# ---------------------------------------------------------------------------
set -uo pipefail
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib.sh"
last_step () { local best="-" x; for x in $1; do [ -e "${x#*:}" ] && best=${x%%:*}; done; echo "$best"; }
printf "%-4s %-18s %-24s %s\n" "no." "sample" "status" "annotated"
n=0
grep -v '^#' "$SHEET" | cut -f1 | while read -r s; do
  [ -n "$s" ] || continue
  n=$((n + 1)); F=$OUT/$s
  st=$(last_step "unaligned:$F/bam/$s.unaligned.bam umi:$F/bam/$s.umi_extracted.bam marked:$F/bam/$s.marked.bam aligned:$F/bam/$s.annotated.bam grouped:$F/bam/$s.grouped.bam consensus:$F/bam/$s.ds_cons_unmapped.bam realigned:$F/bam/${s}_ds.annotated.bam qsorted:$F/bam/${s}_ds_query_sorted.bam final:$F/final/$s.$LABEL.bam.bai called:$F/call/$s.$LABEL.calls.tsv")
  [ "$st" = called ] && st="called ($(wc -l < "$F/call/$s.$LABEL.calls.tsv") calls)"
  an=-; [ -s "$F/annot/$s.$LABEL.calls.annotated.tsv" ] && an=yes
  printf "%-4s %-18s %-24s %s\n" "$n" "$s" "$st" "$an"
done
