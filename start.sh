#!/usr/bin/env bash
# Patcht die Config aus config.env und startet den Server.
set -euo pipefail
set -a; source "$(dirname "$(readlink -f "$0")")/config.env"; set +a
eval "REPO_DIR=$REPO_DIR; DATA_DIR=$DATA_DIR; LOG_DIR=$LOG_DIR"

strata launch --stop >/dev/null 2>&1 || true
if pgrep -f engine/strata >/dev/null; then echo "Es laeuft schon ein Server:"; pgrep -af engine/strata; exit 1; fi

AVAIL=$(awk '/MemAvailable/{printf "%d",$2/1048576}' /proc/meminfo)
if [ "$AVAIL" -lt "$MIN_AVAIL_GIB" ] && [ "${FORCE:-0}" != 1 ]; then
  echo "Nur $AVAIL GiB RAM frei (Minimum $MIN_AVAIL_GIB). Firefox/Apps schliessen oder FORCE=1."; exit 1
fi

cd "$REPO_DIR"
export XDG_CONFIG_HOME="$PWD/.config"
mkdir -p "$LOG_DIR"
CFG=rdna3/configs/$SETUP.json

python3 - "$CFG" "$SETUP" <<'PY'
import json, os, subprocess, sys
cfg, setup = sys.argv[1], sys.argv[2]
e = os.environ
doc = json.loads(subprocess.check_output(["git", "show", f"HEAD:{cfg}"]))

def find(o, pred):
    if pred(o): return o
    it = o.values() if isinstance(o, dict) else o if isinstance(o, list) else []
    for v in it:
        r = find(v, pred)
        if r is not None: return r

args = find(doc, lambda o: isinstance(o, list) and "--pack" in o)
env = find(doc, lambda o: isinstance(o, dict) and "STRATA_QFUSE" in o)
if args is None: sys.exit("Config-Struktur unbekannt: Argumentliste nicht gefunden")

def setv(flag, val):
    if flag in args: args[args.index(flag) + 1] = str(val)
    else: args.extend([flag, str(val)])
def drop(flag, val=True):
    if flag in args:
        i = args.index(flag); del args[i:i + (2 if val else 1)]

setv("--vram-reserve-mib", e["VRAM_RESERVE_MIB"])
setv("--vram-reserve-later-mib", e["VRAM_RESERVE_LATER_MIB"])
setv("--conversation-cache-mib", e["CONV_CACHE_MIB"])
setv("--conversation-cache-slots", e["CONV_CACHE_SLOTS"])
vis = find(doc, lambda o: isinstance(o, dict) and "mmproj" in o and "max_tokens" in o)
if vis is not None and e.get("VISION_TOKENS"):
    vis["max_tokens"] = int(e["VISION_TOKENS"])

if e["MTP"] == "0":
    for f in ["--mtp", "--mtp-draft-vocab", "--mtp-q4", "--mtp-window", "--spec", "--spec-min-p"]: drop(f)
if e["VISION"] == "0": drop("--vision", val=False)
for kv in e.get("EXTRA_ARGS", "").split():
    k, _, v = kv.partition("="); setv(k, v)
for kv in e.get("EXTRA_ENV", "").split():
    k, _, v = kv.partition("=")
    if env is not None: env[k] = v
json.dump(doc, open(cfg, "w"), indent=1)
PY

NOVIS=(); [ "$VISION" = 0 ] && NOVIS=(--no-vision)
echo "Start: $SETUP gpus=$GPUS $HOST:$PORT vision=$VISION mtp=$MTP (frei: ${AVAIL} GiB RAM)"
exec .venv/bin/python rdna3/run.py "$SETUP" --data "$DATA_DIR" --gpus "$GPUS" \
  --host "$HOST" --port "$PORT" "${NOVIS[@]}" --log "$LOG_DIR/fork-$(date +%F_%H%M).log" "$@"
