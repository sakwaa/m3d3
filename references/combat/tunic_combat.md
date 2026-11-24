# TUNIC combat: parry, dodge roll, shields (timing reference)

We copy timing and rules from these clips, never the assets, art or designs. The stamina bar is
out of scope. It is noted only where it changes a rule.

## Sources

Frames were read by eye from contact sheets in the session scratchpad, not in the repo. Frame
numbers are absolute frames of each video at its own fps.

| Tag | Video | YouTube id | fps | Used for |
|---|---|---|---|---|
| **PR** | "Parry Mechanics \| TUNIC" (lowhound1, 7:44) | DwvEu6Ux5pM | 60 | parry on a spear + tower-shield enemy, combo, roll; transcript |
| **SB** | "Tunic - How to kill that Shield Bro - Easy to hard methods" (0:51) | f6QUsdAFjHQ | 60 | parry + punish on the same enemy, the ways past its shield; on-screen captions |
| **GK** | "Garden Knight (No Hit)" (3:20) | 8D8k3rKDOCo | 59.94 | boss telegraphs, punish window, boss hit flash |
| **HP** | "TUNIC - How to Parry" (1:06) | UAsUDhygAkw | 24 (the demo looks slowed, see below) | tap vs hold input; transcript |
| **TT** | "10 Pro Tips … Tunic" (Gaming Instincts, 3:21) | oU54W9oRxg4 | transcript only | shields, rolls |
| **CAT** | "Tunic To Defeat Tall Enemies With Shield" (0:51) | AX0AkuGPugM | transcript only | bombs vs big shielded enemies |

Not used:
- CshteCN5MRs and _MJnJMjFCts were 30 fps duplicates of the above.
- W4XpdRRZsQc is no longer available.

Secondary text:
- The GamePressure guide "Tunic: Parry and dodge" (gamepressure.com/tunic/parry-and-dodge/z6f96a).
- itch.io forum posts turned up by a search. They are unsourced and are flagged below.

## Measured

### Parry: a successful parry, two independent 60 fps clips

The parry is not a perfect-block reflex. It is a dedicated **shield-swipe move**. On success the
game plays a long, readable **"parry moment"**: a freeze with a zoom and a glow, then a ring
burst, and the enemy is left stunned.

**PR, frames 5244–5339, against the green-cloak spear + tower-shield enemy:**
- 5244–5279: the fox approaches. The enemy stands behind its shield.
- 5280–5283: the enemy raises its spear (4 f visible wind-up).
- 5284–5285: the spear thrusts.
- **5286: parry contact.** A white-green glow bursts on the fox's shield, and the camera
  **zooms in**.
- **5286–5315 (30 f, 0.50 s): freeze.** The glow holds and both fighters hold their poses. This
  is a long hitstop.
- **5316–5327 (12 f, 0.20 s): release.** An expanding green ring breaks out from the shield,
  with sparks flying off it. The zoom returns.
- **5322 onward: stun.** The enemy shows a cyan swirl on its head with its guard dropped. It is
  still stunned at 5339, where the sheet ends.
- In the 10 fps pass the fox hits it repeatedly from 90.8 s (frame about 5448), and it dies at
  92.5 s (frame about 5550). The enemy made **no counter-attack in the ~3.9 s from the parry to
  its death**.

**SB, frames 2200–2415, the same enemy type:**
- **2209 and 2211:** the whole enemy flashes **white/purple** for single frames. This is the
  attack tell. The GamePressure guide says the same: "a white glow around an enemy that is
  attacking".
- 2247–2249: the enemy lunges and thrusts. The tell is **38 f (0.63 s)** before the thrust.
- 2231–2247: the fox shows a small blue/purple glint at its shield. This is the pre-emptive
  shield tap (see the caption below).
- **2250–2279 (30 f, 0.50 s): freeze + zoom + shield glow.** Identical to PR.
- **2280–2290 (11 f, 0.18 s): green ring burst.**
- **2291 onward: stun.** The enemy goes dark with a cyan swirl at its head, its shield
  lowered/aside.
- The fox lands sword hits (orange-fire hit flashes) at **2342, 2350–2354, 2363**. It pauses,
  then hits again at **2391, 2401–2405, 2415**.
- The enemy collapses at about 41.0 s (frame about 2460). Its death ring shows at 41.2 s.
- So the enemy stayed open **≥ 169 f (2.8 s)** after the stun began and never attacked back.
  The hits may also extend the stagger; that can't be told apart here.

The two clips agree to the frame on the **0.50 s freeze** and the **0.18–0.20 s ring**.

### Parry input: the HP demo at 24 fps

- **Tap (no enemy), frames 432–444:**
  - The shield is swung out in front for 2 f (433–434).
  - It sweeps down and to the side over 435–443.
  - The fox is back to idle at 444.
  - That is 11 f, 0.46 s, on this footage.
- **A successful parry against a red enemy, frames 728–771:**
  - The shield is presented at 734–735.
  - The glow and zoom start at **736**, 2 f after the shield is presented.
  - The freeze lasts 736–761 (26 f, 1.08 s), and the ring lasts 762–770 (9 f, 0.375 s).
- These durations are about **2x the 60 fps clips**, so this demo segment is almost certainly
  edited in slow motion. Use it only for order and proportion: shield out, then contact within a
  couple of frames, then a long freeze, then a ring. Do not use its absolute times.
- A green stamina bar appears under the fox when it taps. Parrying costs stamina; we ignore that.

### Player sword combo (PR, 60 fps)

**Against a small red enemy, frames 8020–8119** (the small fry die in one combo):
- Hit 1 at **8031**. White radial streaks burst from the enemy and last until about 8046
  (≈ 15 f).
- Hit 2 at **8057**, 26 f later. The streaks last until about 8070.
- A swing arc (pale blue crescent) at about 8068–8075.
- The finisher lands at **8094** with a larger white burst over 8094–8109. The enemy dies: its
  coin ring appears at about 8105.
- The fox steps/lunges forward a little on the finisher (8092–8094). This is the first and only
  visible lunge.

**Against the Garden Knight (GK, 59.94 fps)**, hits land at **677, 687, 703, 712 (and maybe
716)**. That is 4–5 hits, **10–16 f apart (0.17–0.27 s)**.

The gap between hits is 26 f against the small enemy but 10–16 f against the boss. The likely
reason is that small enemies get knocked back and the fox re-closes between hits. We infer that
the **true swing cadence is about 0.2 s** when nothing interrupts it.

A charged or heavy attack was **not seen** in any clip.

### Dodge roll (PR, 60 fps, frames 8190–8253)

- The fox runs (8190–8207), then the roll starts at **8208**. A white dust puff appears at 8209.
- **Tumble: 8208–8232 (≈ 24 f, 0.40 s).** A trail of dust puffs follows it. The puffs fade by
  about 8236.
- **Get-up into a run by about 8240–8243 (≈ 8–10 f, 0.15 s).**
- **Total roll to control: ≈ 32–35 f (0.53–0.58 s).**
- **Distance: about 2.5–3.5 of the fox's body lengths.** The camera follows the fox, so this is
  a rough estimate read off the ground tiles; see the uncertain list.
- No invincibility window can be seen in the footage; nothing hits the fox mid-roll in these
  clips.

### Enemies with shields (SB, PR, 60 fps)

**The spear + tower-shield enemy ("Shield Bro"):**
- It stands with a full-height shield in front.
- It telegraphs with a **whole-body white/purple flash**, two single-frame flickers 2 f apart.
  This comes **≈ 0.6 s before the thrust**.
- Its visible arm wind-up is short (≈ 4 f in PR), so the flash is the real tell.
- The SB clip shows four ways past the shield:
  1. **Bomb (0:04–0:11).** One bomb engulfs it in fire. The fox then hits it in the open
     (9.0–11.5 s), and it dies at 11.5 s.
  2. **Grapple/pull magic (0:14–0:18).** There is a pink star flash on the enemy at 16.0 s.
     Afterwards it is exposed and the fox's hits land.
  3. **Magic beam (0:20–0:24).** A purple beam hits it at 20.5 s and again at 22.5–23.0 s. The
     hits then land (23.5–24.5 s), and it dies at about 25.5 s.
  4. **Parry (0:34–0:41).** Measured above.
- Its sword hit flash is an **orange-fire silhouette alternating with a black silhouette**. The
  same reaction appears on the boss.

**Small red enemies with a shield and sword (PR 133–140 s):**
- The fox's hits land through what looks like their guard. They also show the ⚠ "!" alert icon
  over the enemy.
- They are killed by a single combo of about 3 hits.

### Garden Knight (GK, 59.94 fps)

**Overhead slam #1, frames 444–475:**
- A short swing-up over 444–447.
- **Impact at 449.**
- A **fire line stays on the ground 449–470 (≈ 21 f, 0.35 s)**.

**Slam #2, frames 560–640:**
- The boss is idle and tracking until about 574.
- **The wind-up starts at about 575**: the spear sweeps back, and the weapon rises over its head
  off-screen at 584–603.
- It comes down at 604–605, with **impact at 606**.
- That is a **≈ 31 f (0.52 s) telegraph** from the first wind-up motion to impact.
- The fire trail lasts 606–631 (≈ 25 f, 0.42 s). The boss drags its spear back over 632–640.

**Punish after slam #2:**
- The fox closes the distance, and its first hit lands at 677, 71 f (1.2 s) after impact.
- 4–5 hits follow (see the combo section).
- The boss's hit flash runs until 730, and it starts moving again at about 731.
- So it was **open for at least 125 f (≈ 2.1 s) after the impact**. The player used about the
  last ≈ 0.65 s of that (677–716) for 4–5 hits.

**Opening sequence, frames 380–428:**
- The boss strobes over 381–391 and again over 402–428. Fox hits show at about 401, 405 and 412.

**Boss hit flash:**
- It alternates a **solid orange silhouette for 2 f and a black silhouette for 2 f** (a 15 Hz
  strobe) while it is being hit.
- It keeps strobing for **about 14–18 f after the last hit**.

**Other attacks:**
- The boss also throws or thrusts its spear (8.0–8.5 s and 10.5–11.0 s, a burning spear flying
  across the arena).
- These were not frame-measured.

### Feedback cues (all clips)

**Parry:**
- A 0.5 s freeze with a camera zoom-in and a white-green glow on the shield.
- Then a 0.2 s expanding green ring with sparks.
- Then a persistent stun marker on the enemy: a cyan swirl over its head.
- HP's narration confirms a distinct parry sound.

**Sword hit:**
- White radial **streak burst** from the contact point, lasting ≈ 12–15 f.
- The enemy body flashes **orange / black** as a silhouette strobe.
- A short freeze is likely but **not measurable**, because the fox moves very little on the hit
  frames anyway.

**Kill:** a ring of orange coins/orbs bursts out of the enemy (≈ 0.5 s), and then it collapses.

**Camera shake:** none visible on normal hits. The boss slams fill the screen with flash
instead.

### Sword reach and trail (PR, 60 fps, frames from 133.5 s; measured 2026-11-23)

Read off 720p frames with the fox's height as the ruler (about 70 px on screen, ~10% of the
screen height - Aspect in the lab is ~9%). The camera's tilt (~42°, from the floor tiles'
diamonds) foreshortens depth, so these are ±25%.
- **Hits land with the fox's centre ~1.3 body heights from the enemy's centre** - a little
  further than the drawn blade + arm reaches (~0.85 body heights): the hit area runs past the
  blade, so cuts connect as they look about to.
- **The trail is a thin bright cyan-white smear** along the outer blade, gone in **3-4
  frames** - not a wide fan. It reads by brightness, on any floor.
- **The hit is the big effect**: white streaks shooting out radially for 12-15 frames.

Ours after this (CombatTuning `sword_reach` 1.75 m - was 1.4 - and `blade_extend` 0.35 m;
SwordTrail style TUNIC, 4-frame life; StreakBurst on every hit). In pixel art these effects
are drawn with n64_fx_glow (code 55): kept as drawn, not palette-snapped.

## From narration / captions / guides (not measured)

**Input, from HP:**
- "To block with the shield … press and hold R2." "Parry however requires you to simply **tap**
  R2 … and let the button go quickly."
- "A successful parry requires Fox to be in a shield swiping animation at the point in which the
  enemy would have struck."
- A melee enemy is "temporarily stunned". A **projectile is deflected back to the enemy**.

**SB on-screen caption:**
- "You need to **pre-emptively tap your block button twice** to parry. Inch slowly toward spear
  bro, parry, do it again till it connects."
- "(ability card Aura's Gem – **increases parry window**)". The window is a tunable stat that an
  upgrade widens.

**PR, lowhound1:**
- The parry is "an old school Dark Souls parry with a windup … a huge windup. It's nearly two
  whole seconds". This is clearly the whole parry sequence including the freeze, and it is
  exaggerated: the 60 fps footage gives about 0.7 s from contact to release.
- You can block and parry projectiles, and kill enemies with their own projectiles.
- "If many attacks are going to hit you more or less at the same time, you just have to **parry
  one of them and then you'll parry all of them**."
- Against the "pigs with shields and swords", **block them, then as soon as you block, kill them
  with a single combo**.

**TT, Gaming Instincts:**
- Shielded enemies: "hit them from behind because the shield will protect them, making your
  **sword bounce back** towards you, causing you to **get stuck in animation for a bit**."
- "If they do turn around on you … **wait for them to strike and then go in** for a hit."
- Rolling: "you do get **invincibility frames** and can go through enemy attacks for the most
  part."
- "For the big green guys use the **dynamite to get rid of their shields**."

**CAT:** large shielded enemies are beaten with bombs. After a bomb, "they can't move so they'll
just sit there" while you hit them.

**GamePressure guide:**
- Parry is a quick tap, not a hold, and it must be timed into the enemy's attack animation.
- A successful parry **interrupts the enemy's combo** and stuns it, so you get **a few free
  hits**. A failed parry means you take the hit.
- The roll makes you "invulnerable … for a fraction of a second".
- With no stamina left you still roll, but **a shorter distance**, and you may not avoid the hit.
- The roll is upgradable late in the game, into a flash-step (Gamepur).

**itch.io forum posts (unsourced, low trust):** roll i-frames have been quoted as ~0.1 s, ~0.3 s
and "1 s" for a normal roll, and ~0.2 s for an enhanced one. The three claims disagree, so don't
rely on any of them.

## Inferred / uncertain

- **Parry active window:** not directly measurable, because the input frame isn't visible.
  - The bounds we have: in HP, contact came within 2 f of the shield being presented. In SB, the
    pre-emptive tap glint started about 19 f (0.32 s) before contact and still parried. That
    suggests the swipe stays "parry-active" for roughly 0.1–0.3 s.
  - The 24 fps tap animation, 0.46 s and probably slowed 2x, gives a whole swipe of ≈ 0.23 s at
    real speed. The active part is presumably the front half of that.
- **Late/failed parry:** never shown. From the text, a mistimed parry takes the hit, and so does
  a parry with no stamina.
- **Holding block vs moving:** not shown in frames. Narration implies that a held block absorbs
  the hit and then lets you counter immediately ("as soon as you block, kill them").
- **Shield-bounce on hitting a guard:** from narration only ("stuck in animation for a bit").
  Its duration is unknown.
- **Does the shield enemy turn to face you?** TT says "if they do turn around on you", so yes,
  but slowly. The turn rate is unknown.
- **The parry stun length** was ≥ 2.8 s (SB) and about 3.9 s (PR), but the fox was hitting the
  enemy the whole time. We can't tell whether the stun was simply long or whether hits extended
  it. TUNIC players describe a parry as giving "a few free hits", which fits a 1.5–3 s stun.
- **Roll distance** rests on a camera that follows the fox. Treat 2.5–3.5 body lengths as ±1.

## Numbers to start from (ours, seconds)

These are starting values. Where one is our choice rather than a measurement, the Notes column
says so.

| Thing | Value | Notes |
|---|---|---|
| Parry input | **tap** shield (release within ~0.2 s); **hold** = block | from HP/GamePressure |
| Parry swipe animation (whole) | 0.25 s | from the HP tap, de-slowed |
| Parry active window | 0.15 s (first part of the swipe) | ours; tunable stat, as Aura's Gem widens it in Tunic |
| Parry success freeze (hitstop + zoom + shield glow) | **0.50 s** | measured twice at 60 fps |
| Parry release ring / shove | **0.20 s** | measured 0.18–0.20 s |
| Enemy stun after a parry | 2.0 s (plus extensions from hits, open question) | ≥ 2.8 s observed while being hit |
| One parry covers simultaneous attacks | yes | narration |
| Projectiles parried | reflected at the shooter | narration |
| Sword hit cadence (uninterrupted) | ~0.2 s per hit, 3-hit combo, longer finisher | boss 0.17–0.27 s; small enemy 0.43 s (knockback) |
| Finisher lunge | small step forward (< 1 body length) | measured, but the distance is rough |
| Hit spark (radial streaks) | 0.2–0.25 s | 12–15 f |
| Enemy hit flash | strobe orange/black, 2 f each (0.033 s), until 0.25 s after the last hit | GK |
| Roll tumble | **0.40 s** | 24 f |
| Roll get-up to control | 0.15 s | total ≈ 0.55 s |
| Roll distance | ~3 body lengths | rough |
| Roll i-frames | 0.25 s starting ~0.03 s in | ours; not measurable, narration only confirms they exist |
| Shield-enemy attack tell (body flash) | **0.6 s** before the hit | SB, 38 f |
| Shield-enemy arm wind-up | 0.07–0.1 s | the flash is the real tell |
| Shielded enemy hit from the front | sword bounces, player locked ~0.4 s | ours; duration not measured |
| Ways past a shield | parry → stun, attack from behind, wait out its attack and punish, bomb/explosive, magic pull/beam | |
| Boss heavy slam telegraph | **0.5 s** | 31 f |
| Boss lingering ground hazard after a slam | 0.35–0.42 s | fire line |
| Boss punish window after a slam | **≥ 2.0 s** | fits 4–5 hits after closing the gap |

## Open questions

1. When is the parry active inside the swipe, and how long does it last? This needs a 60 fps
   clip with an input display (a speedrun or tech video with an input overlay), or a
   data-mine/wiki source.
2. What does a late or failed parry do? Is it a full hit, chip damage, or a guard break?
3. How long is the stun from a parry when the player does nothing? Do hits extend it?
4. Roll i-frames: start frame and length. Can a roll be cancelled into an attack (or the
   reverse), and is there a buffer for presses?
5. The shield bounce when hitting a guard from the front: its length, and whether it
   punishes/opens the player.
6. Do shielded enemies turn to face the player, and how fast? Is a back attack always unblocked?
7. Does a held block cost anything apart from stamina, which we are skipping? Is there a guard
   break against heavy hits?
8. Charged/heavy attack: none was seen. Does TUNIC have one, or should we design our own?
