# Conda environments

The same environments as agilent-max-duplex (`envs/*.yml` unchanged).

| environment | used for | key versions |
|---|---|---|
| `agilent` | all data processing (run_sample.sh) | fgbio 2.1.0, Picard 3.5.0, bwa 0.7.19, samtools 1.24, OpenJDK 25 |
| `umi` | calling: filtering, indexing; Java for PileupFilter; Perl for ANNOVAR | samtools 1.15.1, OpenJDK 11, Perl 5.32.1 |
| `java8` | calling: NaiveCaller | OpenJDK 8 |
| `samtools019` | calling: mpileup | samtools 0.1.19 |
| `R` | calling: mosaicHunterR.R | R 4.5.3 |

`<env>.yml`: versions without build strings (`conda env create -p .conda/<env> -f envs/<env>.yml`).
`<env>.explicit.txt`: exact packages, linux-64 only (`conda create -p .conda/<env> --file envs/<env>.explicit.txt`).
