> **Retired 2026-12-03.** The maps are edited in the Godot Map tab (addons/n64_map_editor) from now on; `import_ldtk.py` and `watch.py` refuse to run (they would overwrite the plans) unless `FORCE=1`. `assets.py` (tile sets, catalog.json for the Map tab) is still used.

# Map design in LDtk

The tactics maps are designed in **LDtk 1.5.3** (`~/Applications/LDtk.app`), one project for the
whole world: `references/zones/world.ldtk`. The builder (`tests/pixel/setup_market_tactics.gd`)
still reads the plan JSONs; LDtk is where they come from now.

## Loop
1. `python3 tools/ldtk/watch.py` (leave it running)
2. Edit in LDtk, save. The watcher imports the maps that changed, redraws their plan picture
   (`<plan>_plan.png`) and isometric draft with visibility warnings (`<plan>_iso.png`), and rebuilds
   them in the game (no light bake: the zone bakes its light as it loads).
3. Play. Bake for real (`tests/zones/build_store.tscn`, or Build & Play) when happy.

## The project
- **Ground** (IntGrid): a ground look per tile, drawn with the look's swatch.
- **Height** (IntGrid): a value per 0.5 m step, drawn as labelled shades.
- **Entities**: Prop, Feature (set pieces), House (drag its footprint), Wall, Steps, Exit, Spawn,
  Beyond (the ground past the map's edge). Heights come from the Height layer under them; set
  `y` / `base_y` / `y0` / `from_y` / `to_y` only to override. Ladders (Feature kind `ladder`, dir
  `auto`) stand on the nearest step, climbed from its low side, as tall as the step.

## Adding things
1. Teach the builder the new look / prop / feature.
2. Add it to `tools/ldtk/catalog.py` (append only - ids are list positions).
3. `tools/ldtk/icons.sh` (renders the icon catalog in the game, cuts the icons) or just
   `python3 tools/ldtk/ldtk_project.py` (tile sets + definitions; painted maps are kept).

## Files
- `catalog.py` the lists; `assets.py` tile set images; `ldtk_project.py` project + plan export;
  `import_ldtk.py` LDtk -> plans; `preview.py` isometric drafts + visibility check; `watch.py`;
  `icon_catalog.py` + `tests/ldtk/icon_sheet.tscn` the rendered icons; `templates.json` LDtk object
  shapes (from LDtk's own sample).
- The old plan generators (`tools/zone_plan/*_plans.py`) made the first drafts; they refuse to run
  now (FORCE=1) since they'd overwrite the LDtk-imported plans.
