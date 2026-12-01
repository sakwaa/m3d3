# Sunken Bay: spec (draft 2, 2026-11-30)

A big flat plain flooded by shallow sea; the bay folk build in pale stone above the water.
The refs (four screenshots the user shared) give the colours and ideas only: the look is the
market's tactics pixel rooms (same room settings, 1 m tiles, 0.5 m steps, kit), with the
palette, materials and plants changed. Board: `bay_palette_board.png`.

## Where (user 2026-11-30)
WEST: out of Riverside's west gate. The bay is the METAL god's region: a shipyard and port for
shallow-draft iron vessels (industry, welding, boats) - it takes the metal spot in the west; the
mines that feed it lie north-west in the hills. The water god stays NORTH (snow, ice). See
`bay_world_layout.png` and `story_changes.md`. Map centres (plan x east, z south):
Causeway (-83, -8), Yard (-119, 5), Drowned Shrine (-122, 44). The Shrine's south and east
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
2. **The Yard** (`bay_yard.json`): the shipwrights' town. Three platform blocks stepping up
   (y 0.5 / 1.5 / 2.5) with canals between. West, the yard: two slipways with a half-built and
   an unlaunched iron hull, a gantry crane, the foundry (chimney; its cooling water spouts into
   the pool). East, the port: harbour crane, iron barges, bay houses. The eight-sided pavilion
   out on the water is the bell hall (the launch bell, muffled).
3. **The Drowned Shrine** (`bay_shrine.json`): open misty water and the ship graveyard (rusting
   hulls, the big one's deck a platform), scattered platforms (chests up the high ones), the
   shrine island (the metal god's temple below, closed for now), a fallen stone head.

**Grief (the metal god's flaw) in the place:** the yard has stopped - cold forges, hulls left on
the ways, the launch bell muffled, wrecks nobody will break up.

## New kit and props needed
- House look `bay`: pale stone plaster, teal bands, stepped flat roof (`terrace`).
- Pavers ground look with terracotta kerb tiles; ruin walls (mossy, broken tops).
- Pillar (drowned column), lintel, pavilion (octagonal open hall), shrine plinth with twin
  lantern pillars, fallen stone head, stepping stones, lantern posts.
- Iron hull (ribs / plated / wreck on its side), slipway, gantry crane, harbour crane,
  foundry house + chimney, iron barge and punt (the Boat prop in iron), anchors, chain, plate
  stacks, anvil; weld sparks (night, once the god is restored?).
- Willow tree style (TreeSpecies: weeping curtains, violet trunk, roots in water).
- Reeds and lilies (tufts/sprites in water), fish racks, boats (have), jetty (have),
  Waterfall prop for the spout (have).

## Decided (2026-11-30)
- The bay is the metal god's region (west): shipwrights and a port; the water god stays north
  with the snow and ice.
- The metal god's temple (under the Drowned Shrine) is a Permivor: a dead tide-driven dry dock.

## Open
- The south-west corner between the bay and the desert.
