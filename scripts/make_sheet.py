#!/usr/bin/env python3
"""
Build or extend the sample sheet from FASTQ folders.

  python3 scripts/make_sheet.py <SHEET> <DIR> [<DIR> ...]

Two layouts are recognised:
  Illumina names   <DIR>/<sample>_S<n>_L<lane>_R1_001.fastq.gz (+ _R2_); I1/I2 index files are ignored.
                   Several lanes of a sample are listed comma-separated and joined by run_sample.sh.
  one folder each  <DIR>/<sample>/<sample>_1.fastq.gz (+ _2), e.g. the SIDS deliveries.
Samples already in the sheet are left unchanged; new ones are appended. Prints what it found.
"""
import collections
import glob
import os
import re
import sys

if len(sys.argv) < 3:
    sys.exit(__doc__)
sheet, dirs = sys.argv[1], sys.argv[2:]
have = set()
if os.path.exists(sheet):
    have = {l.split("\t")[0] for l in open(sheet) if l.strip() and not l.startswith("#")}

found = collections.OrderedDict()           # sample -> {lane: (R1, R2)}
ILL = re.compile(r"^(?P<s>.+?)_S\d+_L(?P<l>\d{3})_R1_001\.f(ast)?q\.gz$")
for d in dirs:
    d = os.path.abspath(d)
    for r1 in sorted(glob.glob(f"{d}/*_R1_001.f*q.gz")):
        m = ILL.match(os.path.basename(r1))
        if not m:
            print(f"  skip {r1}: not an Illumina-style name"); continue
        r2 = r1[: r1.rindex("_R1_001")] + "_R2_001" + r1[r1.rindex("_R1_001") + 7:]
        if not os.path.exists(r2):
            print(f"  skip {r1}: R2 missing"); continue
        found.setdefault(m["s"], {})[m["l"]] = (r1, r2)
    for sd in sorted(glob.glob(f"{d}/*/")):
        s = os.path.basename(sd.rstrip("/"))
        r1, r2 = f"{sd}{s}_1.fastq.gz", f"{sd}{s}_2.fastq.gz"
        if os.path.exists(r1) and os.path.exists(r2):
            found.setdefault(s, {})["000"] = (os.path.normpath(r1), os.path.normpath(r2))

os.makedirs(os.path.dirname(os.path.abspath(sheet)), exist_ok=True)
added = 0
with open(sheet, "a") as out:
    for s, lanes in found.items():
        if s in have:
            continue
        ls = sorted(lanes)
        out.write(f"{s}\t{','.join(lanes[l][0] for l in ls)}\t{','.join(lanes[l][1] for l in ls)}\n")
        print(f"  {s}: {len(ls)} lane(s)")
        added += 1
n = sum(1 for l in open(sheet) if l.strip() and not l.startswith("#"))
print(f"added {added} samples; {n} in {sheet}")
