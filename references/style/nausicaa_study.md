# Nausicaä of the Valley of the Wind — a study for our world's plants, bugs and wilds

Written 2026-12-05 from the user's six reference images (`ref_1.jpg` … `ref_6.jpg` here) and
their palettes (`palettes.png`). Purpose: borrow the *principles* behind the film's living world
for our own pixel-art world. **Nothing here copies its designs**: no Ohmu (the many-eyed armoured
giant), no named creatures or places, no gliders, no characters, no coined words. Ideas and
palettes only, translated into the tactics-market look ([[area-style-rule]] in our notes).

Section 1 is general, well-known background. Sections 2–4 are my reading of the images: a
designer's analysis, not documented method.

---

## 1. Background

- Hayao Miyazaki's 1984 film, from his own manga (1982–1994). Painted backgrounds in poster
  colour (gouache-like) on board, cel figures over them.
- The world: a millennium after an industrial collapse, a **toxic fungal jungle** spreads over
  the land, guarded by **giant insects**. People live at its edges and fear it.
- The turn: the jungle is not the poison, it is **cleaning** it. Its trees draw the poison out of
  the soil; underneath, dead trees turn to stone and leave **clean sand and pure water**. The
  insects protect that work.

That last idea is the one worth most to us (section 4.1).

## 2. How the images work

### 2.1 The living world is soft; the made world is hard
- Plants are **rounded, furred, swollen**: puffballs, bulbs, stalks with caps, coral fans,
  dandelion-like spore heads, cushion mounds. Almost no hard edges or straight lines.
- The only straight lines are **made things**: a wrecked ship's ribs (ref 5, top left) with the
  jungle growing over and through them. The contrast *is* the story.
- Shapes read as **repeated primitives at many sizes**: a cap on a stalk at 10 cm, 2 m and 20 m.
  Scale comes from the repetition, not from detail.

### 2.2 Value: dark mass, glowing accents
- Jungle interiors (refs 3–5) are **very dark**, with near-black trunks and canopies. Light comes
  from **shafts** through the roof and from **pale, glowing things**: white spore heads, lit stalks,
  floating motes.
- The glow is **cool and pale** (blue-white, lilac, pale pink), never warm. The only warm colours
  are **warning colours** on creatures (red eyes, orange-red shells, ref 6's coral reds) and a few
  ripe fruit or bulbs.
- **Spores fill the air** as scattered single bright dots, drifting. At our resolution that is one
  pixel each, which is exactly our size.

### 2.3 Palettes (from `palettes.png`)
| Mood | Range | Use for |
|---|---|---|
| Desert under a giant (ref 1) | sand `#f3f9c5`, sage `#bfd1b6`, moss green `#324335`/`#728373`, rust `#4a271b`, sky `#538ab9` | jungle edge by day: dust clouds, giant creature hide |
| Spore cliff (ref 2) | grey-teals `#4c6971` `#7c867c` `#98a398`, khaki `#7a6f58`, near-black `#191b1f` | overgrown cliffs, hanging hyphae |
| Glow woods (ref 3) | browns near black `#1e1719`–`#2f3236`, cold highlight `#93a4c0` + lilac/violet accents | deep interior, bioluminescence |
| Blue night (ref 4) | one hue family, blue-slate `#13161e` → `#7a8e9f` | night or the deep layer: a near-monochrome grade |
| Jungle set (ref 5) | teal-greys `#496264` `#7c9796` `#a7bfb3` over black | everyday jungle floor and canopy |
| Poster (ref 6) | cyan `#55aecf` `#4b99b8`, pale `#a2c3c0`, + coral red / pink accents | the "purified" lower world: clean and bright |

### 2.4 Creatures
- Insects are **armoured, segmented, rounded**: plates over plates, a soft underside. Eyes or
  lenses are the **only bright spot** and tell their mood by colour (calm vs angry).
- They are **huge but slow**, and they're scenery as much as threat: a body filling a cave is a
  landscape (ref 5, bottom right).
- Small fliers are **dragonfly-like**: long bodies, glinting wings, in loose swarms (ref 5, top left).

## 3. What we already have that fits

- **Made and living** (`references/story/made_and_living.md`): made collectors, junk creeping back,
  real vs made animals. A jungle that eats junk is its natural opposite.
- **Permivor dungeons**: dead, nature-powered machines. A wreck with growth through its ribs is the
  same picture.
- **Fauna**: biomechanical ambient animals (14 species, 6 behaviours). There's room for an insect
  family.
- **Creeping vines** (WorldVines: mesh-crawl tendrils, grow-reveal shader) for hyphae curtains.
- **Tree generator** (TreeSpecies / TreeBuilder, BLOBS foliage) for cap-and-stalk and puffball trees.
- **Night glow, FX glow, sun shafts, GroundMist / cloud banks, rain motes**: the lighting tools
  the glow woods need.
- **Tiers underworks** and **Sunken Bay / snow meltwater**: underground and clean-water places.

## 4. Proposals for our world (all ours, none copied)

### 4.1 The cleaning wild (theme)
The **Overgrowth**, a working name to replace: a soft, spore-thick wild that spreads over old
dumps and dead machines. People fear it as rot. In fact it is **eating the junk and the poison of
the made world** and leaving clean ground beneath. That fits *made and living*: the made world
leaves junk, and the living world cleans it.
- Under it (an underground layer, like the underworks) everything is **pale, quiet, clean**:
  stone-white root columns, clear water, fine sand (the poster palette).
- Story hook (open): who is right to burn it back? Does Aspect help it or the towns?

### 4.2 Plants (tree generator presets + brushes)
1. **Capstalk**: thin pale stalk, flat or cupped cap, 0.5–8 m. Cap underside glows at night.
2. **Puffhead**: stalk with a round white spore head. Pops when brushed, giving a burst of drifting
   1-px spores (N64 emitter).
3. **Cushion mound**: furred dome in moss-teal, ground cover at 0.3–2 m. The jungle's "bush".
4. **Curl**: a fiddlehead stalk curled at the top (grass-tuft family, white-blue).
5. **Fan coral**: spiny radial head on a short stem, dark red or violet. One of the few warm or dark
   accents.
6. **Pitted pad**: a huge flat leaf, holed like lace, to walk on (platforming, a tactics tile).
7. **Hyphae curtains**: pale threads hanging off ledges and roofs (WorldVines, white-grey style).

### 4.2b Spore producers (user refs `spore_ref_1..3.jpg`, 2026-12-05)
Clusters, never singles, growing out of something: slender stalks that bend a little, each its
own height, the tallest at the back.
- **Dome cluster** (ref 1): grey-brown felted domed caps on tall cream stalks; the gill band under
  each rim warm orange, glowing at night (the one warm glow in the wild - backlit gills), on a dark
  mycelium-bound root chunk with pale threads.
- **Cone cluster** (ref 2): brown conical caps with a cream rim on thin copper-tinted stalks,
  leaning out of a dark log crusted with white cup fungi.
- **Puffball cluster** (ref 3): fluffy white round heads on slender tan stalks out of a mossy log.

### 4.3 Bugs (Fauna family "shellbacks", biomechanical like the rest)
- **Grazer**: slow, many-plated, 2–4 m, a single lens row that tints with mood (teal calm, amber
  wary). A herd moves through, and you move round it. Not the film's giant: no red domed eyes, a
  different body plan (a low armadillo-like dome on many short legs).
- **Glass-wing**: dragonfly-like swarms over open water and above the canopy (GLIDE / DART).
- **Spore-mite**: tiny hopping glints on cushion mounds (scale ×1.7 like other small fauna).
- **Burrower**: a segmented back that surfaces in sand and sinks again (desert edge of the wild).
- The glowing hunt animals ([[wildlife-hunting]]) could be **wild-born**, the reason the hunt matters.

### 4.4 Environment and look
- **Spore air**: a Zone weather "spores": 1-px pale motes drifting up slowly, denser in shafts
  (reuse the rain/mote passes; no streaks).
- **Glow woods night**: interior grade near black with a cool glow from caps and stalks (night_glow
  on PixelSurface; FX_CODE keeps it out of the palette's warm shift). Only creatures carry warm colour.
- **Light shafts** through canopy holes by day (existing sun shafts).
- **Desert edge**: sand and dust clouds as rounded cumulus banks (cloud_banks GroundMist) at the line
  where wild meets desert. Ref 1's puffy dust is a great read in pixel art.
- **Wreck in the wild**: a Permivor or old ship's ribs with growth through it as a set piece.

### 4.5 Where it could go
- **Old Forest** (east, past the Hillside gate) going deep: forest_tactics gorge/vale become the
  wild's edge, then a new interior map.
- **Desert edge**: the Mesas' south side, where the wild has crept over a dump.
- **Underneath**: the clean layer as an underground map (underworks tech: backdrop overrides, lamp cap).

## 5. Rules (so it stays ours)
- No many-eyed red-eyed giant insect, no named film places or creatures, no gliders, no masks
  against spores (find our own sign of danger), no film characters or costumes.
- Shapes and palettes go through our tactics look: 1 m tiles, 0.5 m steps, the market's value range.
- Glow is cool (except the dome clusters' backlit gills), other warm colour means a creature, and junk lines are straight while the living ones curve.
