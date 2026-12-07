# Validation

## 1. Inherited from agilent-max-duplex

The processing and calling commands are those of agilent-max-duplex v1.1.0; only the settings of
steps 2, 3b and 18 differ (docs/pipeline.md).

- **Calling chain**: run on a BAM of the MTLE sample EP53601 that had been called before with the lab's
  calling scripts, it gave an identical `MH.tsv` (12,674 candidate sites) and the same 108 calls.
- **Processing**: run end to end on Agilent MAX data (20 SIDS samples; reference sample `20` of the TSC
  panel, docs/validation.md of agilent-max-duplex).
- **Chemistry settings**: with the Agilent values (`3M2S+T 3M2S+T`, junction 0) the grouped and final BAMs
  were identical, record by record, to those of v1.1.0 (simulated Agilent-layout reads). With the
  iGeneTech values, simulated reads with the iGeneTech layout gave the correct UMI pair for every read and
  one duplex per simulated molecule (1,500 of 1,500).

## 2. iGeneTech MRD demo data

Five samples delivered by iGeneTech (NovaSeq, 2 × 150, 3.4–4.1 million read pairs each):

| sample (folder) | Mengyue's sample ID | delivered in |
|---|---|---|
| NA12878_index28 | 20240530cap14XZH | MRD_12878_Raw data |
| NA12878_index29 | 20240530cap15XZH | MRD_12878_Raw data |
| NA12878_index30 | 20240530cap16XZH | MRD_12878_Raw data |
| RefStd_index21 | 20240530cap09XZH | MRD_reference_standard_Raw_data |
| RefStd_index44 | 20240530cap03XZH | MRD_reference_standard_Raw_data |

The file names refer to Horizon HD780 (Multiplex I cfDNA reference standard: EGFR L858R, T790M,
ΔE746-A750, V769-D770insASV, KRAS G12D, NRAS Q61K, A59T, PIK3CA E545K); which dilution each RefStd
sample is was not stated. The capture covers about 15 kb around 27 MRD hotspots (`hg19.loci.bed` in the
delivery; 31 regions with consensus depth ≥ 100, 14.7 kb in total). The T364V1 BED used below
(2.13 Mb, 8,988 exon intervals) contains 26 of the 27 hotspots; most of it has no reads in these data.

### 2.1 Read structure: `3M2S+T` (Agilent) against `6M1S+T` (iGeneTech)

Same FASTQs, same code (agilent-max-duplex `igenetech-local`, f87dea5), only the read structure and
junction changed; FilterConsensusReads 4 2 2; calling on the T364V1 BED.

| | 6M1S+T, junction 7 (this pipeline) | 3M2S+T, junction 0 |
|---|---|---|
| MH rows / calls, NA12878 index28, 29, 30 | 118 / 0, 133 / 0, 120 / 0 | 4,685 / 2,995, 4,612 / 2,867, 4,673 / 3,048 |
| MH rows / calls, RefStd index21, index44 | 90 / 3, 57 / 9 | 4,599 / 2,634, 4,073 / 1,330 |
| background error rate, NA12878 | 0.84–1.02 × 10⁻⁵ | 3.00–3.01 × 10⁻³ |
| duplex families, index28 | 279,159 | 277,041 |
| final reads with a 2 bp 5′ soft clip, index21 | 0 % | 57.5 % |
| mismatch rate at read positions 1 / 2, index21 | background (≈ 0.6 %) | 40.4 % / 46.7 % (98 % T at position 2) |

The `3M2S+T` column reproduces, sample by sample, the MH rows and calls of Mengyue's earlier run with
agilent-max-duplex `main` on the same data and BED. With `3M2S+T` the last UMI base and the T remain at
the 5′ end of every read. On the 27-locus BED, 81–95 % of the `3M2S+T` calls were C>A, C>T or T>A with
alt T (A on reverse reads), and 31 of their 95 sites were called in ≥ 4 of the 5 samples. Background error rate:
Σ(high-quality depth − reference count) / Σ high-quality depth over the BED positions with reads in
`NC.tsv`, excluding positions with ≥ 30 % non-reference bases.

### 2.2 Results with the iGeneTech settings

- **NA12878** (no HD780 variants): 0, 0 and 0 calls on the T364V1 BED; almost no alt reads at the 27
  hotspots.
- **RefStd_index44**, 9 calls: EGFR L858R, PIK3CA E545K, KRAS G12D, NRAS A59T (chr1:114713915 C>T),
  chr6:163478895 A>G, chr16:298222 C>T, and the three below. At the HD780 hotspots (alt / depth):
  L858R 5 / 1,974, T790M 3 / 1,985, G12D 7 / 1,209, E545K 7 / 879, Q61K 1 / 1,096, A59T 4 / 1,070.
  T790M and Q61K are below the call threshold of 4 alt reads.
- **RefStd_index21**, 3 calls: chr7:55174014 G>A (EGFR, codon 719 by coordinate; not an HD780
  variant), chr12:49051245 G>A, chr19:35720443 G>A, also called in RefStd_index44 and in no NA12878
  sample. Almost no alt reads at the HD780 SNV hotspots (e.g. G12D 1 / 1,651).
- **Depth at the 27 hotspots** (mean over their 50 positions), before consensus / after consensus:
  136,240 / 1,688 (index44), 160,731 / 3,487 (index21), 169,573 / 4,614, 143,994 / 4,320 and
  151,495 / 4,705 (NA12878 index28–30).
- **Consensus filter**: median reads per strand of the consensus reads (fgbio aD / bD tags) 24, 14–15,
  11–12, 9 and 10 (index44, index21, index28–30); 96.0–98.8 % of the consensus reads passing `2 1 1`
  also pass `4 2 2`. Calls with `2 1 1`: 2, 0, 0 (NA12878), 4 (index21), 9 (index44).

No call was confirmed by an orthogonal method. Not checked: indels (EGFR ΔE746-A750 and
V769-D770insASV are not called by this pipeline). Recurrent low-VAF signals at the edge of the NRAS
capture window (chr1:114713991–114714008, in all five samples) lie outside the T364V1 exons.

## 3. Reference result for checking a new installation

Reference: the five samples above, processed on O2 with agilent-max-duplex `igenetech-local` (f87dea5)
with `READ_STRUCTURE="6M1S+T 6M1S+T"`, `ADAPTER_JUNCTION=7`, FilterConsensusReads 4 2 2, 8 CPUs
(2026-11-25), calling rerun with the T364V1 BED (2026-11-30). Those are the processing and calling
commands of v1.0.0. Reference `human_v38.fasta` as in the README; conda environments in
`/n/scratch/users/y/yuw469/MTLE_P2/env` (`ENVDIR`; agilent: fgbio 2.1.0, Picard 3.5.0, bwa 0.7.19,
samtools 1.24; umi: samtools 1.15.1, OpenJDK 11, Perl 5.32.1; the versions of `envs/*.yml`).

Inputs at the time (O2 scratch; copy them to a permanent folder for long-term use):
FASTQs `/n/scratch/users/y/yuw469/iGeneTech_MRD/fastq/<sample>/<sample>_{1,2}.fastq.gz`, BED
`/n/scratch/users/y/yuw469/iGeneTech_MRD/ref/T364V1.hg38.bed` (T364V1.gene.hg38.raw.bed, columns 1–4).
The BED checksum of a run is in `<sample>/run_info.txt`.

| sample | candidate sites (MH rows) | calls |
|---|---|---|
| NA12878_index28 | 118 | 0 |
| NA12878_index29 | 133 | 0 |
| NA12878_index30 | 120 | 0 |
| RefStd_index21 | 90 | 3 |
| RefStd_index44 | 57 | 9 |

Checksums (md5 of sorted `MH.tsv` and `calls.tsv`): `docs/reference_checksums.tsv`. To check an
installation, run the five samples with the same BED, reference and `CPUS=8`, then:

```bash
diff <(bash scripts/checksums.sh) docs/reference_checksums.tsv
```

No output means identical results. ANNOVAR output is not part of the checksums: it depends on the
databases in `HUMANDB`.

v1.0.0 was checked this way on O2 (2026-12-07): the five samples, run from the FASTQs into a new
output folder with the BED, reference and `ENVDIR` above and 8 CPUs, gave checksums identical to
`docs/reference_checksums.tsv`.
