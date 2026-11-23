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
| **Roll** | Jump while moving, or the roll button | 0.40 s tumble plus 0.15 s get-up, covering about 3 body lengths. Invincible from 0.03 to 0.28 s. Can be cancelled into an attack from the get-up. | i-frames 0.25 s |

**Parry success:**
- a 0.50 s freeze with a small zoom-in and the shield glowing;
- then a 0.20 s ring burst that shoves the attacker back;
- the enemy is **stunned for 2.0 s**: guard down and every GUARD strike point OPEN. A finisher ends the stun.

**Late or failed parry:** the hit lands as if Aspect weren't blocking. A deliberate choice: the
parry is a gamble, while a held block is the safe option.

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

## Decisions needed (yours)

1. **Roll input:** its own button, or Jump while moving / locked on (as in OoT/MM)?
2. **Late parry:** a full hit (as above), or half damage as a softer rule?
3. **Stun extended by hits?** Each hit adds time up to a cap, or a fixed 2 s?
4. **Story fit:** "restoration, not defeat" — does a finished enemy die, or is it freed or mended
   (its broken seams glowing)? This changes the finisher and death effects.
5. **Heavy / charged attack:** none in Tunic. Should we have one (to crack armour), or leave armour to items?

## Next build steps

1. `CombatTuning` resource holding these numbers, live-reloaded.
2. **Combat lab zone**:
   - debug only and never findable;
   - pixel mode, same settings as the game;
   - spawn pads and a reset;
   - a **frame overlay**: Aspect's and the enemy's wind-up / active / recovery bars and the
     parry window, with each press marked early / on time / late;
   - an input log and replay for clips.
3. Parry and roll states on Aspect (a tap vs hold split on GuardState; a new RollState).
4. The shielded Wolfos (guard tracking, tell flash, thrust, stun).
