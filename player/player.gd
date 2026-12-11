extends Actor
## Third-person player (capsule placeholder). Left stick / WASD / arrows move (hold Shift
## to walk), right stick / mouse orbit the camera, Space jump, left mouse / J attack, right
## mouse / K guard, hold Q / L1 to Z-target (enemies, NPCs, points of interest), Esc frees
## the mouse. Walking or jumping into a Climbable wall climbs it (A / E lets go).
## Movement runs through state machines (Locomotion, Action) like every Actor; this only
## turns input into `intent`. Lives under the ZoneManager autoload so it persists across
## zones.

## Body size and camera pivot; the editor's reference character reads these too.
## The player's size (Actor.size): 0.91 of the model as built (5 ft 10 in drawn, user 2026-12-04; was 0.8, 5 ft 1 in) - model, capsule, camera height,
## reaches, catch heights, speeds (x size) and jump height (x size: launch x sqrt(size)) all
## scaled; the level's pieces (ladders, ledges, push blocks) keep their sizes.
const PLAYER_SIZE := 0.91
const BODY_RADIUS := 0.35
const BODY_HEIGHT := 1.6
const CAMERA_HEIGHT := 1.4
## Z-targeting: side-shuffle and back-step speeds (m/s).
const STRAFE_SPEED := 2.4
const BACKSTEP_SPEED := 1.9
## Z-targeting control: Switch (press to latch) instead of Hold.
const Z_SWITCH_SETTING := "game/controls/z_target_switch"
const WALK_SPEED := 1.75  # (a walk at walk_full on the stick; the lightest push creeps at 45%)
const RUN_SPEED := 6.0
## Jump (OoT remake, measured at 60 fps: ~0.25 s up to ~1 m, ~0.33 s down, ~0.57 s in the air):
## strong gravity going up, less coming down.
const JUMP_VELOCITY := 8.0
const JUMP_GRAVITY := 3.25
const FALL_GRAVITY := 1.9
const MOUSE_SENSITIVITY := 0.004
## Right stick camera turn, radians per second at full tilt.
const STICK_TURN_SPEED := 3.0
## Seconds the stick's camera turn rate takes to ease in / out; the mouse's movement is worked
## off over MOUSE_EASE.
const STICK_EASE := 0.08
const MOUSE_EASE := 0.04
var _stick_rate := Vector2.ZERO
var _mouse_pending := Vector2.ZERO
const STICK_DEADZONE := 0.2
const MODEL := preload("res://characters/player_model.tscn")
const SWORD := preload("res://characters/props/salvage_hook.tscn")  # Aspect's salvage hook (tests/pixel/build_salvage_hook.gd)
## The shield (a stand-in: a round wooden buckler, its face along its +Y): on the left forearm
## while fighting (SHIELD_ARM, prop_L space), slung on the back when the sword's put away.
const SHIELD := preload("res://characters/props/practice_shield.tscn")
## (its face turned out from the back of the hand: forward, a little up, in the Guard pose -
## measured, tests/combat/roll.tscn CASE=guard; held just off the hand)
static var SHIELD_ARM := Transform3D(Basis(Quaternion(Vector3.UP, Vector3(-0.617, -0.762, -0.196).normalized())), Vector3(-0.617, -0.762, -0.196).normalized() * 0.05)
const SHIELD_BACK := Transform3D(Basis(Vector3.RIGHT, deg_to_rad(90.0)), Vector3(0.0, 0.12, 0.2))

## Z-targeting.
var lock: TargetLock
## Sword sheathed (on the hip, or the back as OoT): drawn to fight, put away a while after, always while climbing.
const SHEATHE_DELAY := 3.0
## The sheathed sword, in the chest bone's space: grip over the right shoulder, blade
## down across the back to the left hip.
const SWORD_BACK := Transform3D(Basis(Vector3.BACK, deg_to_rad(150.0)), Vector3(0.1, 0.22, 0.14))
## Where the sword is put away: on the left hip (hips bone) or across the back (chest).
static var sword_on_hip := true
## The sheathed sword on the left hip, in the hips bone's space: the guard at the hip's side,
## the grip angled up and forward, the blade hanging down and back (its flat outward).
static func sword_hip() -> Transform3D:
	var y := Vector3(-0.18, -0.5, 0.85).normalized()  # (the blade: down, back, a little out)
	var z := (Vector3.LEFT - y * y.dot(Vector3.LEFT)).normalized()  # (the flat facing out)
	var x := y.cross(z)
	var b := Basis(x, y, z)
	return Transform3D(b, Vector3(-0.2, -0.03, -0.08) - b.y * 0.07)  # (the guard at that point)
var _model: Node3D
var _sword: Node3D
var _shield: Node3D
var _sheathed := false
var _combat_left := 0.0
## Seconds dead (respawn after RESPAWN_TIME).
var _dead_time := 0.0
const RESPAWN_TIME := 2.5

var _yaw: Node3D
var _pitch: Node3D
## Item targeting (hold the item button: time slows, a dome, arrows over targets; let go to use
## the item on the one picked).
var item_targeting: ItemTargeting
## Items for item targeting, and the one equipped ("item_cycle" steps through them).
var aim_items: Array[AimItem] = [AimItem.bow(), AimItem.spring_arm(), AimItem.spring_arm(2)]  # (the double: until found in the game)
var aim_item: AimItem = aim_items[0]
## Picks the shot (free orbit, CameraZones) for the real camera.
var director: CameraDirector


func _ready() -> void:
	add_to_group(&"player")
	_ensure_input_actions()
	size = PLAYER_SIZE * Actor.char_scale()
	radius = BODY_RADIUS * size
	stride *= size
	floor_max_angle = deg_to_rad(50.0)
	floor_snap_length = 0.3 * size

	var capsule := CapsuleShape3D.new()
	capsule.radius = BODY_RADIUS * size
	capsule.height = BODY_HEIGHT * size
	var shape := CollisionShape3D.new()
	shape.shape = capsule
	shape.position.y = BODY_HEIGHT * size * 0.5
	add_child(shape)

	# Model (built with the actor tools: skeleton, mesh, animations named after the
	# states below). Faces -Z like the actor; the body pivot turns it.
	body = Node3D.new()
	body.name = "Body"
	add_child(body)
	var model := MODEL.instantiate()
	model.scale = Vector3.ONE * size
	body.add_child(model)
	_model = model
	_sword = ActorSockets.attach(model, &"prop_R", SWORD.instantiate())
	_shield = ActorSockets.attach(model, &"prop_L", SHIELD.instantiate())
	# (the blade hangs from the grip on a spring - looks only, the trigger stays true; the
	# trail follows the blade as drawn)
	_sway = SwordSway.install(_sword, self, _swinging, _strike_window) if _sword else null
	add_child(SwordTrail.new(_sway if _sway else _sword, _swing_trail, self))
	_sheathe(true)
	var skeleton := model.find_children("*", "Skeleton3D", true, false)
	if not skeleton.is_empty():
		skeleton[0].add_child(ClimbRig.new(self))  # hands and feet on what's climbed
		skeleton[0].add_child(StrikeRig.new(self))  # swings bent onto the strike point aimed at
		skeleton[0].add_child(LandDip.new(self))  # the knees give on soft landings
		aim_rig = AimRig.new(self, false)  # right-handed: sword and drawing hand right, bow in the left
		skeleton[0].add_child(aim_rig)  # aiming: side-on, bow arm out along the aim, string drawn
		hit_react = HitReact.new(self)
		skeleton[0].add_child(hit_react)  # blows bend the body the way they push
	# (Wading through grass carpets: the zone's grass simulation dents and bends them - Zone
	# _update_grass_sim; GrassWake's rings, divot and bowl are retired.)
	_build_machines()
	# Fake shadow: silhouette decals from the sun and nearest torch (no shadow maps).
	add_child(ProjectedShadow.new())  # darkness: the zone's shadow_strength

	_yaw = Node3D.new()
	_yaw.position.y = CAMERA_HEIGHT * size
	add_child(_yaw)
	_pitch = Node3D.new()
	_pitch.rotation.x = -0.35
	_yaw.add_child(_pitch)
	var arm := SpringArm3D.new()
	arm.spring_length = 5.0 * size
	arm.add_excluded_object(get_rid())
	# A sphere, not a ray: the camera stops this far off a wall or the ground, so its near
	# plane never cuts into them (looking up from low, a ray let it sit on the ground and the
	# near plane sliced the street open).
	var ball := SphereShape3D.new()
	ball.radius = 0.25
	arm.shape = ball
	_pitch.add_child(arm)
	# The orbit rig's end; the real camera (top-level) follows it or a CameraZone's shot.
	var orbit := Camera3D.new()
	orbit.fov = 60.0
	arm.add_child(orbit)
	var camera := Camera3D.new()
	camera.name = "View"
	camera.fov = 60.0  # OoT / MM vertical FOV
	camera.top_level = true
	add_child(camera)
	# The rig turns with the mouse / stick every frame and the view is placed every frame
	# (CameraDirector, from the player's interpolated position): not physics-interpolated.
	for n: Node3D in [_yaw, _pitch, arm, orbit, camera]:
		n.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	camera.make_current()
	director = CameraDirector.new(self, _yaw, _pitch, arm, orbit, camera)
	add_child(director)

	lock = TargetLock.new()
	lock.switch_mode = ProjectSettings.get_setting(Z_SWITCH_SETTING, false)
	add_child(lock)

	var grip := Grip.new()
	grip.name = "Grip"
	add_child(grip)
	var hud := CanvasLayer.new()
	hud.name = "Hud"
	add_child(hud)
	hud.add_child(GripMeter.new(grip))
	var marks := TargetMarks.new(lock)
	marks.letterboxed = func() -> bool: return director.z_targeting()
	hud.add_child(marks)
	hud.add_child(AimReticle.new(self))
	item_targeting = ItemTargeting.new(self)
	add_child(item_targeting)
	hud.add_child(item_targeting.marks())
	RenderScale.video_hud(hud)
	# The map (ZoneMap): its own layer, drawn sharp over the picture (not routed through the video).
	var map_hud := CanvasLayer.new()
	map_hud.name = "MapHud"
	map_hud.layer = 5
	add_child(map_hud)
	map_hud.add_child(Minimap.new())
	map_hud.add_child(MapScreen.new())
	var hearts := HealthHud.new()
	hearts.actor = self
	map_hud.add_child(hearts)
	damaged.connect(_on_hurt)

	_outline.call_deferred()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	footsteps = true
	fall_damage_height = 8.0 * size  # about three storeys
	super._ready()


## Locomotion (idle / walk / run / jump / fall / land) and Action (ready / attacks).
## Placeholder timings until there are animations; give a state an `animation` and its
## length comes from the clip instead.
func _build_machines() -> void:
	var loco := StateMachine.new()
	loco.name = "Locomotion"
	var idle := LocoGround.new()
	idle.name = "Idle"
	idle.idle_state = &""
	idle.move_state = &"Walk"
	idle.speed = 0.0
	# Walk and run: one gait on the stick (a controller's) - a slow walk at a light push, faster
	# and blending into the run as it's pushed further (LocoGround analog gait), both on the Run
	# clip (MotionPose builds the walk over it: Actor.gait). Walk holds the walk end (guarding,
	# aiming: at most a brisk walk), Run the run end; they hand over seamlessly.
	var walk := LocoGround.new()
	walk.name = "Walk"
	walk.faster = &"Run"
	walk.speed = WALK_SPEED * size
	walk.sync_phase = true
	var run := LocoGround.new()
	run.name = "Run"
	run.slower = &"Walk"
	run.speed = RUN_SPEED * size
	run.sync_phase = true
	for st: LocoGround in [walk, run]:
		st.animation = &"Run"
		st.walk_speed = WALK_SPEED * size
		st.run_speed = RUN_SPEED * size
	walk.faster_above = 0.6
	run.slower_below = 0.55
	# Z-targeting (OoT remake / N64: references/anims/strafe): standing, the battle-ready
	# stance (shield up, sword low); moving round the target, a side-shuffle; backing off,
	# back-steps; forward, the usual walk / run at it.
	var stance := LocoGround.new()
	stance.name = "BattleIdle"
	stance.speed = 0.0
	var strafes: Array[LocoGround] = [stance]
	for spec in [["StrafeL", STRAFE_SPEED], ["StrafeR", STRAFE_SPEED], ["StrafeB", BACKSTEP_SPEED]]:
		var st := LocoGround.new()
		st.name = spec[0]
		st.speed = spec[1] * size
		strafes.append(st)
	for st in strafes:
		st.z_only = true
	for st: LocoGround in [idle, walk, run] + strafes:
		st.z_stance = &"BattleIdle"
		st.z_left = &"StrafeL"
		st.z_right = &"StrafeR"
		st.z_back = &"StrafeB"
		st.z_forward = &"Walk"
	var jump := LocoAir.new()
	jump.name = "Jump"
	jump.launch_velocity = JUMP_VELOCITY * sqrt(size)  # (height x size)
	jump.gravity_scale = JUMP_GRAVITY
	jump.tags = PackedStringArray(["airborne"])
	var fall := LocoAir.new()
	fall.name = "Fall"
	fall.tags = PackedStringArray(["airborne"])
	fall.gravity_scale = FALL_GRAVITY
	for air in [jump, fall]:
		# Only falls that hurt land hard (Land: a stop); others run straight on.
		air.idle_state = &"Idle"
		air.walk_state = &"Walk"
		air.run_state = &"Run"
	var land := ActorState.new()
	land.name = "Land"
	land.length = 0.15
	land.exit_mode = ActorState.Exit.FINISH
	land.next_state = &"Idle"
	land.speed = 0.0
	# Climbing: walking or jumping into a Climbable wall grabs it; in the air also ledges
	# and Climbable ceilings. All of it uses grip (see Grip).
	var climb := LocoClimb.new()
	climb.name = "Climb"
	climb.grip_still = 0.4
	climb.grip_moving = 0.4
	var hang := LocoHang.new()
	hang.name = "Hang"
	hang.catch_low *= size  # (ledges caught between these heights above the feet)
	hang.catch_high *= size
	hang.grip_still = 0.6
	hang.grip_moving = 0.35
	var ceiling := LocoCeiling.new()
	ceiling.name = "Ceiling"
	ceiling.grip_still = 0.7
	ceiling.grip_moving = 0.5
	var leap := LocoLeap.new()
	leap.name = "Leap"
	# (body-relative: how far a leap reaches, and its free jump's speeds - x sqrt(size) for
	# arcs x size under the same gravity)
	leap.reach *= size
	leap.min_reach *= size
	leap.free_speed *= sqrt(size)
	leap.back_out *= sqrt(size)
	leap.back_up *= sqrt(size)
	leap.grip_still = 0.5
	var pull_up := LocoPullUp.new()
	pull_up.name = "ClimbUp"
	pull_up.exit_mode = ActorState.Exit.FINISH
	pull_up.next_state = &"Idle"
	# Ladders: hand over hand on the rungs, free of grip.
	var ladder := LocoLadder.new()
	ladder.name = "Ladder"
	# The spring arm (a hookshot: ItemTargeting starts it at a picked hook point).
	var spring_arm := LocoSpringArm.new()
	spring_arm.name = "SpringArm"
	spring_arm.animation = &"Idle"
	spring_arm.restrict = {&"Action": PackedStringArray(["Ready"])}
	spring_arm.tags = PackedStringArray(["spring_arm"])
	var climbing: Array[ClimbState] = [climb, hang, ceiling, leap, pull_up, ladder]
	# Push blocks (OoT): hold Grab facing one, the stick pushes / pulls it a step at a time.
	var push := LocoPush.new()
	push.name = "Push"
	push.animation = &"Idle"
	push.restrict = {&"Action": PackedStringArray(["Ready"])}
	# Capstans: hold Grab beside a spoke, the stick pushes it round (or pulls it back).
	var capstan := LocoCapstan.new()
	capstan.name = "Capstan"
	capstan.animation = &"Idle"
	capstan.restrict = {&"Action": PackedStringArray(["Ready"])}
	# Limbs come from the ClimbRig; the body holds a neutral pose under them.
	for s in [climb, hang, ceiling, leap, ladder]:
		s.animation = &"Idle"
	for s in climbing:
		s.tags = PackedStringArray(["climbing"])
		s.restrict = {&"Action": PackedStringArray(["Ready"])}
	for s in [idle, walk, run, jump, fall] + strafes:
		s.climb_state = &"Climb"
	for s in [idle, walk, run] + strafes:
		s.push_state = &"Push"
		s.capstan_state = &"Capstan"
	# The dodge roll (the Roll button - there's no jump button: running off a ledge jumps,
	# LocoGround.ledge_jump_state). Roll takes the Action machine down to Ready.
	var roll_st := LocoRoll.new()
	roll_st.name = "Roll"
	roll_st.restrict = {&"Action": PackedStringArray(["Ready"])}
	for s in [idle, walk, run] + strafes:
		s.roll_state = &"Roll"
		s.ledge_jump_state = &"Jump"
	# Walking into a low ledge climbs it, OoT style (LocoGround._try_ledge_climb): a hop, a
	# climb up, or a jump up to hang.
	for s in [idle, walk, run]:
		s.ledge_climb_state = &"ClimbUp"
		s.ledge_hop_state = &"Jump"
	for s in [idle, walk, run, jump, fall, land, roll_st] + strafes:
		loco.add_child(s)
	for s in climbing:
		loco.add_child(s)
	loco.add_child(push)
	loco.add_child(capstan)
	loco.add_child(spring_arm)
	add_machine(loco)

	var action := StateMachine.new()
	action.name = "Action"
	# Sword attacks picked like MM's (references/combat/mm_sword_attacks_decomp.md): from the
	# stick at the press. Free: neutral / left / back the horizontal cut (right to left,
	# SlashH), right the other way (SlashH2), forward a vertical chop stepping in. Z-targeting:
	# neutral the vertical chop, forward a stab stepping in, sides as free. Air / jump while
	# locked: the jump slash. Pressing into the same cut again repeats it; the third in a row
	# is its finisher ("<name>Fin", once measured). SlashD (the OoT remake's diagonal) isn't
	# picked.
	var attacks: Dictionary[StringName, StringName] = {&"neutral": &"SlashH", &"forward": &"SlashV", &"left": &"SlashH",
		&"back": &"SlashH", &"right": &"SlashH2", &"lock": &"SlashV", &"lock_forward": &"Stab", &"lock_left": &"SlashH",
		&"lock_back": &"SlashH", &"lock_right": &"SlashH2", &"air": &"JumpSlash"}
	var ready_state := ActionState.new()
	ready_state.name = "Ready"
	ready_state.inputs = {&"attack": ActionState.PICK, &"jump_attack": &"JumpSlash", &"parry": &"Parry"}
	ready_state.attacks = attacks
	ready_state.holds = {&"guard": &"Guard", &"aim": &"Aim"}
	var swings: Array[AttackState] = [_attack("SlashH", 1, 2.0), _attack("SlashH2", 1, 2.0), _attack("SlashD", 1, 1.5),
		_attack("SlashV", 2, 0.0), _attack("Stab", 1, 0.0), _attack("JumpSlash", 2, 1.5)]
	swings[0].slash_axis = Vector3.RIGHT
	swings[1].slash_axis = Vector3.RIGHT
	swings[2].slash_axis = Vector3(1, 1, 0).normalized()
	swings[4].slash_axis = Vector3.BACK  # (the attacker's forward)
	# Finishers (the third press of a cut in a row): a bigger swing, the blade's reach 1.5x at
	# first (MM). Only the vertical one is measured so far.
	var fin_v := _attack("SlashVFin", 2, 3.0)
	fin_v.trigger_boost = 1.5
	fin_v.ends_string = true  # (CombatTuning.string_rest after it)
	swings.append(fin_v)
	# Strings (TUNIC): forehand, backhand, then the heavy chop - each press answers the last.
	var chains: Dictionary[StringName, PackedStringArray] = {
		&"SlashH": PackedStringArray(["SlashH", "SlashH2", "SlashVFin"]),
		&"SlashH2": PackedStringArray(["SlashH2", "SlashH", "SlashVFin"]),
		&"SlashV": PackedStringArray(["SlashV", "SlashH2", "SlashVFin"]),
	}
	swings[1].twist = -1.0  # (SlashH2: the backhand)
	swings[3].twist = 0.0   # (the chop: the back bends into it)
	swings[4].twist = 0.0
	fin_v.twist = 0.0
	for a in swings:
		a.attacks = attacks
		a.inputs = {&"attack": ActionState.PICK}
		a.chains = chains
	ready_state.chains = chains
	for s in [ready_state] + swings:
		s.turn_to_stick = true
	# Jump slash (OoT): the leap holds the sword up for as long as it's airborne; the chop
	# and landing (JumpSlashLand, the hit) start as the ground comes up, whatever the height.
	var jump_slash: AttackState = swings[5]
	jump_slash.launch = Vector2(4.4, 5.8)  # a leap at the target (~0.6 s on flat ground)
	jump_slash.land_state = &"JumpSlashLand"
	jump_slash.exit_mode = ActorState.Exit.FINISH
	jump_slash.next_state = &""  # (leaves only by landing, or a hit reaction)
	jump_slash.windows = {}
	jump_slash.blocked_by_tags = PackedStringArray()  # also from the air
	jump_slash.restrict = {&"Locomotion": PackedStringArray(["Fall", "Land"])}  # (not Idle: its speed 0 would stop the leap)
	jump_slash.inputs = {}
	jump_slash.priority = 1  # takes over from the jump it may start in
	var jump_land := _attack("JumpSlashLand", 2, 1.5)
	jump_land.reach = 1.8 * size
	jump_land.arc = 90.0
	jump_land.blocked_by_tags = PackedStringArray()
	jump_land.restrict = {&"Locomotion": PackedStringArray(["Fall", "Land"])}
	jump_land.inputs = {}
	jump_land.priority = 1
	swings.append(jump_land)
	# Shield: walk slowly behind it, slash out of it.
	var guard := GuardState.new()
	guard.name = "Guard"
	guard.restrict = {&"Locomotion": PackedStringArray(["Idle", "Walk", "BattleIdle", "StrafeL", "StrafeR", "StrafeB"])}  # (strafing behind the shield)
	guard.move_scale = 0.6
	guard.inputs = {&"attack": ActionState.PICK}
	guard.attacks = attacks
	guard.chains = chains
	guard.turn_to_stick = true
	guard.tags = PackedStringArray(["guarding"])
	guard.blocked_by_tags = PackedStringArray(["airborne"])
	action.add_child(ready_state)
	for a in swings:
		action.add_child(a)
	action.add_child(guard)
	# Parry: a fresh Guard press swipes the shield (ParryState); held on, the block above.
	var parry := ParryState.new()
	parry.name = "Parry"
	parry.restrict = guard.restrict
	parry.move_scale = 0.4
	parry.inputs = {&"attack": ActionState.PICK}
	parry.attacks = attacks
	parry.chains = chains
	parry.blocked_by_tags = PackedStringArray(["airborne"])
	action.add_child(parry)
	# Bow (TOTK aiming: references/aiming/totk_aim_reference.md): hold Aim, Attack shoots.
	action.add_child(AimState.new())
	Actor.add_reaction_states(action, &"Ready")
	# (bounced off a guard or armour: locked CombatTuning.ricochet_lock, shorter than an
	# enemy's tell, so its counter can be rolled away from)
	(action.get_node(^"Recoil") as ActorState).length = CombatTuning.shared().ricochet_lock
	# (side rolled / backflipped into a wall: LocoRoll)
	var dizzy := DizzyState.new()
	dizzy.name = "Dizzy"
	dizzy.next_state = &"Ready"
	action.add_child(dizzy)
	add_machine(action)


## A sword swing (timings and windows come from its animation, these are fallbacks):
## roots the player, hits during "active", chains from "cancel", leaves an "opening".
func _attack(state_name: String, damage: int, knockback: float, lunge := 0.0) -> AttackState:
	var a := AttackState.new()
	a.name = state_name
	a.length = 0.6
	a.exit_mode = ActorState.Exit.WINDOW
	a.next_state = &"Ready"
	a.windows = {&"active": Vector2(0.3, 0.5), &"cancel": Vector2(0.6, 1.0), &"opening": Vector2(0.75, 1.0)}
	a.restrict = {&"Locomotion": PackedStringArray(["Idle"])}
	a.can_turn = false
	a.damage = damage
	a.knockback = 4.0 + knockback
	a.lunge = lunge * size
	a.reach *= size
	a.player_tuned = true
	a.tags = PackedStringArray(["attacking"])
	a.blocked_by_tags = PackedStringArray(["airborne"])
	return a


var _sway: SwordSway


func _swinging() -> bool:
	return state_of(ACTION) is AttackState


func _strike_window() -> bool:
	var a := state_of(ACTION) as AttackState
	return a != null and a.windows.has(&"active") and a.in_window(&"active")


## The sword's BladeTrigger (made for a sword scene that has none: the top of the blade).
var _trigger: BladeTrigger


func _sword_trigger() -> BladeTrigger:
	if _trigger == null and _sword:
		_trigger = BladeTrigger.of(_sword)
		if _trigger == null:
			_trigger = BladeTrigger.new()
			_trigger.name = "Trigger"
			_trigger.position = Vector3(0, 0.48, 0)
			_sword.add_child(_trigger)
	return _trigger


func blade() -> Array:
	if _sword == null or _sheathed:
		return []
	var a := state_of(ACTION) as AttackState
	var seg := _sword_trigger().segment(a.trigger_scale() if a else 1.0)
	# (the hit sweep runs CombatTuning.blade_extend past the drawn tip: TUNIC's cuts connect a
	# little before the blade visibly touches)
	var ext := CombatTuning.shared().blade_extend * size
	if ext > 0.0:
		var along: Vector3 = (seg[1] as Vector3) - (seg[0] as Vector3)
		if along.length() > 0.001:
			seg[1] = (seg[1] as Vector3) + along.normalized() * ext
	return seg


func blade_power() -> int:
	return _sword_trigger().power if _sword else 1


func blade_trigger_local() -> Vector3:
	return _sword.transform * _sword_trigger().position if _sword else super.blade_trigger_local()


## The sword leaves a smear from just before a swing's active window to just after it.
func _swing_trail() -> bool:
	var a := state_of(ACTION) as AttackState
	if a == null or not Combat.juice.trail or not a.windows.has(&"active"):
		return false
	var w: Vector2 = a.windows[&"active"]
	var p := a.progress()
	if SwordTrail.style == SwordTrail.Style.OOT:
		# (OoT: from the swing's first frame to the end of its hit window, then fades out)
		return p >= 0.0 and p <= w.y
	return p >= w.x - 0.08 and p <= w.y  # (not into the follow-through: the blade's on its way down)


## Draws the sword while fighting (attacking, guarding, locked onto an enemy), sheathes it a moment
## after, and whenever climbing.
func _update_sword(delta: float) -> void:
	if has_tag(&"attacking") or has_tag(&"guarding") or lock.hostile():
		_combat_left = SHEATHE_DELAY
	else:
		_combat_left = maxf(_combat_left - delta, 0.0)
	_sheathe(_combat_left <= 0.0 or has_tag(&"climbing"))


func _sheathe(on_back: bool) -> void:
	if _sword == null or (on_back == _sheathed and _sword.is_inside_tree()):
		return
	_sheathed = on_back
	if on_back:
		if sword_on_hip:
			ActorSockets.move(_model, _sword, &"hips", sword_hip())
		else:
			ActorSockets.move(_model, _sword, &"chest", SWORD_BACK)
	else:
		ActorSockets.move(_model, _sword, &"prop_R")
	if _shield:
		if on_back:
			ActorSockets.move(_model, _shield, &"chest", SHIELD_BACK)
		else:
			ActorSockets.move(_model, _shield, &"prop_L", SHIELD_ARM)


## Where the shield is (the parry's ring bursts from it).
func shield_point() -> Vector3:
	if _shield and _shield.is_inside_tree():
		return _shield.global_position
	return global_position + Vector3.UP * 1.1 * size + facing * 0.4


## The shield glowing through a parry's freeze, fading after.
func parry_glow(hold: float) -> void:
	if _shield == null:
		return
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.75, 1.0, 0.9, 0.95)
	for g in _shield.find_children("*", "MeshInstance3D", true, false):
		(g as MeshInstance3D).material_overlay = m
	var tw := create_tween()
	tw.tween_interval(hold)
	tw.tween_property(m, ^"albedo_color:a", 0.0, 0.15)
	tw.tween_callback(func():
		if _shield:
			for g in _shield.find_children("*", "MeshInstance3D", true, false):
				(g as MeshInstance3D).material_overlay = null)


## Enables/disables player control (doors and cutscenes move the player themselves).
func set_controlled(enabled: bool) -> void:
	velocity = Vector3.ZERO
	process_mode = Node.PROCESS_MODE_INHERIT if enabled else Node.PROCESS_MODE_DISABLED


## Turns the camera/heading to look along a world direction.
func face(direction: Vector3) -> void:
	_yaw.rotation.y = atan2(-direction.x, -direction.z)


## Default bindings when the project's input map doesn't define them.
static func _ensure_input_actions() -> void:
	_add_action(&"interact", [KEY_E], [JOY_BUTTON_A])
	# Roll (no jump button): on the ground a dodge roll; climbing, hanging, on a ladder it's the
	# context button those states read as "jump" (leap, pull up, let go).
	_add_action(&"roll", [KEY_SPACE], [JOY_BUTTON_Y])
	_add_action(&"attack", [KEY_J], [JOY_BUTTON_X], [MOUSE_BUTTON_LEFT])
	_add_action(&"guard", [KEY_K], [JOY_BUTTON_RIGHT_SHOULDER], [MOUSE_BUTTON_RIGHT])
	_add_action(&"target", [KEY_Q], [JOY_BUTTON_LEFT_SHOULDER])  # (not Shift: it clashes with screenshot keys)
	_add_action(&"walk", [[KEY_ALT, KEY_LOCATION_LEFT]], [])
	# Aim the bow (hold; Attack shoots): F, the mouse's back button, the right trigger (TOTK's ZR).
	if not InputMap.has_action(&"aim"):
		_add_action(&"aim", [KEY_F], [], [MOUSE_BUTTON_XBUTTON1])
		var trig := InputEventJoypadMotion.new()
		trig.axis = JOY_AXIS_TRIGGER_RIGHT
		trig.axis_value = 1.0
		InputMap.action_add_event(&"aim", trig)
	# Item targeting (ItemTargeting): hold to slow time and pick a target for the item, let go
	# to use it - R, the left trigger.
	if not InputMap.has_action(&"item_target"):
		_add_action(&"item_target", [KEY_R], [])
		var lt := InputEventJoypadMotion.new()
		lt.axis = JOY_AXIS_TRIGGER_LEFT
		lt.axis_value = 1.0
		InputMap.action_add_event(&"item_target", lt)
	# Pixel-art camera: a snap step round the player - clockwise / counter-clockwise as seen
	# from above (C / Z, the d-pad's right / left).
	# The item for item targeting: the next one (Tab, the pad's Back / Select button).
	_add_action(&"item_cycle", [KEY_TAB], [JOY_BUTTON_BACK])
	# The map screen (MapScreen): M, Start.
	_add_action(&"map", [KEY_M], [JOY_BUTTON_START])
	_add_action(&"camera_rotate_cw", [KEY_C], [JOY_BUTTON_DPAD_RIGHT])
	_add_action(&"camera_rotate_ccw", [KEY_Z], [JOY_BUTTON_DPAD_LEFT])
	# Left stick moves (with WASD / arrows), right stick turns the camera.
	_add_axis_action(&"move_left", [KEY_A, KEY_LEFT], JOY_AXIS_LEFT_X, -1.0)
	_add_axis_action(&"move_right", [KEY_D, KEY_RIGHT], JOY_AXIS_LEFT_X, 1.0)
	_add_axis_action(&"move_forward", [KEY_W, KEY_UP], JOY_AXIS_LEFT_Y, -1.0)
	_add_axis_action(&"move_back", [KEY_S, KEY_DOWN], JOY_AXIS_LEFT_Y, 1.0)
	_add_axis_action(&"camera_left", [], JOY_AXIS_RIGHT_X, -1.0)
	_add_axis_action(&"camera_right", [], JOY_AXIS_RIGHT_X, 1.0)
	_add_axis_action(&"camera_up", [], JOY_AXIS_RIGHT_Y, -1.0)
	_add_axis_action(&"camera_down", [], JOY_AXIS_RIGHT_Y, 1.0)


static func _add_axis_action(action: StringName, keys: Array, axis: JoyAxis, sign: float) -> void:
	if InputMap.has_action(action):
		return
	InputMap.add_action(action, STICK_DEADZONE)
	for k in keys:
		var e := InputEventKey.new()
		e.physical_keycode = k
		InputMap.action_add_event(action, e)
	var j := InputEventJoypadMotion.new()
	j.axis = axis
	j.axis_value = sign
	InputMap.action_add_event(action, j)


## `keys`: physical key codes, or [key, KEY_LOCATION_LEFT / RIGHT] for one side's key only.
static func _add_action(action: StringName, keys: Array, pads: Array, mouse := []) -> void:
	if InputMap.has_action(action):
		return
	InputMap.add_action(action)
	for k in keys:
		var e := InputEventKey.new()
		if k is Array:
			e.physical_keycode = k[0]
			e.location = k[1]
		else:
			e.physical_keycode = k
		InputMap.action_add_event(action, e)
	for b in pads:
		var e := InputEventJoypadButton.new()
		e.button_index = b
		InputMap.action_add_event(action, e)
	for b in mouse:
		var e := InputEventMouseButton.new()
		e.button_index = b
		InputMap.action_add_event(action, e)


## Where the aiming reticle looks from (AimState): the aim camera's place (not mid-blend).
func aim_view() -> Transform3D:
	return director.aim_xf()


## Moves the player to a spawn transform, facing its -Z.
func teleport(xf: Transform3D) -> void:
	global_position = xf.origin
	reset_physics_interpolation()
	velocity = Vector3.ZERO
	set_safe_position(xf.origin)
	_yaw.rotation.y = xf.basis.get_euler().y


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		# (collected, then turned in smoothly every frame: _turn_camera)
		_mouse_pending += event.relative * MOUSE_SENSITIVITY
	elif event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		get_viewport().set_input_as_handled()  # the click that grabs the mouse isn't an attack


## Input -> intent: camera-relative move (Left Alt = walk strength), button presses.
## Grass parts round the player (n64_bender0: position, radius).
## The blade through a swing's blow: drawn as light (n64_fx_glow, pale steel) so the cut reads
## - a grey pixel-wide sword didn't, at the game's distance.
const BLADE_GLINT_COLOR := Color(0.88, 0.97, 1.0)
static var _glint: ShaderMaterial
var _glinting := false

func _blade_glint() -> void:
	if _sword == null:
		return
	var on := _strike_window() and not _sheathed
	if on == _glinting:
		return
	_glinting = on
	if _glint == null:
		_glint = ShaderMaterial.new()
		_glint.shader = preload("res://addons/n64_runtime/shaders/n64_fx_glow.gdshader")
		_glint.set_shader_parameter(&"tint", BLADE_GLINT_COLOR)
	for n in [&"Blade", &"Tip"]:
		var m := _sword.get_node_or_null(NodePath(n)) as MeshInstance3D
		if m:
			m.material_override = _glint if on else null


func _process(delta: float) -> void:
	_blade_glint()
	if Input.is_action_just_pressed(&"item_cycle") and not (item_targeting and item_targeting.active):
		aim_item = aim_items[(aim_items.find(aim_item) + 1) % aim_items.size()]
		print("Item: ", aim_item.display_name)
	super(delta)
	if not scripted and not is_dead():
		_turn_camera(delta)
	var p := get_global_transform_interpolated().origin
	RenderingServer.global_shader_parameter_set(&"n64_bender0", Vector4(p.x, p.y, p.z, 0.9))
	WorldVines.bender = Vector4(p.x, p.y, p.z, 0.4)  # (hanging vines part round the body)


## Bounced off a guard: a roll (pressed then or just before) gets out of the recoil once
## CombatTuning.recoil_roll_from has passed.
func _recoil_roll() -> void:
	var act := state_of(ACTION)
	if act and act.name == &"Recoil" and act.time >= CombatTuning.shared().recoil_roll_from and intent.pressed(&"roll"):
		machine(ACTION).request(&"Ready", true)


## Hit: CombatTuning.hurt_iframes of no more hits, the model blinking.
var _hurt_inv := 0.0

func _on_hurt(amount: int, _by: Actor) -> void:
	if amount > 0 and not is_dead():
		_hurt_inv = CombatTuning.shared().hurt_iframes


func _hurt_blink(delta: float) -> void:
	if _hurt_inv <= 0.0:
		return
	_hurt_inv = maxf(_hurt_inv - delta, 0.0)
	if _hurt_inv > 0.0:
		set_meta(&"hurt_invulnerable", true)
		_model.visible = int(_hurt_inv * 15.0) % 2 == 0 or is_dead()
	else:
		remove_meta(&"hurt_invulnerable")
		_model.visible = true


func drive(delta: float) -> void:
	_recoil_roll()
	_hurt_blink(delta)
	if scripted:
		return  # a cutscene sets intent
	if is_dead():
		_dead_time += delta
		intent.clear()
		if _dead_time > RESPAWN_TIME:
			_dead_time = 0.0
			lock.release()
			heal_full()
			ZoneManager.respawn_player()
		return
	_update_sword(delta)
	# Left stick (analog strength) or WASD / arrow keys.
	var input := N64Stick.read(&"move_left", &"move_right", &"move_forward", &"move_back", STICK_DEADZONE)
	var basis := director.input_basis(input != Vector2.ZERO)
	var dir := basis * Vector3(input.x, 0.0, input.y)
	dir.y = 0.0
	dir = dir.normalized() * minf(input.length(), 1.0)
	if Input.is_action_pressed(&"walk"):
		dir *= 0.5
	if item_targeting and item_targeting.active:
		# (picking a target: the stick moves the selection, the player stands; no other buttons)
		intent.move = Vector3.ZERO
		intent.stick = Vector2.ZERO
		intent.hold(&"guard", false)
		intent.hold(&"aim", false)
		intent.hold(&"grab", false)
		return
	intent.move = dir
	intent.stick = Vector2(input.x, -input.y).limit_length(1.0)
	intent.view_right = Vector3(basis.x.x, 0.0, basis.x.z).normalized()
	_update_lock(delta, dir)
	# Climbing, the hands are busy: no attacks or shield (they'd queue up and go off the
	# moment the climb ends).
	var climbing := has_tag(&"climbing")
	var loco_now := machine(&"Locomotion").current if machine(&"Locomotion") else null
	if Input.is_action_just_pressed(&"roll"):
		# On the ground: the dodge roll. Elsewhere (climbing, hanging, ladders, the spring arm):
		# the states' context button.
		intent.press(&"roll" if (loco_now is LocoGround or loco_now is LocoRoll) and not climbing else &"jump")
	if Input.is_action_just_pressed(&"attack") and not climbing:
		if loco_now is LocoRoll and (loco_now as LocoRoll).tumbling():
			(loco_now as LocoRoll).buffer_attack()  # (swung as the get-up starts)
		else:
			intent.press(&"attack")
	intent.hold(&"guard", Input.is_action_pressed(&"guard") and not climbing and not loco_now is LocoRoll)
	if Input.is_action_just_pressed(&"guard") and not climbing and not loco_now is LocoRoll:
		intent.press(&"parry")  # (the parry swipe; held on, it becomes the block)
	intent.hold(&"aim", Input.is_action_pressed(&"aim") and not climbing)
	intent.hold(&"grab", Input.is_action_pressed(&"interact") and not climbing)

	if global_position.y < -20.0:
		ZoneManager.respawn_player()


## Right stick and mouse orbit the camera, every rendered frame (not on the physics tick:
## 60 Hz steps beat against the frames and the pan juddered). The stick's turn rate eases in
## and out (STICK_EASE); the mouse's movement is worked off over MOUSE_EASE, so uneven mouse
## events don't show as jerks.
func _turn_camera(delta: float) -> void:
	var look := N64Stick.read(&"camera_left", &"camera_right", &"camera_up", &"camera_down", STICK_DEADZONE)
	_stick_rate = _stick_rate.lerp(look * Vector2(STICK_TURN_SPEED, STICK_TURN_SPEED * 0.6), 1.0 - exp(-delta / STICK_EASE))
	if look == Vector2.ZERO and _stick_rate.length() < 0.001:
		_stick_rate = Vector2.ZERO
	var take := _mouse_pending * (1.0 - exp(-delta / MOUSE_EASE))
	_mouse_pending -= take
	var turn := _stick_rate * delta + take
	if turn == Vector2.ZERO:
		return
	if not _z_camera() and director.allows_turn():  # Z-targeting, the camera frames the target / holds behind
		_yaw.rotation.y -= turn.x
	if director.allows_pitch():
		var lim := director.pitch_limits()
		_pitch.rotation.x = clampf(_pitch.rotation.x - turn.y, lim.x, lim.y)


## Z-targeting (TargetLock: MM's rules, Hold or Switch mode). Locked on, the player faces
## the target (left / right circle it); in Parallel (Z with nothing to lock) the facing
## holds. The CameraDirector frames it. No targeting while climbing.
func _update_lock(delta: float, move: Vector3) -> void:
	if has_tag(&"aiming"):
		# Aiming: no lock (AimState holds the facing along the aim).
		if lock.active() or lock.parallel:
			lock.release()
		face_target = null
		return
	# Stick held back (most of the way, within 45° of straight back): no next target.
	var back := move.length() > 0.9 and move.normalized().dot(-facing) > cos(deg_to_rad(45.0))
	lock.update(delta, Input.is_action_just_pressed(&"target"), Input.is_action_pressed(&"target"), back,
		has_tag(&"climbing"))
	face_target = lock.target
	face_dir = lock.parallel_facing if lock.parallel else Vector3.ZERO
	# (The camera's Z framing is the CameraDirector's.)


## The camera is Z-targeting (locked, Parallel or a lock just lost with Z held): the stick
## and mouse don't turn it.
func _z_camera() -> bool:
	return lock.target != null or lock.parallel or lock.forced


## Readability: the player's silhouette edge darkened a little by the video output's object
## outline (one rendered pixel inside the silhouette, multiplied - not a drawn line), so a
## pale tunic still separates from pale paving at midday. PLAYER_OUTLINE 0 turns it off.
const PLAYER_OUTLINE := 0.6


func _outline() -> void:
	var e := RenderScale.video_out()
	if e == null or PLAYER_OUTLINE <= 0.0:
		return
	e.set(&"outline_code", 64 + object_id)
	e.set(&"outline_color", Color(0.45, 0.45, 0.55))
	e.set(&"outline_flat", 0.0)
	e.set(&"outline_mix", PLAYER_OUTLINE)

