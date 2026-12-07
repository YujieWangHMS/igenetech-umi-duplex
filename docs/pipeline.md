# Pipeline steps (v1.0.0, unchanged in v1.0.1)

Scripts: `scripts/run_sample.sh` (steps 1–23), `scripts/call.sh` (calling), `scripts/annotate.sh`
(ANNOVAR, when `ANNOTATE=1`). Step numbers follow Agilent's document *step_by_step_fgbio_deduplication*
(fgbio 2.1.0); the workflow itself is not specific to Agilent libraries. Only steps 2, 3b and 18 have
settings that differ from agilent-max-duplex v1.1.0 (`READ_STRUCTURE`, `ADAPTER_JUNCTION`, `MIN_READS`).
All data processing runs in the `agilent` environment: fgbio 2.1.0, Picard 3.5.0, bwa 0.7.19,
samtools 1.24.

## Library structure (iGeneTech IGT UMI adapters)

Each read starts with a 6 bp UMI from a fixed list of 64 sequences (pairwise Hamming distance ≥ 3)
and a T that pairs with the A-tail, then the insert (vendor product sheet PIS220631). The fgbio read
structure is therefore `6M1S+T` for both reads (M = UMI, S = skipped, T = template).

| | iGeneTech IGT UMI | Agilent XT HS2 / MAX |
|---|---|---|
| UMI | 6 bp from a list of 64 | 3 bp random (MBC) |
| after the UMI | 1 fixed T | 2 variable "dark" bases |
| insert starts at | base 8 | base 6 |
| read structure | `6M1S+T 6M1S+T` | `3M2S+T 3M2S+T` |
| bases between insert and adapter in read-through reads | 7 (A + reverse complement of the mate's UMI) | 0 |

Checked on the first 200,000 read pairs of each of the five iGeneTech MRD demo samples (NovaSeq, 2 × 150):

- 99 % of R1 and 97 % of R2 start with a listed UMI, a further 0.4 % (R1) and 1.6–2.4 % (R2) with one
  mismatch; base 7 is T in ≥ 98.8 %. All 4,096 UMI pairs occur. The list is not used for correction;
  `GroupReadsByUmi --edits 1` groups UMIs with one mismatch.
- In reads that run into the adapter (9–12 % of reads), the insert is followed by A, the reverse
  complement of the mate's UMI and AGATCGGAAGAGC (99.5 % of resolved read-through pairs). Picard places
  the adapter mark `XT` at the start of AGATCGGAAGAGC, so the 7 bases before it would not be clipped;
  `ADAPTER_JUNCTION=7` (step 3b) moves `XT` to the end of the insert.

With Agilent's read structure (`3M2S+T`) on these libraries, the last UMI base and the T stay at the
5′ end of every read. They are the same on both strands of a molecule, so duplex consensus keeps them,
and they appear as recurrent low-VAF calls with alt T next to fragment starts (docs/validation.md,
section 2). `scripts/check_fastq.py` (run by `check_setup.sh`) checks the layout of every sample.

## Processing (`scripts/run_sample.sh`)

| step | tool | parameters |
|---|---|---|
| 1 | Picard FastqToSam | read group A, platform ILLUMINA, sample and library = sample name |
| 2 | fgbio ExtractUmisFromBam | `--read-structure 6M1S+T --read-structure 6M1S+T` (`READ_STRUCTURE`), `--molecular-index-tags ZA ZB`, `--single-tag RX` |
| 3 | Picard MarkIlluminaAdapters | defaults |
| 3b | samtools view \| awk | the adapter mark `XT` is moved `ADAPTER_JUNCTION` (7) bases 5′ (minimum position 1) |
| 4–5 | Picard SamToFastq → bwa mem | `--CLIPPING_ATTRIBUTE XT --CLIPPING_ACTION X --CLIPPING_MIN_LENGTH 36 --INTERLEAVE true --INCLUDE_NON_PF_READS true`; `bwa mem -p` (no `-M`), `THREADS` (8) threads |
| 6 | Picard MergeBamAlignment | `--CLIP_ADAPTERS false --MAX_INSERTIONS_OR_DELETIONS -1 --EXPECTED_ORIENTATIONS FR`, coordinate sorted |
| 7 | fgbio GroupReadsByUmi | `--strategy paired --edits 1 --min-map-q 10 --raw-tag RX --assign-tag MI` |
| 8 | fgbio CollectDuplexSeqMetrics | `--duplex-umi-counts false --min-ab-reads 1 --min-ba-reads 1` |
| 13 | fgbio CallDuplexConsensusReads | `--min-reads 1 --min-input-base-quality 10 --error-rate-pre-umi 45 --error-rate-post-umi 40` |
| 14–16 | SamToFastq → bwa mem -p → MergeBamAlignment | consensus tags retained: X0 ZS ZI ZM ZC ZN; reversed: cd ce |
| 17 | Picard SortSam | queryname |
| 18 | fgbio FilterConsensusReads | `--min-reads 4 2 2` (`MIN_READS`) `--min-base-quality 30 --max-base-error-rate 0.1 --max-read-error-rate 0.05 --max-no-call-fraction 0.2` |
| 19–21 | SortSam queryname → fgbio ClipBam | `--clip-overlapping-reads true -c Hard` |
| 22–23 | Picard SortSam | coordinate, indexed: `final/<sample>.duplex.bam` |

Steps 9–12 of the document (plots and optional checks) are not run.

### Differences from Agilent's document

- **Steps 2 and 3b**: iGeneTech read structure and adapter junction (above).
- **FilterConsensusReads `--min-reads 4 2 2`** (Agilent's default is `2 1 1`): at least 4 reads per
  duplex consensus, at least 2 from each strand ("m2" in the lab's Agilent work). In the demo data the
  consensus reads had a median of 9–24 reads per strand, and 96–99 % of the consensus reads that pass
  `2 1 1` also passed `4 2 2`, so the two settings give nearly the same reads and calls
  (docs/validation.md). The setting is `MIN_READS` in config.sh.
- **ClipBam** is added after filtering, so a base covered by both mates of a pair counts once.
- **Steps 4–5 and 14–15** pipe the bwa output straight into BAM instead of writing a SAM file;
  the alignments are the same.
- **Before step 17**, templates with a duplicated primary record are removed (a safeguard).
- **Step 8** may report an error from its optional R plot; the text metrics are written regardless.

bwa mem reads its input in batches whose size depends on the number of threads, and the insert-size
model used for pairing is estimated per batch. Results are reproduced exactly with the same
`THREADS` (the validation used 8).

## Calling (`scripts/call.sh`)

| step | tool | parameters |
|---|---|---|
| 1 | samtools view | `-F 3840` (drop secondary, QC-fail, duplicate, supplementary) |
| 2 | NaiveCaller | `-P 0 -q 20 -Q 40` within the BED; candidate sites = ≥ 2 alleles observed |
| 3 | samtools 0.1.19 mpileup → PileupFilter | `-s -B -Q 0 -q 0`; PileupFilter base quality ≥ 20, mapping quality ≥ 40 |
| 4 | mosaicHunterR.R | posterior probability of a mosaic variant |

`calls.tsv`: alt reads ≥ 4, P(mosaic) > 0.5, VAF < 0.3 (`MIN_ALT`, `MIN_P`, `MAX_VAF` in config.sh).
The VAF cap removes germline variants. The calling chain is that of agilent-max-duplex, unchanged.

Environments: `umi` (samtools 1.15.1, Java 11 for PileupFilter), `java8` (NaiveCaller),
`samtools019` (samtools 0.1.19), `R` (R 4.5.3).

For MRD at known hotspots, the per-position counts in `call/<sample>.duplex.NC.tsv` (columns
Chrom, Pos, Ref, Depth, HighQualDepth, Cnt_A/T/G/C, hQCnt_A/T/G/C) show alt reads below the call
threshold of 4, which `calls.tsv` does not.

## Annotation (`scripts/annotate.sh`)

| step | tool | parameters |
|---|---|---|
| 1 | awk | call sites of `calls.tsv` as ANNOVAR input: chr, pos, pos, ref, alt |
| 2 | ANNOVAR table_annovar.pl | `-buildver hg38 -protocol $ANNOVAR_PROTOCOL -operation $ANNOVAR_OPERATION -nastring . -polish -remove`, databases in `HUMANDB`; Perl of the `umi` environment |
| 3 | scripts/annotate_calls.py | joins the ANNOVAR columns to the calls (by chr, pos, ref, alt): `annot/<sample>.duplex.calls.annotated.tsv` |

Default protocol and databases are those of the lab's pathogenicity pipeline (SIDS_Annot_v2, step 2):
`refGene,dbsnp151_common,gnomad40_exome,gnomad40_genome,clinvar_20221231,eve_mingyun,revel,cosmic70,icgc28`
with operations `g,f,f,f,f,f,f,f,f`, in `/n/data1/bch/genetics/huang/lab/mengyue/tools/annovar/humandb38`.
That pipeline gives ANNOVAR a VCF (`-vcfinput`); here the sites are given directly, which gives the
same annotation for SNVs. The later steps of that pipeline (removal of common and dbSNP variants,
SpliceAI, cohort filters, pathogenicity criteria) are not run.

## Intermediate files

With `CLEAN=1` (default) each large intermediate is deleted once the next step has finished.
Kept per sample: `grouped.bam` (raw reads with MI tags), `_ds.annotated.bam` (aligned duplex
consensus before filtering), the final BAM, and the calling and annotation outputs.
