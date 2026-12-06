#!/usr/bin/env bash
# ---------------------------------------------------------------------------
# Create the five conda environments from envs/*.yml in ENVDIR (default .conda/ in the repository)
# and install the R package yyxMosaicHunter into the R environment.
#   scripts/setup_envs.sh
# Environments that already exist are left as they are, so the script can be rerun after a failure.
# ---------------------------------------------------------------------------
set -euo pipefail
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib.sh"
conda_init
mkdir -p "$ENVDIR"
for e in agilent umi java8 samtools019 R; do
  if [ -d "$ENVDIR/$e/conda-meta" ]; then say "environment $e exists ($ENVDIR/$e)"; continue; fi
  say "creating environment $e"
  conda env create -p "$ENVDIR/$e" -f "$REPO/envs/$e.yml"
done
bash "$REPO/scripts/install_r_packages.sh"
say "environments ready in $ENVDIR"
