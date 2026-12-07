# igenetech-umi-duplex

Somatic SNV calling for **iGeneTech IGT UMI** duplex panels (e.g. the iGeneTech MRD panel) on the O2 cluster.

Raw FASTQs are processed with the **fgbio duplex workflow** (fgbio 2.1.0, the steps of Agilent's
*step_by_step_fgbio_deduplication*) using the iGeneTech read structure (`6M1S+T 6M1S+T`). Duplex
consensus reads are filtered with `--min-reads 4 2 2`, overlapping mates are clipped, variants are
called with the lab's **MosaicHunter** chain, and the calls are annotated with **ANNOVAR**.
A call is a site with at least 4 alt reads, P(mosaic) > 0.5 and VAF < 30%.

Current version: **v1.0.1** (documentation only; the pipeline is that of v1.0.0). It is the iGeneTech configuration of
[agilent-max-duplex](https://github.com/YujieWangHMS/agilent-max-duplex) v1.1.0 with the library
chemistry settings (branch `igenetech-chemistry`), frozen as its own pipeline: one consensus level
instead of m2 + m1, and ANNOVAR annotation added. Processing and calling commands are those used for
the iGeneTech MRD demo data. Changes: [docs/CHANGELOG.md](docs/CHANGELOG.md). Every step and the library
structure: [docs/pipeline.md](docs/pipeline.md). Results on the demo data and how to check an
installation: [docs/validation.md](docs/validation.md).

Not included: indel calling, and filtering of the calls by population frequency or pathogenicity.

## Requirements

- O2 (SLURM) with the `conda/miniforge3` module
- hg38 reference with `.fai`, `.dict` and bwa index. Default:
  `/home/mez150/reference/human_v38/human_v38.fasta` (hg38 with alt and HLA contigs).
  Use the same reference to reproduce results exactly.
- A target BED: hg38, `chr`-prefixed, no header, 4th column = gene name
- Raw paired FASTQs of iGeneTech IGT UMI libraries, with the UMIs still in the reads
  (`scripts/check_setup.sh` checks the layout)
- For the annotation: read access to an ANNOVAR installation with hg38 databases. Default: the lab's
  (`/n/data1/bch/genetics/huang/lab/mengyue/tools/annovar`). ANNOVAR is licensed software and is not part
  of this repository. Without it, set `ANNOTATE=0`.

## Install

```bash
git clone https://github.com/YujieWangHMS/igenetech-umi-duplex.git
cd igenetech-umi-duplex
bash scripts/setup_envs.sh        # five conda environments in $ENVDIR (default .conda/), plus the R package yyxMosaicHunter
bash scripts/check_setup.sh       # after setting OUT, BED and ENVDIR (see Configure and Run)
```

**Existing environments on O2.** The environments are the same as those of agilent-max-duplex (same
`envs/*.yml`). On O2, a copy that already works is in `/n/scratch/users/y/yuw469/MTLE_P2/env`; it was
used for the validation in [docs/validation.md](docs/validation.md). To use it instead of creating new
environments, skip `setup_envs.sh` and set, in every shell that runs the pipeline:

```bash
export ENVDIR=/n/scratch/users/y/yuw469/MTLE_P2/env
```

That folder is on scratch, where files not used for 30 days are deleted. For long-term use, create
the environments in a permanent folder and keep that `ENVDIR` from then on, e.g.
`export ENVDIR=/n/data1/<lab folder>/conda_igt; bash scripts/setup_envs.sh`.

`setup_envs.sh` creates the environments from `envs/*.yml` (versions without build strings) in
`ENVDIR`. If an environment cannot be solved, `envs/*.explicit.txt` reproduce the original environments
exactly on linux-64: `conda create -p $ENVDIR/<env> --file envs/<env>.explicit.txt`, then
`bash scripts/install_r_packages.sh`. The pipeline runs R with the environment's library only, so
packages in a personal R library are never used. The lab tools used for calling are in `tools/`
(see `tools/README.md`).

## Configure

Edit `config.sh`, or keep one copy per project and run the scripts with `CONFIG=/path/to/copy`.
Every setting can also be given on the command line.

| setting | meaning |
|---|---|
| `OUT` | output folder of the project |
| `BED` | target regions |
| `REF` | reference FASTA (default above) |
| `MIN_READS` | FilterConsensusReads `--min-reads` (default `4 2 2`; `2 1 1` is Agilent's default) |
| `ANNOTATE`, `ANNOVAR`, `HUMANDB`, `ANNOVAR_PROTOCOL`, `ANNOVAR_OPERATION` | annotation (defaults: the lab's ANNOVAR and the protocol of the lab's pathogenicity pipeline) |
| `ENVDIR` | the conda environments (default `.conda/` in the repository; existing copy on O2: see Install) |

`READ_STRUCTURE` (`6M1S+T 6M1S+T`) and `ADAPTER_JUNCTION` (7) describe the iGeneTech library; change
them only for another chemistry.

## Run

```bash
export OUT=/n/scratch/users/x/xyz123/my_project BED=/path/to/targets.bed
export ENVDIR=/n/scratch/users/y/yuw469/MTLE_P2/env     # or your own environments (see Install)

python3 scripts/make_sheet.py $OUT/samples.tsv /path/to/fastq_folder   # 1. sample sheet
bash scripts/check_setup.sh                                           # 2. check everything
bash scripts/submit.sh                                                # 3. all samples (or e.g. 1-3)
bash scripts/status.sh                                                # 4. progress
bash scripts/collect_calls.sh                                         # 5. all calls in one table
```

These variables are not remembered: set them again in a new shell, or keep them in a copy of
`config.sh` and run the scripts with `CONFIG=/path/to/copy`.

`make_sheet.py` recognises Illumina file names (`S1_S1_L001_R1_001.fastq.gz`; index files are
ignored and several lanes of a sample are joined) and one folder per sample
(`S1/S1_1.fastq.gz`). Review the sheet before submitting.

Each sample is one SLURM job (default 8 CPUs, 64 GB, medium partition). The iGeneTech MRD demo samples
(3.4–4.1 million read pairs) need far less; e.g. `PART=short TIME=12:00:00 bash scripts/submit.sh`.
A failed sample can be resubmitted as it is (`bash scripts/submit.sh 3`): finished steps are skipped.
Log of each sample: `$OUT/logs/<sample>.log`.

Calls made with `ANNOTATE=0`, or before ANNOVAR was available, can be annotated later:
`bash scripts/submit.sh annotate` (or e.g. `annotate 3`; short partition, 16 GB).

## Outputs

| file | content |
|---|---|
| `S1/call/S1.duplex.calls.tsv` | the calls |
| `S1/call/S1.duplex.MH.tsv` | every candidate site scored by MosaicHunter |
| `S1/call/S1.duplex.NC.tsv` | per-position base counts in the BED (NaiveCaller) |
| `S1/annot/S1.duplex.calls.annotated.tsv` | the calls with alt reads, depth, VAF, P(mosaic) and the ANNOVAR columns |
| `S1/annot/S1.duplex.hg38_multianno.txt` | ANNOVAR output for the call sites |
| `S1/final/S1.duplex.bam` | duplex consensus reads used for calling |
| `S1/bam/S1.grouped.bam` | raw reads with UMI family tags (for read-level checks) |
| `S1/metrics/` | duplex family-size and yield metrics, adapter metrics |
| `S1/run_info.txt` | pipeline version, inputs, reference and BED checksums, settings, tool versions |
| `calls/all_calls.tsv` | calls of all samples, with the gene of the BED |
| `calls/all_calls_annotated.tsv` | calls of all annotated samples, with the ANNOVAR columns |
| `calls/per_sample.tsv` | calls, candidate sites and annotation status of every sample |

Columns of `MH.tsv` / `calls.tsv`: chr, pos, ref, alt, ., ref+1, alt+1, other+1, …, log10 P(mosaic)
in column 12. Counts are stored plus one; subtract 1. The tables in `calls/` and `annot/` already
give the counts minus 1.

ANNOVAR columns with the default protocol: gene-based annotation (refGene: Func, Gene, GeneDetail,
ExonicFunc, AAChange), dbSNP 151 common, gnomAD v4.0 exome and genome frequencies, ClinVar
(2022-12-31), EVE, REVEL, COSMIC v70 and ICGC 28. `.` = no entry. These are annotations only; no call
is removed because of them.

## Checking a new installation

Run the iGeneTech MRD demo samples as described in [docs/validation.md](docs/validation.md) and compare:

```bash
diff <(bash scripts/checksums.sh) docs/reference_checksums.tsv
```

No output means the installation reproduces the reference results exactly.

## Data

Never commit sequencing data or results. `.gitignore` excludes BAM, FASTQ and output folders;
`checksums.sh` prints only checksums and counts.
