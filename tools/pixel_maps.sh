#!/bin/zsh
# Builds pixel maps from their plans and leaves them ready to play: the builder
# (tests/pixel/setup_market_tactics - saves levels WITHOUT a bake), then a stored build for every
# level it changed (tests/zones/build_store - else each zone bakes itself at load, 6-9 s), then
# the pixel-room cache warmed for every pixel zone (tests/zones/warm_rooms - else the first frame
# after any level / look / runtime-shader change stalls 5-10 s). Editor closed.
#   tools/pixel_maps.sh                MAP=plaza | SET=all|desert|bay|snow|forest|fog (as the builder)
#   NO_BUILD=1 tools/pixel_maps.sh     only bake + warm: BAKE="zones/a/b.tscn ..." (default: none) then warm
#   WARM_ONLY=1 tools/pixel_maps.sh    only warm the room cache (after editing a runtime shader)
cd "${0:A:h}/.."
setopt null_glob
stamp=$(mktemp -t pixel_maps)
trap 'rm -f "${stamp:?}"' EXIT
bake=(${=BAKE})
if [[ -z "$NO_BUILD" && -z "$WARM_ONLY" ]]; then
	TIMEOUT=${TIMEOUT:-1800} tools/godot_run.sh --headless --path . tests/pixel/setup_market_tactics.tscn 2>&1 | grep -iE "script error|^ERROR" | grep -v "resources still in use" | head -5
	echo "builder done"
	for res in zones/{market,desert,bay,snow,forest,fog}_tactics/*_level.res zones/tiers/*_level.res; do
		if [[ "$res" -nt "$stamp" ]]; then
			bake+=("${res%_level.res}.tscn")
		fi
	done
fi
if [[ -z "$WARM_ONLY" ]]; then
	for z in $bake; do
		s=$(date +%s)
		log=$(ZONE=res://$z TIMEOUT=900 tools/godot_run.sh --path . --resolution 640x360 tests/zones/build_store.tscn 2>&1)
		code=$?
		echo "baked $z ($(( $(date +%s) - s )) s, exit $code)"
		[[ $code -ne 0 ]] && echo "$log" | grep -iE "script error|error" | head -5
	done
fi
TIMEOUT=1800 tools/godot_run.sh --path . --resolution 640x360 -s res://tests/zones/warm_rooms.gd 2>&1 | grep -E "^WARM|SCRIPT ERROR"
