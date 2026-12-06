#!/usr/bin/env bash
# ---------------------------------------------------------------------------
# iGeneTech IGT UMI duplex pipeline for one sample: the fgbio duplex workflow (fgbio 2.1.0, steps
# of Agilent's step_by_step_fgbio_deduplication) from the raw FASTQs with the iGeneTech read
# structure, duplex consensus filtered with --min-reads $MIN_READS (4 2 2), overlapping mates
# clipped, MosaicHunter calling, then ANNOVAR annotation of the calls.
#
#   scripts/run_sample.sh <SAMPLE>        (FASTQs are read from the sample sheet)
#
#   1  FastqToSam                      2  ExtractUmisFromBam --read-structure $READ_STRUCTURE (6M1S+T 6M1S+T)
#   3  MarkIlluminaAdapters            3b move the adapter mark (XT) ADAPTER_JUNCTION (7) bases 5'
#   4-6 SamToFastq (clip XT) | bwa mem -p | MergeBamAlignment
#   7  GroupReadsByUmi (paired, edits 1, min-map-q 10)
#   8  CollectDuplexSeqMetrics         13 CallDuplexConsensusReads (min-reads 1)
#   14-16 realign consensus reads      17 SortSam queryname
#   18 FilterConsensusReads $MIN_READS 19-23 ClipBam --clip-overlapping-reads, coordinate sort
#   calling (scripts/call.sh)          annotation when ANNOTATE=1 (scripts/annotate.sh)
# Step numbers follow Agilent's document; docs/pipeline.md lists every parameter and the few
# deviations from the document. A step is skipped when its output is complete, so a failed
# sample can simply be resubmitted. With CLEAN=1 large intermediates are removed once the next
# step has succeeded; grouped.bam (raw reads with MI tags) and the consensus BAM are kept.
# ---------------------------------------------------------------------------
set -euo pipefail
S=${1:?usage: run_sample.sh <SAMPLE>}
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib.sh"
read -r R1 R2 < <(sheet_row "$S")
OUT_S=$OUT/$S; TMP=$OUT_S/tmp; MET=$OUT_S/metrics
mkdir -p "$OUT_S"/{bam,final,call} "$TMP" "$MET"
for f in "$REF" "$REF.fai" "${REF%.fasta}.dict" "$REF.bwt" "$REF.sa"; do [ -r "$f" ] || die "cannot read $f"; done
for f in ${R1//,/ } ${R2//,/ }; do [ -r "$f" ] || die "cannot read FASTQ $f"; done
check_bed
read -r RS1 RS2 RS3 <<< "$READ_STRUCTURE"
[ -n "${RS2:-}" ] && [ -z "${RS3:-}" ] || die "READ_STRUCTURE must hold two read structures (R1 R2), got '$READ_STRUCTURE'"
[[ $ADAPTER_JUNCTION =~ ^[0-9]+$ ]] || die "ADAPTER_JUNCTION must be a whole number, got '$ADAPTER_JUNCTION'"
check_min_reads
if [ "$ANNOTATE" = 1 ]; then check_annovar; fi
for t in fgbio picard bwa samtools; do [ -x "$ENV_AG/bin/$t" ] || die "$ENV_AG/bin/$t not found (create the agilent environment, see README)"; done

ORIG_PATH=$PATH; ORIG_JAVA_HOME=${JAVA_HOME:-}
use_agilent
FV=$(fgbio --version 2>&1 | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | head -1 || true)
[ "$FV" = "2.1.0" ] || die "expected fgbio 2.1.0 from $ENV_AG, got '$FV'"
say "START  $S"
echo "    R1: $R1"; echo "    R2: $R2"; echo "    BED: $BED"; echo "    REF: $REF"
{
  echo -e "pipeline\tigenetech-umi-duplex $(repo_version)"
  echo -e "date\t$(date '+%F %T')"
  echo -e "sample\t$S"; echo -e "R1\t$R1"; echo -e "R2\t$R2"
  echo -e "BED\t$BED\t$(md5sum < "$BED" | cut -d' ' -f1)"
  echo -e "REF\t$REF\tfai md5 $(md5sum < "$REF.fai" | cut -d' ' -f1)"
  echo -e "agilent env\t$(pkg_versions "$ENV_AG")"
  echo -e "thresholds\talt>=$MIN_ALT P>$MIN_P VAF<$MAX_VAF"
  echo -e "chemistry\tread structure $RS1 $RS2; adapter junction $ADAPTER_JUNCTION"
  echo -e "consensus filter\tFilterConsensusReads --min-reads $MIN_READS"
  if [ "$ANNOTATE" = 1 ]; then echo -e "annotation\tANNOVAR $ANNOVAR; humandb $HUMANDB; protocol $ANNOVAR_PROTOCOL; operation $ANNOVAR_OPERATION"
  else echo -e "annotation\tnone (ANNOTATE=0)"; fi
} > "$OUT_S/run_info.txt"

# several FASTQs per read (lanes) are concatenated; gzip files can be joined as they are
if [[ $R1 == *,* ]]; then
  F1=$TMP/R1.fastq.gz; F2=$TMP/R2.fastq.gz
  if [ ! -s "$OUT_S/bam/$S.unaligned.bam" ]; then cat ${R1//,/ } > "$F1"; cat ${R2//,/ } > "$F2"; fi
else
  F1=$R1; F2=$R2
fi

UB=$OUT_S/bam/$S.unaligned.bam
XB=$OUT_S/bam/$S.umi_extracted.bam
MB=$OUT_S/bam/$S.marked.bam
AB=$OUT_S/bam/$S.annotated.bam
G=$OUT_S/bam/$S.grouped.bam
U=$OUT_S/bam/$S.ds_cons_unmapped.bam
DS=$OUT_S/bam/${S}_ds.annotated.bam
QS=$OUT_S/bam/${S}_ds_query_sorted.bam
FINAL=$OUT_S/final/$S.$LABEL.bam
need () { local f; for f in "$@"; do ok "$f" && return 1; done; return 0; }
PIC="--VERBOSITY ERROR --VALIDATION_STRINGENCY SILENT --TMP_DIR $TMP"
FGB="--tmp-dir=$TMP --sam-validation-stringency=LENIENT"

# --- 1  FastqToSam ------------------------------------------------------------------
if ! need "$UB" "$XB" "$MB" "$AB" "$G" "$U" "$DS" "$QS" "$FINAL"; then say "1 FastqToSam (skipped)"; else
  say "1 FastqToSam"
  # shellcheck disable=SC2086
  picard -Xmx"$JX" FastqToSam $PIC --OUTPUT "$UB" --FASTQ "$F1" --FASTQ2 "$F2" \
    --SAMPLE_NAME "$S" --READ_GROUP_NAME A --PLATFORM ILLUMINA --LIBRARY_NAME "$S"
fi

# --- 2  ExtractUmisFromBam --------------------------------------------------------------
if ! need "$XB" "$MB" "$AB" "$G" "$U" "$DS" "$QS" "$FINAL"; then say "2 ExtractUmisFromBam (skipped)"; else
  say "2 ExtractUmisFromBam $RS1 $RS2"
  # shellcheck disable=SC2086
  fgbio -Xmx"$JX" $FGB ExtractUmisFromBam --input "$UB" --output "$XB" \
    --read-structure "$RS1" --read-structure "$RS2" \
    --molecular-index-tags ZA --molecular-index-tags ZB --single-tag RX
fi
if ok "$XB"; then gone "$UB"; [[ $R1 == *,* ]] && rm -f "$TMP/R1.fastq.gz" "$TMP/R2.fastq.gz"; fi

# --- 3  MarkIlluminaAdapters -------------------------------------------------------------
if ! need "$MB" "$AB" "$G" "$U" "$DS" "$QS" "$FINAL"; then say "3 MarkIlluminaAdapters (skipped)"; else
  say "3 MarkIlluminaAdapters"
  if [ "$ADAPTER_JUNCTION" -eq 0 ]; then
    # shellcheck disable=SC2086
    picard -Xmx"$JX" MarkIlluminaAdapters $PIC --INPUT "$XB" --OUTPUT "$MB" --METRICS "$MET/$S.adapter_metrics.txt"
  else
    # shellcheck disable=SC2086
    picard -Xmx"$JX" MarkIlluminaAdapters $PIC --INPUT "$XB" --OUTPUT "$TMP/marked0.bam" --METRICS "$MET/$S.adapter_metrics.txt"
    # Read-through reads carry ADAPTER_JUNCTION non-genomic bases (iGeneTech: A + the mate's 6 bp UMI)
    # between the insert and AGATCGGAAGAGC, where Picard places XT. Move XT that many bases 5' so that
    # SamToFastq clips them together with the adapter.
    say "3b move XT $ADAPTER_JUNCTION bases 5' (adapter junction)"
    samtools view -h "$TMP/marked0.bam" \
      | awk -v j="$ADAPTER_JUNCTION" 'BEGIN {OFS = "\t"} /^@/ {print; next}
          {for (i = 12; i <= NF; i++) if ($i ~ /^XT:i:/) {p = substr($i, 6) - j; if (p < 1) p = 1; $i = "XT:i:" p} print}' \
      | samtools view -b -o "$MB" -
    rm -f "$TMP/marked0.bam"
  fi
fi
if ok "$MB"; then gone "$XB"; fi

# --- 4-6  SamToFastq | bwa mem -p | MergeBamAlignment -----------------------------------
if ! need "$AB" "$G" "$U" "$DS" "$QS" "$FINAL"; then say "4-6 align (skipped)"; else
  say "4-5 SamToFastq (clip XT, min length 36) | bwa mem -p (no -M)"
  # shellcheck disable=SC2086
  picard -Xmx"$JX" SamToFastq $PIC --INPUT "$MB" --FASTQ /dev/stdout --INTERLEAVE true \
      --INCLUDE_NON_PF_READS true --CLIPPING_ACTION X --CLIPPING_ATTRIBUTE XT --CLIPPING_MIN_LENGTH 36 \
    | bwa mem -t "$THREADS" -p -R "@RG\tID:A\tPL:ILLUMINA\tSM:$S\tLB:$S" "$REF" /dev/stdin \
    | samtools view -b -o "$TMP/aligned.bam" -
  say "6 MergeBamAlignment"
  # shellcheck disable=SC2086
  picard -Xmx"$JX" MergeBamAlignment $PIC --OUTPUT "$AB" --ALIGNED_BAM "$TMP/aligned.bam" \
    --UNMAPPED_BAM "$MB" --REFERENCE_SEQUENCE "$REF" --SORT_ORDER coordinate --CREATE_INDEX true \
    --CLIP_ADAPTERS false --MAX_INSERTIONS_OR_DELETIONS -1 --EXPECTED_ORIENTATIONS FR
  rm -f "$TMP/aligned.bam"
fi
if ok "$AB"; then gone "$MB"; fi

# --- 7  GroupReadsByUmi --------------------------------------------------------------------
if ! need "$G" "$U" "$DS" "$QS" "$FINAL"; then say "7 GroupReadsByUmi (skipped)"; else
  say "7 GroupReadsByUmi"
  # shellcheck disable=SC2086
  fgbio -Xmx"$JX" $FGB GroupReadsByUmi --input="$AB" --output="$G" \
    --family-size-histogram="$MET/$S.tag-family-sizes.txt" \
    --edits=1 --strategy=paired --min-map-q=10 --raw-tag=RX --assign-tag=MI
fi
if ok "$G"; then gone "$AB" "${AB%.bam}.bai"; fi

# --- 8  CollectDuplexSeqMetrics --------------------------------------------------------------
if [ -s "$MET/$S.duplex_yield_metrics.txt" ]; then say "8 CollectDuplexSeqMetrics (skipped)"; else
  say "8 CollectDuplexSeqMetrics"
  # shellcheck disable=SC2086
  fgbio -Xmx"$JX" $FGB CollectDuplexSeqMetrics --input="$G" --output="$MET/$S" \
    --duplex-umi-counts=false --min-ab-reads=1 --min-ba-reads=1 --umi-tag=RX --mi-tag=MI || \
    echo "    (metrics step reported an error, likely the optional R plot; text outputs are kept)"
fi

# --- 13  CallDuplexConsensusReads -------------------------------------------------------------
if ! need "$U" "$DS" "$QS" "$FINAL"; then say "13 CallDuplexConsensusReads (skipped)"; else
  say "13 CallDuplexConsensusReads"
  # shellcheck disable=SC2086
  fgbio -Xmx"$JX" $FGB CallDuplexConsensusReads --input="$G" --output="$U" \
    --min-reads 1 --min-input-base-quality=10 --error-rate-pre-umi=45 --error-rate-post-umi=40 \
    --sort-order=queryname
fi

# --- 14-16  realign consensus reads -------------------------------------------------------------
if ! need "$DS" "$QS" "$FINAL"; then say "14-16 realign (skipped)"; else
  say "14-16 SamToFastq | bwa mem -p | MergeBamAlignment"
  # shellcheck disable=SC2086
  picard -Xmx"$JX" SamToFastq $PIC --INPUT "$U" --FASTQ /dev/stdout --INTERLEAVE true --INCLUDE_NON_PF_READS true \
    | bwa mem -t "$THREADS" -p -R "@RG\tID:A\tPL:ILLUMINA\tSM:$S\tLB:$S" "$REF" /dev/stdin \
    | samtools view -b -o "$TMP/ds.aligned.bam" -
  # shellcheck disable=SC2086
  picard -Xmx"$JX" MergeBamAlignment $PIC --OUTPUT "$DS" --ALIGNED_BAM "$TMP/ds.aligned.bam" \
    --UNMAPPED_BAM "$U" --REFERENCE_SEQUENCE "$REF" --SORT_ORDER coordinate --CREATE_INDEX true \
    --CLIP_ADAPTERS false --MAX_INSERTIONS_OR_DELETIONS -1 --EXPECTED_ORIENTATIONS FR \
    --ATTRIBUTES_TO_RETAIN X0 --ATTRIBUTES_TO_RETAIN ZS --ATTRIBUTES_TO_RETAIN ZI \
    --ATTRIBUTES_TO_RETAIN ZM --ATTRIBUTES_TO_RETAIN ZC --ATTRIBUTES_TO_RETAIN ZN \
    --ATTRIBUTES_TO_REVERSE cd --ATTRIBUTES_TO_REVERSE ce
  rm -f "$TMP/ds.aligned.bam"
fi
if ok "$DS"; then gone "$U"; fi

# --- 17  SortSam queryname (templates with duplicated primary records removed first) -------------
if ! need "$QS" "$FINAL"; then say "17 SortSam queryname (skipped)"; else
  samtools view -F 0x900 "$DS" \
    | awk '{r = (int($2 / 64) % 2) ? "R1" : "R2"; print $1 "\t" r}' | sort -S 4G -T "$TMP" | uniq -d | cut -f1 | sort -u \
    > "$OUT_S/bad_templates.txt"
  NBAD=$(wc -l < "$OUT_S/bad_templates.txt")
  echo "    templates with duplicated primary records: $NBAD"
  DS_IN=$DS
  if [ "$NBAD" -gt 0 ]; then
    samtools view -h "$DS" | awk 'NR==FNR {b[$1]=1; next} /^@/ || !($1 in b)' "$OUT_S/bad_templates.txt" - \
      | samtools view -b -o "$TMP/ds.clean.bam" -
    DS_IN=$TMP/ds.clean.bam
  fi
  say "17 SortSam queryname"
  # shellcheck disable=SC2086
  picard -Xmx"$JX" SortSam $PIC --INPUT "$DS_IN" --OUTPUT "$QS" --SORT_ORDER queryname
  rm -f "$TMP/ds.clean.bam"
fi

# --- 18-23  FilterConsensusReads, ClipBam, coordinate sort ------------------------------------
if ok "$FINAL"; then say "18-23 FCR + ClipBam (skipped)"; else
  say "18 FilterConsensusReads --min-reads $MIN_READS"
  # shellcheck disable=SC2086
  fgbio -Xmx"$JX" $FGB FilterConsensusReads --input="$QS" --output="$TMP/filtered.bam" --ref="$REF" \
    --min-reads $MIN_READS --min-base-quality=30 --max-base-error-rate=0.1 \
    --max-read-error-rate=0.05 --max-no-call-fraction=0.2
  say "19-21 SortSam queryname + ClipBam --clip-overlapping-reads"
  # shellcheck disable=SC2086
  picard -Xmx"$JX" SortSam $PIC --INPUT "$TMP/filtered.bam" --OUTPUT "$TMP/filtered_qs.bam" --SORT_ORDER queryname
  # shellcheck disable=SC2086
  fgbio -Xmx"$JX" $FGB ClipBam --input="$TMP/filtered_qs.bam" --output="$TMP/clipped.bam" --ref="$REF" \
    --clip-overlapping-reads=true -c Hard
  say "22-23 SortSam coordinate"
  # shellcheck disable=SC2086
  picard -Xmx"$JX" SortSam $PIC --INPUT "$TMP/clipped.bam" --OUTPUT "$FINAL" --SORT_ORDER coordinate
  samtools index "$FINAL"
  rm -f "$TMP/filtered.bam" "$TMP/filtered_qs.bam" "$TMP/clipped.bam"
fi
if ok "$FINAL"; then gone "$QS"; fi
echo "    reads after FCR $MIN_READS + ClipBam: $(samtools view -c "$FINAL")"
echo "    mean depth over the panel: $(samtools depth -a -b "$BED" "$FINAL" | awk '{s+=$3; n++} END{if(n) printf "%.0f", s/n}')"

# --- calling, outside env/agilent ---------------------------------------------------------------
export PATH=$ORIG_PATH
if [ -n "$ORIG_JAVA_HOME" ]; then export JAVA_HOME=$ORIG_JAVA_HOME; else unset JAVA_HOME; fi
unset LD_LIBRARY_PATH; hash -r
say "calling"
bash "$REPO/scripts/call.sh" "$S.$LABEL" "$FINAL" "$OUT_S/call"

rm -rf "$TMP"
if [ "$ANNOTATE" = 1 ]; then bash "$REPO/scripts/annotate.sh" "$S"; fi
say "DONE  $S"
