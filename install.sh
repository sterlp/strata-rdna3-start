#!/usr/bin/env bash
# Checkout + Build + Modell + experts.bin. Mehrfach ausfuehrbar (= Update).
set -euo pipefail
source "$(dirname "$(readlink -f "$0")")/config.env"
eval "REPO_DIR=$REPO_DIR; DATA_DIR=$DATA_DIR"

for c in git gcc python3; do command -v $c >/dev/null || { echo "fehlt: $c (sudo apt install build-essential git python3-venv)"; exit 1; }; done
id -nG | tr ' ' '\n' | grep -qx render || echo "WARNUNG: User nicht in Gruppe 'render'"
[ -z "$(pgrep -f engine/strata || true)" ] || { echo "Server laeuft noch, bitte stoppen"; exit 1; }

if [ -d "$REPO_DIR/.git" ]; then
  git -C "$REPO_DIR" checkout -- rdna3/configs   # gepatchte Configs zuruecksetzen
  git -C "$REPO_DIR" fetch --tags origin
else
  mkdir -p "$(dirname "$REPO_DIR")"; git clone "$REPO_URL" "$REPO_DIR"
fi
if [ -n "${GIT_REF:-}" ]; then
  git -C "$REPO_DIR" checkout --detach "$GIT_REF"
else
  git -C "$REPO_DIR" checkout - >/dev/null 2>&1 || true
  git -C "$REPO_DIR" pull --ff-only
fi

cd "$REPO_DIR"
echo "Stand: $(git rev-parse --short HEAD)"

# eigene Settings, damit ein vorhandenes Strata nicht angefasst wird
export XDG_CONFIG_HOME="$PWD/.config"
mkdir -p "$DATA_DIR"
./setup.sh --setup --build --backend hip --family "$FAMILY" --model "$MODEL" \
  --vision cpu --data-dir "$DATA_DIR" --no-start --yes

PACK="$DATA_DIR/packs/$PACK_DIR"
if [ ! -f "$PACK/experts.bin" ]; then
  GGUF=$(ls "$DATA_DIR/models/$MODEL_DIR"/*-00001-of-*.gguf | head -1)
  STRATA_GGUF_PY="$PWD/third_party/llama.cpp/gguf-py" .venv/bin/python tools/iq_pack.py \
    --gguf "$GGUF" --out "$PACK" --compat-bf16 --experts-bin
fi
echo "Fertig. Start: $(dirname "$(readlink -f "$0")")/start.sh"
