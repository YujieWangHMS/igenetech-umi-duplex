#!/usr/bin/env python3
"""
Check that the FASTQs of the sample sheet have the iGeneTech IGT UMI layout before running them.

  python3 scripts/check_fastq.py <SHEET> [N_PAIRS=20000]

For the first N_PAIRS read pairs of each sample (first file if a sample has several lanes), prints
the share of R1 and R2 reads that start with a UMI of the iGeneTech list of 64 (exact or one
mismatch) and the share with T at base 7. A sample passes when all four shares are >= 90%.
On the iGeneTech MRD demo data these were 97-99.5% and >= 98.8%; reads of another chemistry
(e.g. Agilent XT HS2 / MAX: 3 bp random UMI + 2 dark bases) or FASTQs already trimmed of the UMI
give much lower shares (a random 6-mer is in the list or one mismatch from it about 30% of the
time). Exits 1 if any sample fails.
"""
import gzip
import sys

IGT = set("""TCGGTA GACGTT AAGTTG AAGGCA AAGCGT AACTGA AACCAG ATAAGC ATACCT ATTGAG ATGCAA ATCATG
ATCTAC AGATGT AGACTC AGTACA AGTGGC ACAACG ACAGAT TAATCG TATGAC TATCCA TACTTC TTACGA TTGTCA
TTCACT TTCTGG TGAGCA TGTATC TGTTAG TGTCGT TGCCAC TCAGGC TCTTGA TCTGCT TCGACC TCGCAG TCCTAT
GAATAC GATGGA GACAGC GTAGAA GTTAAC GTTCTA GTGAGT GGAACC GGATTA GGCAAG GCAATT GCACCA GCTTCG
GCTCAT GCGTAA CAAGTA CAACAT CATTGT CATGCG CTAGGT CTGATA CTGGAC CTCCTC CGTCTG CCATAG CCGCTT""".split())
NEAR = {w[:i] + b + w[i + 1:] for w in IGT for i in range(6) for b in "ACGT"}   # list UMIs and one mismatch
MIN_SHARE = 0.90


def opener(p):
    return gzip.open(p, "rt") if p.endswith(".gz") else open(p)


def scan(path, n):
    k = umi = t7 = 0
    with opener(path) as fh:
        for i, line in enumerate(fh):
            if i % 4 != 1:
                continue
            s = line.strip()
            umi += s[:6] in NEAR
            t7 += s[6:7] == "T"
            k += 1
            if k >= n:
                break
    return k, umi / k if k else 0.0, t7 / k if k else 0.0


def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    sheet = sys.argv[1]
    n = int(sys.argv[2]) if len(sys.argv) > 2 else 20000
    print("%-18s %8s %8s %8s %8s %8s  %s" % ("sample", "pairs", "R1 UMI", "R1 T7", "R2 UMI", "R2 T7", "result"))
    bad = 0
    for line in open(sheet):
        if not line.strip() or line.startswith("#"):
            continue
        s, r1, r2 = line.rstrip("\n").split("\t")[:3]
        k1, u1, t1 = scan(r1.split(",")[0], n)
        k2, u2, t2 = scan(r2.split(",")[0], n)
        good = k1 > 0 and k2 > 0 and min(u1, t1, u2, t2) >= MIN_SHARE
        bad += not good
        print("%-18s %8d %7.1f%% %7.1f%% %7.1f%% %7.1f%%  %s"
              % (s, min(k1, k2), 100 * u1, 100 * t1, 100 * u2, 100 * t2, "ok" if good else "NOT iGeneTech layout"))
    if bad:
        print("%d sample(s) do not look like raw iGeneTech IGT UMI reads (see docs/pipeline.md)" % bad)
        sys.exit(1)


if __name__ == "__main__":
    main()
