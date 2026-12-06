#!/usr/bin/env bash
# ---------------------------------------------------------------------------
# Submit samples of the sheet as a SLURM job array.
#
#   scripts/submit.sh [ARRAY]            whole pipeline (processing, calling, annotation); e.g. 1-6, 3, 2,5
#   scripts/submit.sh annotate [ARRAY]   ANNOVAR annotation only, for samples whose calling has finished
#
# ARRAY indexes the samples of the sheet (1 = first sample; default: every sample). Resources can
# be overridden: PART (medium; annotate: short), TIME (3-00:00; annotate: 12:00:00),
# MEM (64G; annotate: 16G), CPUS (8; annotate: 2).
# One log per sample: <OUT>/logs/<sample>.log (annotate: <sample>.annotate.log)
# ---------------------------------------------------------------------------
set -euo pipefail
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib.sh"
[ -s "$SHEET" ] || die "sample sheet $SHEET is empty or missing (scripts/make_sheet.py)"
check_bed
check_min_reads
N=$(grep -vc '^#' "$SHEET")
if [ "${1:-}" = annotate ]; then
  check_annovar
  STEP=annotate; JOB=igt_annot; LOG=.annotate.log; shift
  PART=${PART:-short}; TIME=${TIME:-12:00:00}; MEM=${MEM:-16G}; CPUS=${CPUS:-2}
else
  if [ "$ANNOTATE" = 1 ]; then check_annovar; fi
  STEP=run_sample; JOB=igt_duplex; LOG=.log
  PART=${PART:-medium}; TIME=${TIME:-3-00:00}; MEM=${MEM:-64G}; CPUS=${CPUS:-8}
fi
ARRAY=${1:-1-$N}
mkdir -p "$OUT/logs"
echo "submitting $STEP.sh for samples $ARRAY of $N from $SHEET   ($PART, $TIME, $MEM, $CPUS CPUs)"
echo "outputs: $OUT"
sbatch -J "$JOB" -p "$PART" -t "$TIME" -c "$CPUS" --mem "$MEM" --array="$ARRAY" \
  -o "$OUT/logs/slurm_%A_%a.out" --export=ALL,CONFIG="$CONFIG",SHEET="$SHEET",OUT="$OUT",BED="$BED",ANNOTATE="$ANNOTATE" \
  --wrap "S=\$(awk -F'\t' -v n=\"\$SLURM_ARRAY_TASK_ID\" '!/^#/ && NF {i++; if (i == n) {print \$1; exit}}' '$SHEET'); bash '$REPO/scripts/$STEP.sh' \"\$S\" >> '$OUT/logs/'\"\$S\"'$LOG' 2>&1"
