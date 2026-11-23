# Aspect's combat: draft spec v0.1 (2026-11-23)

Reference: TUNIC (timings in `tunic_combat.md`). We take three things from it: the **parry /
timed block**, the **dodge roll** and **enemies with shields and armour**. We leave out its
stamina bar. This is a draft to react to; every number lives in a live-tuned `CombatTuning`
resource, as the climb's numbers do.

## The loop

> **Read the tell → answer it (parry, roll or step out) → the guard opens → punish → reset.**

An enemy is never beaten by mashing at its front. Each defence has a way past it that the
player must read and time. Damage comes in **punish windows**, which are short and generous
(2–4 hits).

## Aspect's verbs

| Verb | Input | Rule | Start values |
|---|---|---|---|
| **Attack** | Attack | The swing we already have (picked by stick direction, MM-style). 3-hit string, then a finisher with a small lunge. | ~0.2 s between hits |
| **Block** | hold Guard | GuardState: covers a 140° arc in front. Blocked hits do no damage but push Aspect back. | hold |
| **Parry** | **tap** Guard (released within 0.2 s) | A 0.25 s swipe that is **active for its first 0.15 s**. Any hit landing then is parried: every attacker hitting at that moment is stunned and projectiles fly back. | window 0.15 s (a stat that upgrades can widen) |
| **Roll** | **Roll** (the old jump button: there is no jump - running off a ledge jumps automatically, as in OoT) | 0.40 s tumble plus 0.15 s get-up, covering about 3 body lengths. Invincible from 0.03 to 0.28 s. Can be cancelled into an attack from the get-up. | i-frames 0.25 s |

**Parry success:**
- a 0.50 s freeze with a small zoom-in and the shield glowing;
- then a 0.20 s ring burst that shoves the attacker back;
- the enemy is **stunned for 2.0 s**: guard down and every GUARD strike point OPEN. A finisher ends the stun.

**Late or failed parry:** the hit lands as if Aspect weren't blocking. A deliberate choice: the
parry is a gamble, while a held block is the safe option.

**Z-targeting dodges (2026-11-23):** Roll while Z-targeting picks by the stick against the
target line (`CombatTuning.side_roll_from` 50°, `backflip_from` 135°):
- **side roll** (Wind Waker): a sideways tumble *round* the target, on a circle at the distance
  it started from, still facing it (0.35 s + 0.12 s, 2.6 m); the target let go mid-roll, it
  carries on the way it was going;
- **backflip** (OoT): a jump back head over heels, facing the target (0.45 s + 0.12 s, 2.4 m,
  0.9 m high);
- both have the roll's i-frames. **Into a wall:** stopped, bounced off `dizzy_bounce`, and
  **Dizzy** for `dizzy_time` 0.5 s - open, no guard, no attack. The tumble eases back upright
  from wherever it got to (a flip stopped in the air drops under gravity), the dizzy wobble
  eases in over it.
- Stick forward or at rest: the forward roll, as before.

**Parry, built (2026-11-23).** Aspect has a shield (a stand-in round buckler,
`characters/props/practice_shield.tscn`: on the left arm while fighting, slung on the back
otherwise). A fresh Guard press is the parry swipe (ParryState: `parry_swipe` 0.25 s, the first
`parry_window` 0.15 s parries); held on past the swipe it's the block (GuardState). Parried:
both freeze `parry_freeze` with the shield glowing and the attacker white, a RingBurst
(`parry_ring`) shoves the attacker back 1.2 m, StunnedState for `parry_stun` (stars overhead;
GUARD / ARMOR points open; hits land without ending it and shove it a fifth as far). A hit
after the window lands in full. The lab's frame meter shows the window and grades each guard
press against the enemy's blow: ON TIME / EARLY / LATE by n frames.
Not yet: projectiles parried back (no enemy shoots yet), the camera's zoom on the freeze.

**Also built (2026-11-23):** getting hit (`hurt_iframes` 0.8 s blinking, hearts HUD), the
shield Wolfos (lab key 6), enemy hits strobing orange / black, finished enemies blinking out
in a ring of motes (neutral until decision 4), one attacker at a time (attack tokens), early
attack presses buffered (`attack_buffer`), and the lab's takes (7 record, 8 replay, 9 save).

## Enemy defences (the strike points we already have)

| Defence | How it holds | Ways past it |
|---|---|---|
| **Shield (GUARD points)** | Up while it guards. Turns to face Aspect at a limited rate. Hitting it from the front ricochets the sword and locks Aspect up for 0.4 s. | **parry → stun**; **roll behind** (it turns slowly); **wait for its attack** (the shield drops while it attacks: punish the recovery) |
| **Armour (ARMOR points)** | Always up. Blades up to its hardness bounce off. | **Parry stun** loosens armour for its length. Later: heavier weapons or items crack plates one at a time (break pieces, not a meter). |
| **Open weak point** | Hidden or covered most of the time. | Exposed by a stun, or by the enemy's own attack recovery (a boss after its slam). |

**Every enemy attack has a readable tell.**
- A **body flash about 0.6 s before the hit** is the main tell; the wind-up animation can be short.
- Heavy attacks get about 0.5 s of wind-up, followed by about 2 s of recovery to punish.

## The first enemy for the lab (proving the loop)

The **Wolfos with a shield arm**, a single archetype:
- a guard stance that tracks Aspect;
- one thrust attack with the 0.6 s flash tell;
- a recovery to punish;
- a stun when parried.

Success test: in the lab, a fight is won only by reading it, every hit Aspect takes feels fair,
and each of the three ways past the shield (parry, roll behind, punish the recovery) works.

## Feedback (most already built)

- **Hits:** freeze frames, red flash, the burst along the swing's plane, the sword trail.
- **Ricochet:** sparks and a "tink" sound; the 0.4 s lock-up shows as recoil.
- **Parry:** the freeze, the glow and the ring above. An enemy hit by the parry flashes **white**,
  not red, so the player learns "that was the timing".
- **No camera shake** on normal hits (Tunic doesn't shake either).

## Decisions

Decided (2026-11-23):
- the Roll button replaces Jump;
- a late parry is a full hit;
- the stun starts at a fixed 2 s.

Still open: (4) story fit, whether finished enemies die or are freed / mended; (5) a heavy or
charged attack.

## Next build steps

1. `CombatTuning` resource holding these numbers, live-reloaded.
2. **Combat lab zone**:
   - debug only and never findable;
   - pixel mode, same settings as the game;
   - spawn pads and a reset;
   - a **frame overlay**: Aspect's and the enemy's wind-up / active / recovery bars and the
     parry window, with each press marked early / on time / late;
   - an input log and replay for clips.
3. ~~Roll~~ (LocoRoll, built); parry on Aspect (a tap vs hold split on GuardState).
4. The shielded Wolfos (guard tracking, tell flash, thrust, stun).

**Wolfos rebuild (2026-11-23, after comparing a recorded lab fight with TUNIC).** Before it,
the Wolfos guarded 2 frames after a swing started and countered every block; Aspect's 0.5 s
recoil outlasted the counter, so every swing at its front cost a heart. Now:
- guards only after the target has kept swinging `EnemyProfile.guard_reaction` (0.3 s): the
  first cuts of a string land;
- now and then stands with its guard up while squaring off (go round it, or wait it out);
- strikes when walked into, sometimes snaps back after being hit;
- every claw starts with the **tell**: a violet double flicker `CombatTuning.tell_flash`
  (0.6 s) before the blow, stood still; from the flash to the blow it is **committed** (hits
  hurt it but don't stop it, and shove it a fifth as far): roll away, or trade;
- lunges only to `strike_distance` (1.1 m), never into Aspect;
- after the claw, **Rest** (`recover_time` 0.8 s): open, no guard - the punish window.
- Aspect's Recoil is `ricochet_lock` (0.4 s) and a roll gets out of it from
  `recoil_roll_from` (0.2 s).
Check: `tests/combat/fight_rec.gd` (SMART=1 reads the tell and rolls: no damage; the
masher trades hits).
