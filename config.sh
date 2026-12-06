# shellcheck shell=bash
# ---------------------------------------------------------------------------
# igenetech-umi-duplex configuration.
# Edit this file, or copy it per project and run the scripts with CONFIG=/path/to/copy.
# Every value can also be overridden from the environment (e.g. BED=... bash scripts/submit.sh).
# ---------------------------------------------------------------------------

# --- project ------------------------------------------------------------------
OUT=${OUT:-$PWD/out}                     # outputs: <OUT>/<sample>/, <OUT>/logs/, <OUT>/calls/
SHEET=${SHEET:-$OUT/samples.tsv}         # sample <TAB> R1[,R1,...] <TAB> R2[,R2,...]  (scripts/make_sheet.py)
BED=${BED:-}                             # target regions: hg38, chr-prefixed, no header; 4th column = gene

# --- reference (with .fai, .dict and bwa index) -----------------------------------
REF=${REF:-/home/mez150/reference/human_v38/human_v38.fasta}

# --- library chemistry: iGeneTech IGT UMI adapters (docs/pipeline.md, "Library structure") ------
# Each read: 6 bp UMI (list of 64) + T, then the insert. Read-through reads carry A + the mate's UMI
# (7 bases) between the insert and the adapter. Change only for a different chemistry.
READ_STRUCTURE=${READ_STRUCTURE:-"6M1S+T 6M1S+T"}
ADAPTER_JUNCTION=${ADAPTER_JUNCTION:-7}

# --- duplex consensus filter (FilterConsensusReads --min-reads) ------------------------
# "4 2 2": at least 4 reads per consensus, at least 2 from each strand. With 9-24 reads per strand in
# this chemistry, 96-99% of the consensus reads that pass "2 1 1" also pass "4 2 2" (docs/validation.md).
MIN_READS=${MIN_READS:-"4 2 2"}

# --- conda environments, created from envs/*.yml (see README) ----------------------
ENVDIR=${ENVDIR:-$REPO/.conda}
ENV_AG=${ENV_AG:-$ENVDIR/agilent}        # fgbio 2.1.0, Picard 3.5.0, bwa, samtools: all data processing
ENV_UMI=${ENV_UMI:-$ENVDIR/umi}          # calling: samtools, Java 11 for PileupFilter; Perl for ANNOVAR
ENV_J8=${ENV_J8:-$ENVDIR/java8}          # calling: Java 8 for NaiveCaller
ENV_S019=${ENV_S019:-$ENVDIR/samtools019}  # calling: samtools 0.1.19 mpileup
ENV_R=${ENV_R:-$ENVDIR/R}                # calling: mosaicHunterR.R
CONDA_MODULE=${CONDA_MODULE:-conda/miniforge3}   # no version: O2 renames it on upgrades

# --- calling thresholds (calls.tsv) -----------------------------------------------
MIN_ALT=${MIN_ALT:-4}                    # alt reads >= MIN_ALT
MIN_P=${MIN_P:-0.5}                      # P(mosaic) > MIN_P
MAX_VAF=${MAX_VAF:-0.3}                  # VAF < MAX_VAF (somatic; excludes germline)

# --- ANNOVAR annotation of the calls (scripts/annotate.sh) ------------------------------
# ANNOVAR is licensed software and not part of this repository. Defaults: the lab's installation and
# the protocol of the lab's pathogenicity pipeline (SIDS_Annot_v2).
ANNOTATE=${ANNOTATE:-1}                  # 1 = run_sample.sh annotates the calls; 0 = stop after calling
ANNOVAR=${ANNOVAR:-/n/data1/bch/genetics/huang/lab/mengyue/tools/annovar}   # folder with table_annovar.pl
HUMANDB=${HUMANDB:-$ANNOVAR/humandb38}
ANNOVAR_PROTOCOL=${ANNOVAR_PROTOCOL:-refGene,dbsnp151_common,gnomad40_exome,gnomad40_genome,clinvar_20221231,eve_mingyun,revel,cosmic70,icgc28}
ANNOVAR_OPERATION=${ANNOVAR_OPERATION:-g,f,f,f,f,f,f,f,f}

# --- resources ----------------------------------------------------------------------
THREADS=${SLURM_CPUS_PER_TASK:-8}        # keep 8 to reproduce docs/validation.md exactly (bwa batches)
JX=${JX:-40G}                            # Java heap for fgbio / Picard
CLEAN=${CLEAN:-1}                        # 1 = remove a large intermediate once the next step has succeeded
