#!/usr/bin/env bash
# ---------------------------------------------------------------------------
# Check the installation and the configuration before submitting anything.
#   scripts/check_setup.sh
# Every line reports OK or FAIL; the script exits non-zero if anything failed.
# ---------------------------------------------------------------------------
set -uo pipefail
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib.sh"
fail=0
chk () { if eval "$2" >/dev/null 2>&1; then printf "  OK    %s\n" "$1"; else printf "  FAIL  %s\n" "$1"; fail=1; fi; }
echo "pipeline: igenetech-umi-duplex $(repo_version)"
echo "config:   $CONFIG"
echo "== settings"
echo "        read structure $READ_STRUCTURE; adapter junction $ADAPTER_JUNCTION; FilterConsensusReads --min-reads $MIN_READS"
chk "MIN_READS ($MIN_READS)" "(check_min_reads)"
echo "== reference: $REF"
for x in "" .fai .bwt .sa .pac .ann .amb; do chk "$(basename "$REF")$x" "[ -r '$REF$x' ]"; done
chk "$(basename "${REF%.fasta}").dict" "[ -r '${REF%.fasta}.dict' ]"
echo "== BED: ${BED:-(not set)}"
chk "BED format and contigs" "(check_bed)"
[ -n "$BED" ] && [ -s "$BED" ] && echo "        $(wc -l < "$BED") intervals, $(awk '{s+=$3-$2} END{printf "%.0f kb", s/1000}' "$BED"), $(cut -f4 "$BED" | sort -u | grep -c . || true) genes"
echo "== environments ($ENVDIR)"
chk "agilent: fgbio 2.1.0" "[ \"\$($ENV_AG/bin/fgbio --version 2>&1 | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | head -1)\" = 2.1.0 ]"
for t in picard bwa samtools; do chk "agilent: $t" "[ -x '$ENV_AG/bin/$t' ]"; done
chk "umi: samtools, java"        "[ -x '$ENV_UMI/bin/samtools' ] && [ -x '$ENV_UMI/bin/java' ]"
chk "java8: java"                "[ -x '$ENV_J8/bin/java' ]"
chk "samtools019: samtools"      "[ -x '$ENV_S019/bin/samtools' ]"
chk "R: Rscript"                 "[ -x '$ENV_R/bin/Rscript' ]"
chk "conda module ($CONDA_MODULE)" "(conda_init)"
for e in "$ENV_AG" "$ENV_UMI" "$ENV_J8" "$ENV_S019" "$ENV_R"; do echo "        $(basename "$e"): $(pkg_versions "$e")"; done
echo "== ANNOVAR (ANNOTATE=$ANNOTATE)"
if [ "$ANNOTATE" = 1 ]; then
  chk "table_annovar.pl and databases ($HUMANDB)" "(check_annovar)"
  ( check_annovar ) 2>&1 | sed -n 's/^ERROR: /        /p'
  chk "umi: perl" "[ -x '$ENV_UMI/bin/perl' ]"
  echo "        protocol $ANNOVAR_PROTOCOL"
else
  echo "        (not used: calls are not annotated)"
fi
echo "== tools ($TOOLS)"
for f in "$NAIVECALLER" "$MHR" "$PILEUPFILTER/PileupFilter.class" "$PILEUPFILTER/Read.class"; do chk "$(basename "$f")" "[ -r '$f' ]"; done
# start each Java tool once: a missing library shows up as NoClassDefFoundError / ClassNotFoundException
noclass () {   # the tool's exit status is ignored (no arguments = usage error); only missing classes count
  [ -x "$1" ] || return 1
  local o; o=$("$@" 2>&1 < /dev/null || true)
  ! grep -qE 'NoClassDefFoundError|ClassNotFoundException|UnsupportedClassVersionError' <<< "$o"
}
chk "NaiveCaller starts (all libraries found)" "noclass '$ENV_J8/bin/java' -jar '$NAIVECALLER'"
chk "PileupFilter starts (Java version ok)"    "noclass '$ENV_UMI/bin/java' -classpath '$PILEUPFILTER' PileupFilter"
chk "R: yyxMosaicHunter and pryr load from the environment" \
    "r_clean '$ENV_R/bin/Rscript' -e 'suppressMessages({library(yyxMosaicHunter); library(pryr)})'"
[ -r "$YYX_TARBALL" ] || echo "        (tools/$(basename "$YYX_TARBALL") missing)"
echo "== sample sheet: $SHEET"
if [ -s "$SHEET" ]; then
  n=$(grep -vc '^#' "$SHEET"); echo "        $n samples"
  miss=$(grep -v '^#' "$SHEET" | cut -f2,3 | tr '\t,' '\n\n' | while read -r f; do [ -r "$f" ] || echo "$f"; done | head -3)
  chk "all FASTQs readable" "[ -z '$miss' ]"; [ -z "$miss" ] || echo "        e.g. $miss"
  if [ -z "$miss" ]; then
    lay=$(python3 "$REPO/scripts/check_fastq.py" "$SHEET" 2>&1); rc=$?
    chk "iGeneTech UMI layout in every sample (first 20,000 read pairs)" "[ $rc = 0 ]"
    sed 's/^/        /' <<< "$lay"
  fi
else
  echo "        (not created yet: python3 scripts/make_sheet.py \$SHEET <fastq dir>)"
fi
[ $fail = 0 ] && echo "all checks passed" || { echo "some checks failed"; exit 1; }
