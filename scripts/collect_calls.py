#!/usr/bin/env python3
"""
Collect the calls of all finished samples into one table.

  bash scripts/collect_calls.sh   (wrapper that passes the settings of config.sh)

Writes, in <OUT>/calls/:
  all_calls.tsv            one row per sample x call, with the gene of the BED (4th column)
  all_calls_annotated.tsv  the same calls with the ANNOVAR columns (samples annotated by scripts/annotate.sh)
  per_sample.tsv           calls, candidate sites and annotation status of every sample of the sheet
A call is alt >= MIN_ALT, P(mosaic) > MIN_P, VAF < MAX_VAF, from the counts in MH.tsv minus 1.
"""
import bisect
import collections
import os

OUT, SHEET, BED = os.environ["OUT"], os.environ["SHEET"], os.environ["BED"]
MIN_ALT, MIN_P, MAX_VAF = int(os.environ["MIN_ALT"]), float(os.environ["MIN_P"]), float(os.environ["MAX_VAF"])
LABEL = os.environ.get("LABEL", "duplex")

iv = collections.defaultdict(list)
for line in open(BED):
    x = line.rstrip("\n").split("\t")
    if len(x) >= 3 and x[1].isdigit():
        iv[x[0]].append((int(x[1]), int(x[2]), x[3] if len(x) > 3 else ""))
for c in iv:
    iv[c].sort()
st = {c: [a for a, _, _ in v] for c, v in iv.items()}


def gene(c, p):
    j = bisect.bisect_right(st.get(c, []), p - 1) - 1
    while j >= 0 and iv[c][j][0] >= p - 50000:
        a, b, g = iv[c][j]
        if a < p <= b:
            return g
        j -= 1
    return ""


samples = [l.split("\t")[0] for l in open(SHEET) if l.strip() and not l.startswith("#")]
os.makedirs(OUT + "/calls", exist_ok=True)
allc = open(OUT + "/calls/all_calls.tsv", "w")
per = open(OUT + "/calls/per_sample.tsv", "w")
allc.write("sample\tchr\tpos\tref\talt\tgene\talt_reads\tdepth\tvaf\tP_mosaic\n")
per.write("sample\tcalls\tcandidate_sites\tstatus\tannotated\n")
print("%-16s %6s %8s  %-15s %s" % ("sample", "calls", "MH rows", "status", "annotated"))
tot = 0
ann_head, ann_rows, n_ann = None, [], 0
for s in samples:
    mh = "%s/%s/call/%s.%s.MH.tsv" % (OUT, s, s, LABEL)
    if not os.path.exists(mh):
        per.write("%s\t\t\tnot called yet\t\n" % s)
        print("%-16s %6s %8s  %-15s" % (s, "", "", "not called yet"))
        continue
    n = rows = 0
    for line in open(mh):
        f = line.rstrip("\n").split("\t")
        try:
            r, a, o = int(f[5]) - 1, int(f[6]) - 1, int(f[7]) - 1
            p = 10 ** float(f[11])
        except (ValueError, IndexError):
            continue
        rows += 1
        dp = r + a + o
        if dp and a >= MIN_ALT and p > MIN_P and a / dp < MAX_VAF:
            allc.write("%s\t%s\t%s\t%s\t%s\t%s\t%d\t%d\t%.4f\t%.4g\n"
                       % (s, f[0], f[1], f[2], f[3], gene(f[0], int(f[1])), a, dp, a / dp, p))
            n += 1
    tot += n
    af = "%s/%s/annot/%s.%s.calls.annotated.tsv" % (OUT, s, s, LABEL)
    annotated = "yes" if os.path.exists(af) else "no"
    if annotated == "yes":
        lines = open(af).read().splitlines()
        if lines:
            h = lines[0].split("\t")
            if len(lines) > 1:
                if ann_head is None:
                    ann_head = h
                elif h != ann_head:
                    raise SystemExit("different ANNOVAR columns in %s (another protocol?)" % af)
            ann_rows += lines[1:]
            n_ann += 1
    per.write("%s\t%d\t%d\tdone\t%s\n" % (s, n, rows, annotated))
    print("%-16s %6d %8d  %-15s %s" % (s, n, rows, "done", annotated))
allc.close()
per.close()
with open(OUT + "/calls/all_calls_annotated.tsv", "w") as fh:
    fh.write("\t".join(ann_head or ["sample", "chr", "pos", "ref", "alt", "alt_reads", "depth", "vaf", "P_mosaic"]) + "\n")
    for line in ann_rows:
        fh.write(line + "\n")
print("%-16s %6d" % ("total", tot))
print("wrote %s/calls/all_calls.tsv, all_calls_annotated.tsv (%d annotated samples, %d rows) and per_sample.tsv"
      % (OUT, n_ann, len(ann_rows)))
