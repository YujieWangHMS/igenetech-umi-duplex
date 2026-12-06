#!/usr/bin/env bash
# ---------------------------------------------------------------------------
# ANNOVAR annotation of the calls of one sample.
#
#   scripts/annotate.sh <SAMPLE>
#
# Input:  <OUT>/<sample>/call/<sample>.duplex.calls.tsv (scripts/call.sh)
# Output: <OUT>/<sample>/annot/<sample>.duplex.hg38_multianno.txt   ANNOVAR output, one row per call
#         <OUT>/<sample>/annot/<sample>.duplex.calls.annotated.tsv  the calls (alt reads, depth, VAF,
#                                                                   P(mosaic)) with the ANNOVAR columns
# table_annovar.pl -buildver hg38 -protocol $ANNOVAR_PROTOCOL -operation $ANNOVAR_OPERATION
# -nastring . -polish -remove, on the call sites (chr, pos, pos, ref, alt). Default protocol and
# databases: those of the lab's pathogenicity pipeline (SIDS_Annot_v2). Only annotation: no
# filtering by population frequency or pathogenicity. Skipped when the annotated table exists.
# ---------------------------------------------------------------------------
set -euo pipefail
S=${1:?usage: annotate.sh <SAMPLE>}
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib.sh"
CALLS=$OUT/$S/call/$S.$LABEL.calls.tsv
AD=$OUT/$S/annot; PRE=$AD/$S.$LABEL; RES=$PRE.calls.annotated.tsv
[ -e "$CALLS" ] || die "no calls for $S yet: $CALLS (run scripts/run_sample.sh first)"
if [ -s "$RES" ]; then say "annotation $S (skipped, $RES present)"; exit 0; fi
check_annovar
[ -x "$ENV_UMI/bin/perl" ] || die "$ENV_UMI/bin/perl not found (umi environment, see README)"
TMP=$AD/tmp; mkdir -p "$TMP"

# ANNOVAR input format: chr, start, end, ref, alt (1-based; one SNV per MH.tsv row)
awk -F'\t' -v OFS='\t' '{print $1, $2, $2, $3, $4}' "$CALLS" > "$TMP/$S.avinput"
N=$(wc -l < "$TMP/$S.avinput")
if [ "$N" -gt 0 ]; then
  say "annotation $S: ANNOVAR on $N calls"
  conda_init
  conda activate "$ENV_UMI"              # Perl; table_annovar.pl starts annotate_variation.pl with 'perl'
  perl "$ANNOVAR/table_annovar.pl" "$TMP/$S.avinput" "$HUMANDB/" -buildver hg38 -out "$TMP/$S.$LABEL" -remove \
    -protocol "$ANNOVAR_PROTOCOL" -operation "$ANNOVAR_OPERATION" -nastring . -polish
  mv "$TMP/$S.$LABEL.hg38_multianno.txt" "$PRE.hg38_multianno.txt"
else
  say "annotation $S: no calls"
  : > "$PRE.hg38_multianno.txt"
fi
python3 "$REPO/scripts/annotate_calls.py" "$S" "$CALLS" "$PRE.hg38_multianno.txt" > "$TMP/annotated.tsv"
mv "$TMP/annotated.tsv" "$RES"
rm -rf "$TMP"
say "annotation $S DONE: $RES"
