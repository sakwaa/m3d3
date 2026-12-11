@tool
class_name CombatTuning
extends Resource
## Aspect's combat numbers (references/combat/combat_spec.md; starting values from the TUNIC
## study, references/combat/tunic_combat.md). Saved in combat_tuning.tres: open it in the
## inspector, change values and save; a game running from the editor reloads it within half a
## second. Times are seconds, distances metres at size 1 (scaled by Actor.size).

const PATH := "res://game/actors/combat_tuning.tres"

@export_group("Roll")
## The tumble (moving, invincible part way) and the get-up after it (slowing, can attack).
@export var roll_time := 0.4
@export var roll_getup := 0.15
## Ground covered by the tumble (about 3 body lengths in TUNIC), and the get-up's drift.
@export var roll_distance := 3.0
@export var roll_getup_distance := 0.25
## Invincible from this far into the tumble, for this long (TUNIC's window isn't measurable:
## ours).
@export var roll_iframes_from := 0.03
@export var roll_iframes := 0.25
## A roll pressed again in the get-up's last part starts the next straight away.
@export var roll_chain_from := 0.6
## Attack pressed during the tumble: held and swung as the get-up starts.
@export var roll_buffer_attack := true
## Body turns over in the tumble (1 = a full forward roll).
@export var roll_turns := 1.0

@export_group("Side roll / backflip")
## Z-targeting, Roll with the stick off the target line by more than this (deg): a side roll
## round the target (Wind Waker's); past backflip_from (stick pulled back): the backflip (OoT's).
## Else the forward roll.
@export_range(10.0, 90.0) var side_roll_from := 50.0
@export_range(90.0, 180.0) var backflip_from := 135.0
## The side roll: a sideways tumble round the target, still facing it.
@export var side_roll_time := 0.35
@export var side_roll_getup := 0.12
@export var side_roll_distance := 2.6
## The backflip: a jump back head over heels, landing facing the same way.
@export var backflip_time := 0.45
@export var backflip_land := 0.12
@export var backflip_distance := 2.4
@export var backflip_height := 0.9
## (both invincible as the roll is: roll_iframes from roll_iframes_from)
## Side rolling or backflipping into a wall: bounced off it this far (m) and dizzy this long,
## open (no guard, no attack) - timing them is a skill.
@export var wall_dizzy := true
@export var dizzy_time := 0.5
@export var dizzy_bounce := 0.35

@export_group("Getting hit")
## After a hit Aspect can't be hit again for this long (blinking), so a crowd can't chain hits.
@export var hurt_iframes := 0.8

@export_group("Sword")
## How far a swing reaches (m from Aspect's centre to the target's surface, at size 1). TUNIC
## lands hits ~1.3 body heights centre to centre, a little past where its blade is drawn;
## 1.75 matches it (was 1.4, the blade's own reach).
@export_range(0.8, 3.0, 0.05) var sword_reach := 1.75
## The blade's hit sweep runs this far past the drawn tip (m), so a cut connects as it looks
## about to - not only when the blade visibly touches.
@export_range(0.0, 1.0, 0.05) var blade_extend := 0.35
## The player's swings played this much faster than their clips (wind-up, blow and recovery
## alike). 1.7: SlashH's 0.87 s clip - wind-up 0.15 s, blow 0.1 s, the next cut chained about
## 0.26 s after the last (TUNIC's 0.17-0.27 s).
@export_range(0.5, 3.0, 0.05) var attack_speed := 1.7
## Swing timing in beats (the pixel-art way) instead of one even speed-up: through the wind-up
## fast (beat_windup x) then slowing into its peak (the last beat_apex_share of it at
## beat_apex x: the held anticipation), the strike fast (beat_strike x: ~3 frames), the
## follow-through held (beat_follow clip seconds at beat_follow_speed x: ~4-5 frames), then
## a quick settle (beat_settle x). Off: every part at attack_speed.
## (TUNIC, read off footage at 30 fps: the sword held up ~4-5 frames, ~1 frame of blur, ~4-5
## frames frozen on the hit, ~5-6 recovering - ~12 frames hit to hit. 1.4 / 0.1: a whiffed
## SlashH chains ~0.4 s after the last, a wind-up of ~4 frames you can see.)
@export var swing_beats := true
@export_range(0.5, 5.0, 0.05) var beat_windup := 1.4
@export_range(0.0, 1.0, 0.05) var beat_apex_share := 0.3
@export_range(0.3, 3.0, 0.05) var beat_apex := 1.0
@export_range(0.5, 6.0, 0.05) var beat_strike := 3.0
@export_range(0.0, 0.3, 0.01) var beat_follow := 0.1
@export_range(0.2, 2.0, 0.05) var beat_follow_speed := 0.8
@export_range(0.5, 6.0, 0.05) var beat_settle := 3.0
## Once a swing's blow is over (its "active" window), the stick ends it into movement after
## this long (s); the recovery is only played out standing still.
@export_range(0.0, 0.5, 0.01) var attack_move_after := 0.03
## Moving off out of a swing starts at this much of the run's speed (not from a standstill).
@export_range(0.0, 1.0, 0.05) var attack_move_kick := 0.6
## An attack pressed mid-swing, before the chain ("cancel") window opens, is held and chains
## the moment it opens (TUNIC). Off: such presses are dropped (MM's rule).
@export var attack_buffer := true
## The player's next cut starts no sooner than this (s) after the last one started, whatever
## its clip's chain window says (hitstops not counted). TUNIC: ~0.4 s hit to hit.
@export_range(0.0, 1.0, 0.01) var chain_after := 0.38
## ...but only pressed this close (s) before the window opens: earlier presses are dropped, so
## mashing doesn't buy a flurry at the fastest rate - each cut wants its own, timed press.
@export_range(0.0, 0.5, 0.01) var attack_buffer_lead := 0.15
## After a string's last cut (the finisher), no attack starts for this long (s) from its chain
## window opening: presses in it are dropped. A string, a breath, the next string.
@export_range(0.0, 1.0, 0.05) var string_rest := 0.3
## (clips without windows: this far through)
@export_range(0.3, 1.0, 0.01) var attack_move_cancel := 0.55

@export_group("Ledges")
## Running off a ledge at least this fraction of run speed jumps off it (OoT's auto-jump: there
## is no jump button); slower, it steps off and falls.
@export_range(0.0, 1.0) var ledge_jump_above := 0.75

## Bounced off a guard (Recoil): Roll gets out of it from this far in (s).
@export var recoil_roll_from := 0.2

@export_group("Parry")
## Guard tapped (released within parry_tap) is a parry; held, a block.
@export var parry_tap := 0.2
## The parry swipe, and the window in it (from its start) that parries.
@export var parry_swipe := 0.25
@export var parry_window := 0.15
## A parry: hitstop with the shield glowing, then the ring shoving the attacker back.
@export var parry_freeze := 0.5
@export var parry_ring := 0.2
## The parried enemy's stun (guard down, its GUARD points open).
@export var parry_stun := 2.0

@export_group("Shields")
## Hitting a raised shield from the front: the ricochet locks the attacker this long.
@export var ricochet_lock := 0.4
## An enemy attack's tell: its body flashes this long before the hit.
@export var tell_flash := 0.6

static var _shared: CombatTuning
static var _stamp := 0
static var _checked := 0


## The tuning in use. Running from the editor, re-read when the file is saved.
static func shared() -> CombatTuning:
	if _shared == null:
		_shared = load(PATH) as CombatTuning if ResourceLoader.exists(PATH) else null
		if _shared == null:
			_shared = CombatTuning.new()
		_stamp = FileAccess.get_modified_time(PATH)
	elif OS.is_debug_build() and Time.get_ticks_msec() - _checked > 500:
		_checked = Time.get_ticks_msec()
		var m := FileAccess.get_modified_time(PATH)
		if m != _stamp:
			_stamp = m
			var fresh := ResourceLoader.load(PATH, "", ResourceLoader.CACHE_MODE_IGNORE) as CombatTuning
			if fresh:
				_shared = fresh
	return _shared
