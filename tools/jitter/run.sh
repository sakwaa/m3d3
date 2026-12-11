#!/bin/zsh
# Movement jitter check: walks the player through ZONE and holds still there, then finds what
# shakes as the camera moves (tools/jitter/jitter.py). Any prop, set piece or screen effect is
# covered - nothing has to be listed. Exit 1 on a hot spot.
#   ZONE=res://zones/market_tactics/plaza.tscn START=-2,10 DIR=1,0 HOUR=21.5 [WEATHER=rainy] \
#   OUT=/abs/dir tools/jitter/run.sh
set -e
cd "$(dirname "$0")/../.."
: "${ZONE:?ZONE=res://zones/...}" "${OUT:?OUT=/abs/dir}"
PY="${PY:-$HOME/miniconda3/bin/python3}"
for mode in walk still; do
	rm -rf "${OUT:?}/$mode"
	mkdir -p "$OUT/$mode"
	MODE=$mode STYLE=${STYLE:-wanderer} INJECT=res://tests/pixel/move_jitter.gd OUT="$OUT/$mode" \
		TIMEOUT=${TIMEOUT:-300} tools/godot_run.sh --path . --fixed-fps 60 --resolution 1280x720 tests/pixel/play_override.tscn \
		| grep -E "JITTER|SCRIPT ERROR|Parse Error" || true
done
"$PY" tools/jitter/jitter.py "$OUT/walk" "$OUT/still" "$OUT" --block ${BLOCK:-4}
