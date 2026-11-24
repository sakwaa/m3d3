# Desert zone: spec (draft 2, 2026-11-24)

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

## 5. Decided (2026-11-24)

- **Where:** south, past Kiln Street's hot-springs gate. It's the dry country of the fire god (the hearth god of summer, who burns itself down to stay bright), on the road to the hot-spring town.
- **Who:** a settlement. A few encampments round the oasis and a handful of adobe houses (a waystation, a domed house), with ruins scattered throughout.
- **Dungeon:** the temple ruins, through a half-buried temple gate on the highest mesa. Not the rf8 fort.
- **Sandstorms:** random.
- **Maps:** three, joined by loading lanes:
  1. **The Edge** (`desert_edge.json`): road in from Kiln Street.
  2. **The Oasis** (`desert_oasis.json`): camps and the waystation.
  3. **The Mesas** (`desert_mesas.json`): ruins and the temple gate.

  Each map has a plan PNG beside its JSON. The hot-spring road leaves the Oasis to the south (outside, for now).

## 6. Lore: the deadly desert (from L. Frank Baum's Oz books)

Baum's books (1900–1920) are public domain. The 1939 MGM film is not, so nothing comes from the film. The books are inspiration only: our names, our gods, our story.

**What the books have:**
- **Deadly sand:** the desert round Oz has sand that destroys life. It is lethal from *Ozma of Oz* (1907) on, with noxious fumes rising from it.
- **The warning sign:** in *The Road to Oz* (1909), a sign at the desert's edge warns that the sand turns any living flesh to dust in an instant.
- **Four quarters:** *Tik-Tok of Oz* (1914) names them the Shifting Sands, the Impassable Desert, the Great Sandy Waste and the Deadly Desert.
- **The sand-boat:** in *The Road to Oz*, Johnny Dooit builds a boat on runners with sails, and the wind drives it over the sand.
- **The tunnel:** in *The Emerald City of Oz* (1910), the Nome King digs a tunnel under the desert to invade, and Ozma later seals it.
- **Other crossings:** flying, a rainbow, a storm.

**Our version** (names to decide):
- **Deadly sand.** The fire god's burnout: everything that burned too bright for too long, gone to dust. Living things that touch it go to dust too.
  - As a surface it's a void-out: Aspect crumbles and comes back at the last safe spot.
  - Safe ground is hardpan, cracked clay, rock and ruins.
  - The deep sand reads clearly as other: paler, rippled, with a faint drifting shimmer.
- **The warning sign** at the edge of the road, written in our script (a sign face). Its readable text is the warning.
- **Shifting sand:** channels of deadly sand that flow. They carry you off if you're on them (the Mesas' channel). Later they could be crossed by skiff.
- **Sand-skiffs:** the camp folk sail the dune sea on runners and a sail. There's a wreck on the Edge and skiffs drawn up at the Oasis dock. A skiff ride could be a later traversal item or event.
- **The tunnel:** the temple ruins run under the sand, an old way beneath the deadly desert, now sealed. It could tie to the keeping god's vault beneath the market square (the jam at earth). Story to decide.
- **Fumes:** the random sandstorm is the desert breathing out, with dust haze, low visibility and wind dust.
- **The encampments** are traders and clay-diggers working between the central town and the hot-spring town. They feel the fire god's burnout as celebrations every night and everyone exhausted, the same as the hot-spring town.

## 7. Gameplay from the layout

- **Ledge climbs gate the tiers:**
  - Aspect hops up 0.93 m, climbs up 1.82 m, and jumps up to hang from 2.53 m.
  - No climb boxes mark faces that have to be reached another way (the Mesas: the west face of the temple mesa, the plateau's edges).
- **Auto-jump gaps:** running off an edge auto-jumps. The Edge's stepping stones (1.5 m and 2 m gaps) test this over deadly sand. Tune the gaps in the look test.
- **Deadly sand everywhere off the paths** makes the safe routes readable at a glance from the tactics camera.

## 8. Next steps

1. Sign-off on the three plans (`desert_*_plan.png`).
2. Build what's missing:
   - tile looks DEADSAND (void-out surface), SHIFTSAND (flowing), HARDPAN, CLAY;
   - kit look ADOBE (flat roof with parapet), dome, outside stairs, tent, awning, arch, column, spire, skiff;
   - tree styles palm, dead tree and cactus, with agave as tufts.
3. A look test of the Edge map next to the market, then the other two.
