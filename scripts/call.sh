#!/usr/bin/env bash
# ---------------------------------------------------------------------------
# MosaicHunter calling chain on a finished BAM:
#   samtools view -F 3840 -> NaiveCaller (-P 0 -q 20 -Q 40) -> sites with >= 2 alleles
#   -> samtools 0.1.19 mpileup (-s -B -Q 0 -q 0) -> PileupFilter (BQ 20, MQ 40) -> mosaicHunterR.R
#
#   scripts/call.sh <LABEL> <BAM> <OUTDIR>
#
# Writes <OUTDIR>/<LABEL>.MH.tsv (all candidate sites) and <LABEL>.calls.tsv
# (alt >= MIN_ALT, P(mosaic) > MIN_P, VAF < MAX_VAF; MH.tsv counts minus 1).
# PileupFilter is compiled for Java 11 and runs on the umi environment's Java;
# NaiveCaller runs on Java 8. R uses only the R environment's library (r_clean in lib.sh).
# ---------------------------------------------------------------------------
set -euo pipefail
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib.sh"
LABEL=${1:?usage: call.sh <LABEL> <BAM> <OUTDIR>}; BAMIN=${2:?}; CO=${3:?}
TMP=$CO/tmp.$LABEL
mkdir -p "$CO" "$TMP"
for f in "$BAMIN" "$REF" "$BED" "$NAIVECALLER" "$MHR" "$PILEUPFILTER/PileupFilter.class" \
         "$ENV_J8/bin/java" "$ENV_UMI/bin/java"; do
  [ -r "$f" ] || die "cannot read $f"
done
if [ -s "$CO/$LABEL.MH.tsv" ]; then say "calling $LABEL (skipped, MH.tsv present)"; exit 0; fi

conda_init
conda activate "$ENV_UMI"
say "calling $LABEL  1/4 filter (-F 3840)"
FINAL=$TMP/$LABEL.final.bam
samtools view -h -F 3840 "$BAMIN" | samtools view -b -o "$FINAL" -
samtools index "$FINAL"

say "calling $LABEL  2/4 NaiveCaller"
"$ENV_J8/bin/java" -Xmx32G -jar "$NAIVECALLER" \
  -r "$REF" -b "$FINAL" -e "$BED" -P 0 -q 20 -Q 40 -o "$CO/$LABEL.NC.tsv"
grep -v "^Chrom" "$CO/$LABEL.NC.tsv" \
  | awk '{sum=0; if($6>0)sum++; if($7>0)sum++; if($8>0)sum++; if($9>0)sum++;
          if(sum>=2){OFS="\t"; print $1,$2-1,$2}}' > "$TMP/cand.bed"
echo "    candidate sites: $(wc -l < "$TMP/cand.bed")"

say "calling $LABEL  3/4 mpileup + PileupFilter"
conda activate "$ENV_S019"
samtools mpileup -f "$REF" -s -B -Q 0 -q 0 "$FINAL" -l "$TMP/cand.bed" \
  | "$ENV_UMI/bin/java" -classpath "$PILEUPFILTER" PileupFilter \
      --minbasequal=20 --minmapqual=40 --asciibase=33 --filtered=1 \
  | gzip > "$CO/$LABEL.pileup.gz"
conda activate "$ENV_UMI"
zcat "$CO/$LABEL.pileup.gz" \
  | awk '{OFS="\t"; print $1,$2-1,$2,$3,$12,$15,$16 "." $17,$18 "." $19,$20 "." $21}' \
  | sed -e 's/|/~/g' > "$TMP/mh.temp"

say "calling $LABEL  4/4 mosaicHunterR"
if [ -s "$TMP/mh.temp" ]; then
  conda activate "$ENV_R"
  r_clean Rscript "$MHR" "$TMP/mh.temp" "$TMP/$LABEL.MH.tsv"   # environment library only
  mv "$TMP/$LABEL.MH.tsv" "$CO/$LABEL.MH.tsv"
else
  echo "    no candidate sites passed the pileup filter; writing an empty MH.tsv"
  : > "$CO/$LABEL.MH.tsv"
fi
awk -F'\t' -v a="$MIN_ALT" -v p="$MIN_P" -v v="$MAX_VAF" \
  '{v6=$6-1; v7=$7-1; v8=$8-1; d=v6+v7+v8} d>0 && v7>=a && v7/d<v && 10^$12>p' \
  "$CO/$LABEL.MH.tsv" > "$CO/$LABEL.calls.tsv"
echo "    MH.tsv rows: $(wc -l < "$CO/$LABEL.MH.tsv")   calls (alt>=$MIN_ALT, P>$MIN_P, VAF<$MAX_VAF): $(wc -l < "$CO/$LABEL.calls.tsv")"
rm -rf "$TMP"
say "calling $LABEL DONE"
