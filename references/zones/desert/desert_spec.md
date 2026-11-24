# Desert zone: spec (draft 1, 2026-11-24)

The refs (`screenshots/rf1.png` … `rf8.png`) give the colours and ideas. The look is ours:
the tactics market square's pixel rooms, with only the palette and materials changed.

## 1. Look

**Same as the market:**
- the pixel room settings (outline 0.5, AO 1, bevel 0.6, soften 0.5, wall shade 0.5, grade 1.2 / 0.95 / 0.6, texture contrast 0.75, base fade 2.2);
- 1 m tiles with 0.5 m steps;
- the perspective pixel camera;
- moss, grime and chips on stone;
- dithered fades;
- the town's building kit.

**Different:**
- the palette;
- the ground and rock materials;
- the plants;
- the light: a higher, whiter sun, shorter shadows, shade a little cooler (the shade tint pulled toward blue-violet so terracotta shade doesn't turn to mud);
- the weather.

**Palette** (board: `desert_palette_board.png`). Each colour takes a ref's hue at the brightness and saturation of the market at noon. Desert colours are slightly brighter than the town, but just as earthy.

| Role | On screen | Comes from |
|---|---|---|
| sand, lit / mid / shade | #c1a57c / #9e7e58 / #6b523e | rf1, rf4, rf6 |
| cracked clay | #84604c | rf5 |
| terracotta rock, lit / shade | #9e5f4f / #603a35 | rf3, rf2 |
| pale sandstone (ruins) | #bca58f | rf1 arches, rf3 peaks |
| adobe / trim | #a07f5d / #664b3d | rf4, rf5 houses |
| dead wood | #543f36 | rf4, rf5 trees |
| sage / agave, palm frond | #6f7f4f, #4d6b30 | rf1, rf4 |
| oasis water | #559393 | rf6 |
| shutters, awnings | #52728e (the town's blue shutters, kept) | rf4 |
| cloth stripes | #9e413c | rf5 awning |

**Materials already in the pixel library:**

| Surface | Texture |
|---|---|
| sand | `ground/sand_ripples`, `sand_1-3`, `sand_texture_*` |
| paths | `ground/stone_blocks_sandstone` |
| clay | `ground/brown_earth_*`, tinted toward the clay colour |
| cliffs and rock | `rock/sandstone_1-3`, `rock/rock_cliff` |
| ruins | `rock/travertine`, `rock/sandstone_*` |
| adobe walls | `rock/travertine`, warm (the town's plaster texture, tinted) |

**Weather and FX we already have:**
- Sandstorm and sandstorm haze (WeatherPreset);
- heat shimmer (ScreenDistortion HOT_ROOM, dialled down for outdoors);
- wind dust (`WindDust`, its colour set to sand).

## 2. Ideas from the refs, as layouts

- **rf2, rf7: mesas and terraces.** Flat-topped sandstone shelves stepping up in 1–2 m tiers, with cracks and ledges cut in. This is the Tunic layout language exactly: tile terrain with sandstone cliffs.
  - The new ledge climbs decide what's reachable. Aspect hops 0.93 m, climbs to 1.82 m and jumps up to hang from 2.53 m.
  - Use No climb boxes where a tier should be reached the long way round.
- **rf3: spires and peaks.** Tall rock needles and a ring of pale peaks as the backdrop. Spires are set pieces; the peaks are the edge of the map, never walkable.
- **rf1: the ruin row.** Fallen sandstone arches (the trilithon idea), a stone well with a frame over it, yuccas, scattered boulders.
- **rf6: oasis.** A spring falling out of a cave mouth in a rock knot, running down a sandy channel to a pool, with palms, reeds and agave. We have the Waterfall prop, tile water and tile falls.
- **rf4, rf5: a small settlement.**
  - Flat-roofed adobe houses with parapets.
  - Outside stairs up to the roof.
  - A domed house.
  - Striped awnings, jars, dead trees, cracked-clay yards.
- **rf8: a dungeon idea.** A ruined fort cut away in floors, with a shaft down through the whole thing, stairs, colonnades and a mine-cart loop at the bottom.
  - This fits a Permivor dungeon (a dead machine to breach and restore).
  - It uses the underground cut we already have (the floors above dissolve away as you go down).
  - Shaft: ladders; floors: tile terrain.

## 3. New kit and props needed

**Kit (TacticsKit):**
- house look ADOBE: flat roof with a parapet, rounded edges, small deep windows;
- outside stairs (one storey);
- dome roof;
- awning (striped cloth on poles);
- a ruined arch or trilithon;
- broken columns;
- rubble.

**Terrain:**
- tile kinds CLAY (cracked) and DUNE (ripples), or the same as looks on SAND / DIRT;
- a sandstone cliff look with horizontal banding (strata), so the cliffs read like rf2 and rf7.

**Plants (PixelSurface tree styles):**
- palm, dead tree and saguaro-style cactus as styles;
- agave, yucca and prickly pear as small props (tufts or sprites like the grass tufts).

**Town props:**
- jars and pots (have), bones, a tumbleweed (rolling when windy), a cart (have), a hitching post.

**Wildlife:**
- lizards, a fennec and a camel-like pack animal are ideas from rf5;
- this ties in with wildlife hunting (glowing animals drop grip pieces).

## 4. Scale and maps

Same as the market: a few tactics maps of about 40–50 m, joined by loading lanes with previews. The desert has no wall.

Suggested first pass, three maps:
1. **The road in:** dunes, the ruin row, the well.
2. **The settlement:** adobe houses on two tiers around a cracked-clay square, the oasis below.
3. **The mesas:** terraces to climb, spires, a cave mouth leading to the dungeon (rf8) later.

Budgets as the market: about 12k triangles a map.

## 5. Open questions (yours)

1. **Where is it?** The story has no desert yet. It could be:
   - **South (fire):** the dry clay country before the hot-spring town. The oasis becomes a hot spring, and the kiln and clay already point there.
   - **West (metal):** badlands round the miners' hamlet. The mesas hold the mines, and rf8 becomes their sealed works.
   - **Its own region** out on the field.
2. **Who lives there?** A settlement (rf4, rf5), or ruins only?
3. **Do we want the rf8 dungeon** as this area's dungeon?
4. **Weather:** a sandstorm on one weekday (the kept week), or random?
5. **How many maps** for the first pass: the three above, or fewer?

## 6. Next steps

1. Answers to the questions in section 5.
2. Plan JSON and plan PNG per map (as `market_tactics_*`), for sign-off.
3. A look test: one small map in this palette next to the market, before building all three.
