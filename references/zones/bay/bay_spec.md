# Sunken Bay: spec (draft 1, 2026-11-30)

A big flat plain flooded by shallow sea; the bay folk build in pale stone above the water.
The refs (four screenshots the user shared) give the colours and ideas only: the look is the
market's tactics pixel rooms (same room settings, 1 m tiles, 0.5 m steps, kit), with the
palette, materials and plants changed. Board: `bay_palette_board.png`.

## Where (user 2026-11-30)
WEST: out of Riverside's west gate (that road was "Mines"; the mines move north-west into the
hills). The bay is now the water god's region (moved from the north). See
`bay_world_layout.png` and `story_changes.md`. Map centres (plan x east, z south):
Causeway (-83, -8), Terraces (-119, 5), Drowned Shrine (-122, 44). The Shrine's south and east
face the south-west corner, between the bay and the desert: a linking area, to decide.

## Water
- Shallows everywhere at plan y -0.5: 0.28 m deep, wadeable, splashes and ripples (floor
  surface water). The river's channel y -1.0 (0.78 m). Nothing deeper: no swimming yet.
- Since all the water can be waded, height is the barrier: platforms at y 0.0 to 2.5 reached
  by stairs, hops (0.93 m), climbs (1.82 m) and hangs (2.53 m).
- Tile water (TileTerrain water level, as the river); low mist (GroundMist) over the open
  water on the Shrine map.

## Maps (plans beside this file)
1. **The Causeway** (`bay_causeway.json`): the way in. A lantern-lit stone causeway over the
   shallows to a toll platform; drowned columns and a lintel, sunken ruin walls, a willow islet.
2. **The Terraces** (`bay_terraces.json`): the settlement. Three platform blocks stepping up
   (y 0.5 / 1.5 / 2.5) with canals between; bay houses; the eight-sided pavilion in the water; a
   spout falling from the tall house into a pool; jetty, boats, fish racks.
3. **The Drowned Shrine** (`bay_shrine.json`): open misty water, scattered platforms (chests
   up the high ones), the shrine island (dungeon way in, closed for now), a fallen stone head.

## New kit and props needed
- House look `bay`: pale stone plaster, teal bands, stepped flat roof (`terrace`).
- Pavers ground look with terracotta kerb tiles; ruin walls (mossy, broken tops).
- Pillar (drowned column), lintel, pavilion (octagonal open hall), shrine plinth with twin
  lantern pillars, fallen stone head, stepping stones, lantern posts.
- Willow tree style (TreeSpecies: weeping curtains, violet trunk, roots in water).
- Reeds and lilies (tufts/sprites in water), fish racks, boats (have), jetty (have),
  Waterfall prop for the spout (have).

## Decided (2026-11-30)
- The bay is the water god's region; the bay folk are its people (the fishers' town).
- The water god's temple (under the Drowned Shrine) is a Permivor: a dead tide machine.

## Open
- What the north becomes now the water god has gone west.
- The south-west corner between the bay and the desert.
