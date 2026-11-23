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

@export_group("Ledges")
## Running off a ledge at least this fraction of run speed jumps off it (OoT's auto-jump: there
## is no jump button); slower, it steps off and falls.
@export_range(0.0, 1.0) var ledge_jump_above := 0.75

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
