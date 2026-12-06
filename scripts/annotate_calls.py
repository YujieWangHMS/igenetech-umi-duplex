#!/usr/bin/env python3
"""
Join the calls of one sample with the ANNOVAR output for them (used by scripts/annotate.sh).

  python3 scripts/annotate_calls.py <SAMPLE> <calls.tsv> <multianno.txt>  > <sample>.duplex.calls.annotated.tsv

calls.tsv: MH.tsv rows of the calls (chr, pos, ref, alt, ., ref+1, alt+1, other+1, ..., log10 P in column 12).
multianno.txt: table_annovar.pl output for the call sites (empty when there are no calls).
Output columns: sample, chr, pos, ref, alt, alt_reads, depth, vaf, P_mosaic (counts minus 1, as in
calls/all_calls.tsv), then every ANNOVAR column after Chr, Start, End, Ref, Alt. One row per call,
in the order of calls.tsv.
"""
import sys

if len(sys.argv) != 4:
    sys.exit(__doc__)
sample, calls, anno = sys.argv[1:4]

ann_cols, ann = [], {}
with open(anno) as fh:
    lines = fh.read().splitlines()
if lines:
    head = lines[0].split("\t")
    if head[:5] != ["Chr", "Start", "End", "Ref", "Alt"]:
        sys.exit("unexpected ANNOVAR header in %s: %s" % (anno, head[:5]))
    keep = [i for i in range(5, len(head)) if not head[i].startswith("Otherinfo")]
    ann_cols = [head[i] for i in keep]
    for line in lines[1:]:
        f = line.split("\t")
        f += ["."] * (len(head) - len(f))
        ann[(f[0], f[1], f[3], f[4])] = [f[i] for i in keep]

out = sys.stdout
out.write("\t".join(["sample", "chr", "pos", "ref", "alt", "alt_reads", "depth", "vaf", "P_mosaic"] + ann_cols) + "\n")
with open(calls) as fh:
    for line in fh:
        f = line.rstrip("\n").split("\t")
        r, a, o = int(f[5]) - 1, int(f[6]) - 1, int(f[7]) - 1
        dp, p = r + a + o, 10 ** float(f[11])
        key = (f[0], f[1], f[2], f[3])
        if lines and key not in ann:
            sys.exit("no ANNOVAR row for %s:%s %s>%s in %s" % (f[0], f[1], f[2], f[3], anno))
        row = [sample, f[0], f[1], f[2], f[3], str(a), str(dp), "%.4f" % (a / dp), "%.4g" % p]
        out.write("\t".join(row + ann.get(key, [])) + "\n")
