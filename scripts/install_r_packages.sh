#!/usr/bin/env bash
# ---------------------------------------------------------------------------
# Install the R package yyxMosaicHunter (not on conda) into the R environment's own library.
#   scripts/install_r_packages.sh
# Compiled from tools/yyxMosaicHunter_0.1.4.tar.gz with the environment's R and compilers.
# Skipped if version 0.1.4 already loads from the environment.
# ---------------------------------------------------------------------------
set -euo pipefail
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib.sh"
[ -x "$ENV_R/bin/R" ] || die "R environment not found at $ENV_R (scripts/setup_envs.sh creates it)"
[ -r "$YYX_TARBALL" ] || die "missing $YYX_TARBALL"
LIB=$ENV_R/lib/R/library
if r_clean "$ENV_R/bin/Rscript" -e 'quit(status = !(requireNamespace("yyxMosaicHunter", quietly = TRUE) && packageVersion("yyxMosaicHunter") == "0.1.4"))' 2>/dev/null; then
  say "yyxMosaicHunter 0.1.4 already in $LIB"
else
  say "installing yyxMosaicHunter 0.1.4 into $LIB"
  conda_init
  conda activate "$ENV_R"                # puts the environment's compilers on PATH
  r_clean R CMD INSTALL --library="$LIB" "$YYX_TARBALL"
fi
r_clean "$ENV_R/bin/Rscript" -e 'suppressMessages({library(yyxMosaicHunter); library(pryr)}); cat("yyxMosaicHunter", as.character(packageVersion("yyxMosaicHunter")), "loads from", find.package("yyxMosaicHunter"), "\n")'
