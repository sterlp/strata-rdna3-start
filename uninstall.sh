#!/usr/bin/env bash
# Entfernt die Fork. Mit ALL=1 auch Modelle/Packs (~150 GB).
set -euo pipefail
source "$(dirname "$(readlink -f "$0")")/config.env"
eval "REPO_DIR=$REPO_DIR; DATA_DIR=$DATA_DIR"
pkill -f engine/strata 2>/dev/null || true
rm -rf "$REPO_DIR"
[ "${ALL:-0}" = 1 ] && rm -rf "$DATA_DIR"
echo "Fork entfernt${ALL:+ inkl. Daten}."
