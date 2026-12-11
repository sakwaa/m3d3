# Graybox in MagicaVoxel

Lay out a whole area (several load zones at once) in MagicaVoxel, import it into zone plans - the
same plan JSON the builder and the Map tab use.

## Loop
1. Open `references/zones/graybox/sample_town.vox` in MagicaVoxel (Save As a new name for a new
   world). The palette is already in it; `tools/graybox/legend.png` says what each colour is.
2. Edit. Save.
3. `python3 tools/graybox/vox_import.py references/zones/graybox/<world>.vox`
   -> `references/zones/graybox/<world>/`: one `<zone>.json` plan + `_plan.png` per zone,
   `overview.png` (the whole world, zones outlined), `report.txt` (errors and warnings),
   `index.json` (the Map tab lists these zones, set `graybox:<world>`).
4. Look at the zones in the Map tab. Build from there isn't wired yet; to see one promoted now:
   `CATALOG=res://references/zones/graybox/<world>/<zone>.json LEVEL_OUT=/abs/dir tools/godot_run.sh --headless --path . tests/pixel/setup_market_tactics.tscn`

Re-importing overwrites the world's folder - change the .vox, not the JSONs. Nothing outside
`references/zones/graybox/` is ever written.

## Scale and axes
One voxel = a 1 m plan tile across, a 0.5 m step up. +x east, +y north, +z up (north is up in
MagicaVoxel's top view). A column one voxel tall is ground at y 0; each voxel on top is 0.5 m more.

## What the colours mean (palette.py - LOCKED, append only)
| slots | kind | how it's read |
|---|---|---|
| 1-32 | ground looks | a column's top voxel: its look and height |
| 33 | steps | a run of step cells: stairs up toward the higher side |
| 34 | door | against a house's wall: its door (none: south side) |
| 40-55 | houses | a solid of one colour = one house (footprint, base, storeys from its height) |
| 56-63 | walls | split into straight runs; 1-voxel-thin runs become 0.4 m walls |
| 64-127 | props | one voxel column = one prop; stall/rack/line/bench/cart = a rect |
| 128-191 | features | one colour per kind; a blob = its rect (dir from its long side), one column = a point |
| 192 | gateway | on a zone boundary, or a strip across a gap between two zones: an exit each side |
| 193 | spawn | a zone's start |
| 200-255 | zones | paint each zone's cells (any height: under the ground keeps them out of the way) |

Layers (`terrain`, `objects`, `zones`, `markers`) only keep the file tidy - the colour decides.
One layer matters: ground on a layer named `under...` is the level below (the fog gorges'
floors): it becomes the zone's underground plan layer, and the surface over it, where there's no
surface ground, a hole down to it. The fog sea and the gorge's settings ride in the zones file.
Ladders down to it: a column of the `ladder` feature colour in the gorge, against the wall, from
the floor up to the top - its height is the ladder's, it faces away from the higher ground.
Colours and slot numbers: `tools/graybox/legend.png`; `palette.png` is also in MagicaVoxel's
palette folder as `graybox`.

## Zone names: `<world>.zones.json`
Beside the .vox, keyed by zone colour (`zone1`, `zone2`...): `name`, `title`, `set`, `spread`,
`exit_name` (what other maps' exits call it), and `keep` - plan entries the voxels can't hold,
appended on import (exits out of the world, outskirts past a map's edge, props the palette
doesn't have yet). A new zone colour is added with default names on import.

## Object names (optional)
MagicaVoxel 0.99.6 on the Mac can't name objects, so nothing needs names. If a name is there it
adds settings: `house roof=gable_ns storeys=2`, `wall h=1.5 look=fence`,
`feature design=allotments r=7`. The town export writes roofs and set piece settings this way.

## The town as a graybox
`python3 tools/graybox/plan_export.py town,fog references/zones/graybox/town.vox` - the seven town
maps and the four fog gorges around them at their places, one zone each, gateway strips across
the gaps between them, plus `town.zones.json` (sets comma separated, or `all`). Importing it back gives the same plans (counts match; thin walls and
half-tile detail snap to the 1 m grid). Import it somewhere other than the real plans until you
mean to switch: by default it goes to `references/zones/graybox/town/`.

## Limits (v1)
- Zones are rectangles in the plans: a zone's map is its bounding box, neighbours' ground inside
  it is included (and counted in the plan's notes). Paint zones roughly rectangular for now.
- One surface per column on each layer; one underground level per zone.
- No auto zone splitting yet (paint the zones).
