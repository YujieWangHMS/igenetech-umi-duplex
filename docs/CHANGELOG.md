# Changelog

## v1.0.0
First frozen version for iGeneTech IGT UMI duplex libraries. Derived from agilent-max-duplex v1.1.0
with the library chemistry settings of its branch `igenetech-chemistry` (5f62741; applied on O2 as
`igenetech-local`, f87dea5), which were used for the iGeneTech MRD demo data.

- Processing and calling commands unchanged from that branch, with the iGeneTech settings as defaults:
  `READ_STRUCTURE="6M1S+T 6M1S+T"`, `ADAPTER_JUNCTION=7`.
- One consensus level: FilterConsensusReads `--min-reads $MIN_READS` (default `4 2 2`) instead of m2
  plus m1 (`run_m1.sh` removed). Output names use the label `duplex`
  (`final/<sample>.duplex.bam`, `call/<sample>.duplex.*`).
- ANNOVAR annotation of the calls (`scripts/annotate.sh`, `ANNOTATE=1`): the protocol and databases of
  the lab's pathogenicity pipeline (SIDS_Annot_v2, step 2); `annot/<sample>.duplex.calls.annotated.tsv`
  and `calls/all_calls_annotated.tsv`. `scripts/submit.sh annotate` annotates finished samples.
- `scripts/check_fastq.py` (run by `check_setup.sh`): checks the iGeneTech UMI layout of every sample.
- `check_setup.sh` also checks `MIN_READS` and the ANNOVAR installation and databases.
