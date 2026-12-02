#!/bin/zsh
# The LDtk icons from the game: the icon catalog built, rendered from above, cut, the project refreshed.
set -e
cd "$(dirname "$0")/../.."
T=$(mktemp -d)
python3 tools/ldtk/icon_catalog.py plan
CATALOG=res://references/zones/ldtk/icon_catalog.json LEVEL_OUT=$T TIMEOUT=600 tools/godot_run.sh --headless --path . tests/pixel/setup_market_tactics.tscn | grep "catalog:"
LEVEL=$T/catalog_level.res OUT=$T/icon_render.png TIMEOUT=300 tools/godot_run.sh --path . --resolution 1320x1360 tests/ldtk/icon_sheet.tscn | grep "icon render"
ICON_RENDER=$T/icon_render.png python3 tools/ldtk/icon_catalog.py cut
python3 tools/ldtk/ldtk_project.py
rm -rf "${T:?}"
