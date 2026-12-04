# Ralph McQuarrie — a study, and what it means for this game

Written 2026-12-03. Purpose: borrow the *principles* behind McQuarrie's work for our own
pixel-art world. Nothing here copies his specific designs (no Star Wars ships, droids,
characters or locations) — the goal is the way of thinking, translated into our look.

Facts in section 1 are sourced (links at the end). Sections 2–4 are my own analysis of the
published paintings; treat them as a designer's reading, not documented method.

---

## 1. The artist (sourced)

- Born 1929 (Gary, Indiana), raised on a farm near Billings, Montana; Korean War veteran. Died
  2012, aged 82.
- Trained eye of a **technical illustrator**: worked at Boeing as a technical / preliminary-design
  illustrator; also produced animations of the Apollo flights for CBS News (one source frames this
  as NASA work — less certain).
- Hired by George Lucas in the mid-1970s; his **production paintings** (about twenty-one for the
  first film) helped win the studio's approval. They were *persuasive* documents as much as art.
- Medium: **gouache, or acrylic and gouache, on illustration board**, sometimes over graphite.
- Later work: The Empire Strikes Back and Return of the Jedi previsualisation, Raiders of the Lost
  Ark, E.T., Back to the Future, Total Recall, Cocoon (Academy Award, visual effects).
- Critics credit him with pioneering the **"used future"**: technology worn, dusty, lived-in.
- Droid work grew from Art Deco precedent (the Metropolis robot) and his first versions were
  often **squatter / simpler** than what reached the screen; later productions (Rebels, The
  Force Awakens) went back to his unused concepts.

## 2. How the paintings work (analysis)

### 2.1 Scale and the tiny figure
- A **small human figure** against something vast is his signature move: a lone traveller under
  enormous architecture, a ship over a canyon. The figure gives the scale *and* the emotion
  (isolation, wonder).
- Horizons sit **low**; skies take half the frame or more. Architecture rises in **simple
  monumental primitives** — domes, cylinders, cones, slabs — read as silhouettes first.

### 2.2 Value before colour
- Each painting reads as **three or four value bands**: a dark foreground silhouette, a mid
  ground, a pale atmospheric distance, and the sky. Detail lives only where the value contrast is
  highest (usually near the figure).
- **Atmospheric perspective** does the depth: distant forms go lighter, cooler, lower in
  contrast, flatter — eventually just shapes cut from the sky colour.

### 2.3 Limited, world-specific palettes
- Each place is **one temperature family** with a single accent: a sandy ochre world with a
  cool shadow; a blue-white ice world with warm interior light; a murky green swamp with a pale
  sun; a peach-and-lavender cloud city. The accent is usually **light** (a window, an engine, a
  sun), not a painted colour.
- Colour is **matte** — gouache has no gloss; highlights are pale opaque strokes, not specular.

### 2.4 Light
- One **strong, directional light** per scene, often backlight or a low sun; rim-lit silhouettes;
  long cast shadows; glowing sources in otherwise dim interiors.
- Skies are smooth **gradients** with banded clouds; suns and moons as flat discs.

### 2.5 Machines (the industrial designer's eye)
- **Primary volumes first**: a sphere, a cylinder, a dome, a box with chamfers. Read the whole
  machine in one glance.
- Then **aerospace detail in bands**: panel lines, vents, ribbed rings, hatches — concentrated in
  belts and around joints, leaving big quiet surfaces.
- **Anthropomorphic gesture** with minimal features: a single lens or slit reads as a face; a
  tilt of the head reads as curiosity or menace.
- **Wear**: streaks below vents, chipped paint at edges, dust settling on top surfaces, mismatched
  replacement panels.
- Purposeful silhouettes: you can guess a machine's job from its outline.

### 2.6 Persuasion
- Every painting tells a **moment** (someone arriving, a confrontation, a discovery). The image
  sells a story beat, not a model sheet.

## 3. What this means for our game

Our existing look: front-on pixel art (pitch 30), flat colour with patterned textures, outlines,
baked light, region palettes (market, forest, desert, bay, snow). Translation:

| McQuarrie principle | In our pixel world |
|---|---|
| Tiny figure vs. vast structure | Each zone gets **one landmark** far bigger than the player (the windmill, a dead machine, a temple face) placed on the **north edge**, so the front-on camera frames the player small against it. |
| Low horizon, big sky | Our camera looks down; we can't show big skies in play, but **transitions, intros and the map screen** can: intro pans that pitch up to the sky; backdrops past the north edge. |
| Value bands / atmospheric depth | Distance haze toward the sky colour for anything past the north edge (the forest behind Mossbridge, mountains): lighter, cooler, flatter, outline-free. The play space stays crisp. |
| Limited palette + one accent of light | Each region keeps one temperature family; **light is the accent** (lamps, glowing lenses, eyes, crystals). Our glow pixels already do this — keep them rare and meaningful. |
| Matte, no gloss | Keep specular off; highlights as pale flat bands (our pixel stage already favours this). |
| Primary volumes + banded detail | Machines (and buildings) built from a few primitives; detail only in **belts** (a stripe band, a rivet ring), quiet surfaces elsewhere. Matches our "stripe and border" cloth rule. |
| Used future | Dead kinetic machines (Permivors) are *old*: moss on top surfaces, rust streaks under joints, verdigris on bronze, a replaced panel in a different metal. |
| Gesture over detail | Machines show intent by tilt and lens: a sentinel's head tilts to look; its lens glows brighter when it has seen you. |
| A story moment | Encounters staged as scenes: a sentinel hovering over a body of moss; a guardian half-buried, waking as you pass. |

## 4. New sentinel concepts (built — game/actors/enemies/sentinel)

All share the family rules: primary volumes, one glowing lens (the only bright accent), detail in
belts, verdigris bronze + iron + one pale stripe, moss on top, our own shapes.

1. **Watcher** (the existing Sentinel): squat dome head, banded drum, three dangling pincer arms.
   Mid-weight melee.
2. **Lantern**: a tall slender cylinder hovering upright, a hemispherical cap, a single
   horizontal visor slit as its face, three short stabiliser fins at its base, a ring of vents.
   Reads as a lighthouse. Keeps its distance, circles wide.
3. **Bulwark**: a heavy squat barrel body on two thick digitigrade legs, a big shield plate on one
   arm, a small lens peeking over it; mossy top. Slow, guards often, hits hard.
4. **Mote**: a small sphere with an equatorial ring and one lens, fast and skittish; meant to come
   in threes.

## 5. Zone look (prototyped on Mossbridge, 2026-12-03)

- **Atmospheric depth**: LevelData.pixel_haze (start / full / amount / the edge) + haze_dir +
  haze_color - surfaces past the map's north edge fade lighter, cooler and flatter toward the
  region's air (pixel_surface.gdshader). The play space stays crisp.
- **Palette discipline**: LevelData.pixel_harmony (strength, saturation kept) + shadow / light
  tints per region (setup_market_tactics REGION_LOOK: town lavender shadows / warm lights,
  desert rose-violet / gold, bay teal, snow blue, forest blue-green / pale warm). Glow parts
  untouched - light stays the accent.
- **Monument**: plan feature "monument" (dead_machine) - Mossbridge's "Sleeper", a colossal dead
  sentinel half sunk in the forest past the north edge: stepped bronze dome, a great dead lens
  facing the camera, one arm arching into the earth, mossed over; hazed to a silhouette.
- **Used-future wear**: grime streaks run down from window sills (every house); moss on the
  machines' tops, rust under their joints.

- **Monuments per region** (plan feature "monument", `design`): forest "dead_machine" (the Sleeper,
  Mossbridge); town "great_wheel" (a stalled cogwheel on edge, plaza); desert "sun_mast" (a toppled
  sun-collector dish, mesas); bay "keel" (a machine-leviathan's spine and ribs, yard); snow
  "strider" (a kneeling tripod walker with a snow cap, headworks).
- **Distance without outlines**: past a third of the haze ramp a surface tags itself HAZE_CODE (54)
  and the pixel stage gives it no edges, creases or bevel; nearer things still outline against it.
- **Grass in the haze**: tufts take the same haze and harmony as the ground under them.
- **Sky past the haze**: a tall banded card (pixel_haze_sky.gdshader) far out along haze_dir - the
  air at the horizon deepening upward, thin cloud streaks.
- **Arrival vista** (Zone.vista_time / vista_pitch / vista_ahead / vista_rise): the first entry
  each session, the pixel camera starts looking out level at the monument and the sky and eases
  down onto the player; the stick hurries it; the area title card still shows. On in every zone
  with a monument.

Not built yet: monuments for the remaining maps (one per region so far).

## 6. Figures: the townsfolk (2026-12-04)

The user felt the townsfolk looked out of place. Principles from his figure work (no designs
taken), as built in `tests/pixel/char_styles.gd` (TOWNSFOLK presets):

| Principle | In the townsfolk |
|---|---|
| Silhouette first, above all the head | each body its own headgear: wide woven cone hat, head wrap, deep pointed hood, a salvaged machine dome, goggles on the brow |
| Humble, monk-like layered cloth | robes to the shin, long tunics, cloth pulled over the lower face; hems in a stripe and a dark border |
| Old-world dress mixed with industrial gear (a used future) | parts scavenged from the dead machines: a verdigris-bronze shoulder plate, a lens worn on a cord, a pack frame with a bronze canister |
| Limited, world-specific palette | cloth muted to earth (umber, moss, clay, rust, slate, ochre), one accent each |
| Faces half hidden | hoods, wraps and masks round the dark eyes - the wanderer's mystery, quieter |

Sources: [Wikipedia](https://en.wikipedia.org/wiki/Ralph_McQuarrie),
[SlashFilm on the helmet brief](https://www.slashfilm.com/850333/darth-vaders-helmet-design-solved-a-practical-problem-in-the-star-wars-script),
[StarWars.com, early character concepts](https://starwars.com/news/5-early-star-wars-character-concepts),
[V&A, costumes](https://www.vam.ac.uk/mused/films-shows/ranked-the-10-most-iconic-costumes-in-star-wars/).

## Sources
- [Ralph McQuarrie — Wikipedia](https://en.wikipedia.org/wiki/Ralph_McQuarrie)
- [Lucas Museum — artwork records (medium)](https://lucasmuseum.org/art-and-artists/artworks/7)
- [StarWars.com — How to spot a Ralph McQuarrie](https://starwars.com/news/how-to-spot-a-ralph-mcquarrie)
- [StarWars.com — Celebrating a Master](https://www.starwars.com/news/celebrating-a-master-inside-star-wars-art-ralph-mcquarrie)
- [Creative Bloq — How Ralph McQuarrie built a universe](https://www.creativebloq.com/inspiration/star-wars-art-1233579)
- [Sideshow — Ralph McQuarrie sci-fi art](https://www.sideshow.com/blog/ralph-mcquarrie-sci-fi-art)
- [CBS News — obituary](https://www.cbsnews.com/news/star-wars-designer-ralph-mcquarrie-dead-at-82)
- [AV Club — Lucas owes the look of Star Wars to McQuarrie](https://www.avclub.com/george-lucas-owes-the-look-and-feel-of-star-wars-to-one-1819602805)
- [Slashfilm — The Force Awakens and McQuarrie's unused art](https://www.slashfilm.com/ralph-mcquarrie-force-awakens/)
- [Den of Geek — Rebels and McQuarrie](https://www.denofgeek.com/tv/how-ralph-mcquarries-art-inspired-star-wars-rebels/)
