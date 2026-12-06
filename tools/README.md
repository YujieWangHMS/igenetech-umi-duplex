# Lab tools used for calling

| file | origin |
|---|---|
| `NaiveCaller/` | lab tool: the whole folder `/n/data1/bch/genetics/huang/lab/mengyue/tools/NaiveCaller/`, copied as it is, because `NaiveCaller.jar` loads libraries (e.g. jopt-simple) from it |
| `mosaicHunterR.R` | lab script, copied from `/n/data1/bch/genetics/huang/lab/mengyue/tools/` |
| `yyxMosaicHunter_0.1.4.tar.gz` | R package (Adam Yongxin Ye) loaded by `mosaicHunterR.R`; source copied from `/n/data1/bch/genetics/huang/lab/mengyue/tools/`; compiled into the R environment by `scripts/install_r_packages.sh` |
| `pileupfilter/PileupFilter.java` | source of the pileup filter; `PileupFilter.class` and `Read.class` are its compiled classes (Java 11) |

These are the exact files used for the validation in `docs/validation.md`.
