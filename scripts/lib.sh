# shellcheck shell=bash
# Shared functions; sourced by every script. Loads config.sh (or $CONFIG).
REPO=${REPO:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}
CONFIG=${CONFIG:-$REPO/config.sh}
# shellcheck disable=SC1090
source "$CONFIG"
TOOLS=$REPO/tools
NAIVECALLER=$TOOLS/NaiveCaller/NaiveCaller.jar   # with the libraries it loads from tools/NaiveCaller/
MHR=$TOOLS/mosaicHunterR.R
PILEUPFILTER=$TOOLS/pileupfilter
LABEL=duplex                                     # <sample>.duplex.bam, <sample>.duplex.calls.tsv, ...

say  () { echo "[$(date '+%F %T')] --- $* ---"; }
die  () { echo "ERROR: $*" >&2; exit 1; }
ok   () { [ -s "$1" ] && samtools quickcheck "$1" 2>/dev/null; }     # complete BAM (EOF block present)
gone () { if [ "$CLEAN" = 1 ]; then rm -f "$@"; fi; }

sheet_row () {                           # "R1 R2" of a sample (each may be a comma-separated list)
  local row; row=$(awk -F'\t' -v s="$1" '!/^#/ && $1==s {print $2 "\t" $3; exit}' "$SHEET")
  [ -n "$row" ] || die "sample $1 not found in $SHEET"
  echo "$row"
}
conda_init () {
  command -v conda >/dev/null 2>&1 || module load "$CONDA_MODULE" >/dev/null 2>&1 || true
  command -v conda >/dev/null 2>&1 || die "conda not found: 'module load $CONDA_MODULE' failed"
  # shellcheck disable=SC1091
  source "$(conda info --base)/etc/profile.d/conda.sh"
}
use_agilent () {                         # tools and Java of the agilent environment, current shell only
  export PATH="$ENV_AG/bin:$PATH"
  if [ -x "$ENV_AG/lib/jvm/bin/java" ]; then export JAVA_HOME="$ENV_AG/lib/jvm"; else unset JAVA_HOME; fi
  hash -r
}
pkg_versions () {                        # versions of key packages of a conda env, from conda-meta
  ls "$1/conda-meta" 2>/dev/null | sed -n -E 's/^(fgbio|picard|bwa|samtools|openjdk|r-base|perl)-([0-9][^-]*)-.*\.json$/\1 \2/p' | sort -u | tr '\n' ';'
}
r_clean () {   # run an R command with the environment's own library only (no personal library, ~/.Renviron or ~/.Rprofile)
  env R_ENVIRON_USER=/dev/null R_PROFILE_USER=/dev/null R_LIBS_USER=/nonexistent R_LIBS= "$@"
}
YYX_TARBALL=$TOOLS/yyxMosaicHunter_0.1.4.tar.gz
repo_version () { git -C "$REPO" describe --tags --always --dirty 2>/dev/null || echo "unknown"; }
check_bed () {                           # hg38 chr-prefixed BED without header, contigs present in the reference
  [ -n "$BED" ] && [ -s "$BED" ] || die "BED is not set or empty (set BED in config.sh)"
  local bad; bad=$(awk -F'\t' '!(NF>=3 && $1 ~ /^chr/ && $2 ~ /^[0-9]+$/ && $3 ~ /^[0-9]+$/ && $3 > $2)' "$BED" | head -3)
  [ -z "$bad" ] || die "BED has lines that are not chr<TAB>start<TAB>end (header or malformed), e.g.: $bad"
  local miss; miss=$(cut -f1 "$BED" | sort -u | grep -vxF -f <(cut -f1 "$REF.fai") | head -3 || true)
  [ -z "$miss" ] || die "BED contigs not in the reference: $miss"
}
check_min_reads () {                     # MIN_READS = three whole numbers, e.g. "4 2 2"
  [[ $MIN_READS =~ ^[0-9]+\ [0-9]+\ [0-9]+$ ]] || die "MIN_READS must be three whole numbers like \"4 2 2\", got '$MIN_READS'"
}
check_annovar () {                       # table_annovar.pl, one database file per protocol, matching operations
  [ -r "$ANNOVAR/table_annovar.pl" ] && [ -r "$ANNOVAR/annotate_variation.pl" ] || die "ANNOVAR not found in '$ANNOVAR' (set ANNOVAR, or ANNOTATE=0)"
  local np no p
  np=$(tr ',' '\n' <<< "$ANNOVAR_PROTOCOL" | grep -c .); no=$(tr ',' '\n' <<< "$ANNOVAR_OPERATION" | grep -c .)
  [ "$np" = "$no" ] || die "ANNOVAR_PROTOCOL has $np entries but ANNOVAR_OPERATION has $no"
  local -a P O; local i
  IFS=, read -r -a P <<< "$ANNOVAR_PROTOCOL"; IFS=, read -r -a O <<< "$ANNOVAR_OPERATION"
  for i in "${!P[@]}"; do
    p=${P[$i]}
    [ -r "$HUMANDB/hg38_$p.txt" ] || die "ANNOVAR database missing: $HUMANDB/hg38_$p.txt"
    if [ "${O[$i]}" = g ]; then [ -r "$HUMANDB/hg38_${p}Mrna.fa" ] || die "ANNOVAR database missing: $HUMANDB/hg38_${p}Mrna.fa"; fi
  done
}
