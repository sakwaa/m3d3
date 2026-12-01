# Snow Ruins: spec (draft 1, 2026-11-30)

The upstream snow ruins that once sent the river's water down into the Sunken Bay. Reference: a
16-bit world map's terraced snowfield (grey rock under snow, glowing channels tracing the
terrace edges, ice crystal clusters, the ground curving away under a streaked sky). Layout
principles only; the look is ours (tactics pixel rooms, as [[area-style-rule]]).

## Decided (user, 2026-11-30)
- **Where:** north-west, between the water god's north (the river's source) and the bay (west).
  Reached from the Causeway's new north exit. The mines move into the hills on its edge.
- **Channels:** cold meltwater, blue-white and bright - the old waterworks' stone channels
  carrying snowmelt down to the bay.
- **Curvature:** yes, as a look in this area only - the ground bends away towards the horizon
  (a vertex bend in the shaders: no extra triangles) under a streaked aurora sky.

## Maps (plans beside this file; tools/zone_plan/snow_plans.py writes them)
1. **The Meltwater Steps** (`snow_steps.json`, centre (-83, -45)): terraces y 0..3 stepping up
   north from the shore; a meltwater course cascading down every tier's edge to the old
   aqueduct, which carries it out on arches over the shallows into the bay. A roofless sluice
   house, a broken arch row, pines, boulders.
2. **The Snowfield** (`snow_field.json`, (-83, -81)): concentric terraces (y 3 / 4 / 5 / 6)
   round a summit north of the map; each tier's rim a stone lip with a meltwater channel inside
   it, two spillways cascading through every tier; a valley cut in from the south; ice crystal
   fields, standing stones, the ruined channel head at the top.
3. **The Headworks** (`snow_headworks.json`, (-45, -81)): a frozen reservoir behind a ruined
   dam, sluice gates rusted shut (ScrewGate / Capstan / MachineBus: a machine to restore), the
   outflow channel iced, running west to the Snowfield. North-east: the river's source (later).

## Build notes
- Ground in row runs (curved terraces); new looks: snow, grey rock, meltwater (TileTerrain
  WATER tiles a step under each tier: falls where tiers drop), ice (walkable, slippery later?).
- New pieces: pines in snow (tree_style Pine, snow-laden), ice crystal clusters, standing
  stones, aqueduct on arches, arch rows, roofless ruin house, channel head, sluice housings.
- Snow footsteps: Surface.Sound.SNOW.
- The bend: a per-zone uniform (curvature) in the pixel room's vertex shaders; off elsewhere.
