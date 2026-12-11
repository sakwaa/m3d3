class_name CameraDirector
extends Node
## The player's camera: which shot applies and the blend between shots. In priority order:
##  1. the CameraZone whose camera_id is painted on the floor under the player (kept while
##     jumping);
##  2. the highest-priority CameraZone box containing the player's camera pivot;
##  3. the free orbit (the player's yaw / pitch / spring arm rig).
## FOLLOW zones steer the orbit rig (distance, pitch); the others place the view directly.
## The real camera (`view`) is top-level and follows the chosen shot.
##
## Z-targeting (the player's TargetLock, outside fixed zones) takes over the view, after MM
## (references/targeting/mm_z_camera_decomp.md): a hostile lock frames player and enemy
## (Battle1), a friendly lock the player and whoever they face (KeepOn1), Z with nothing
## swings behind the player's facing and holds (Parallel1). Letting go hands back to the
## orbit from wherever the view is.
##
## Physics interpolation: the player and targets move on 60 Hz ticks and are drawn blended
## between them; the view is placed every frame from their interpolated positions (`_lag`:
## how far the drawn player is from its tick position), or it would step at 60 Hz while the
## player glides (judder on 144 Hz screens).
##
## Movement after a camera cut: while the stick stays held, input keeps the direction it
## had before the cut (so the player doesn't suddenly turn); releasing it re-maps to the
## new view, like OoT.

## Free orbit distance multiplier while the player climbs.
const CLIMB_PULL_BACK := 1.4

enum Z { NONE, BATTLE, FOLLOW, PARALLEL }
## MM metres per unit, frames per second.
const U := 0.04
const FPS := 20.0
## Per mode (MM camera data, in its units): look-at height over the feet, distance near /
## far, off-axis limit near / far (degrees: the target may sit this far off the line behind
## the player), eye pitch near / far and its clamp, FOV near / far.
const Z_DATA := {
	Z.BATTLE: {at = 29.4, near = 150.0, far = 250.0, off_near = 65.0, off_far = 15.0, pitch_near = -5.0, pitch_far = 20.0,
		fov_near = 55.0, fov_far = 52.0, clamp = 60.0},
	Z.FOLLOW: {at = 29.4, near = 180.0, far = 200.0, off_near = 42.0, off_far = 22.0, pitch_near = -5.0, pitch_far = 10.0,
		fov_near = 45.0, fov_far = 45.0, clamp = 70.0},
}
## Aiming (AimState; TOTK, references/aiming/totk_aim_reference.md): the eye this far back
## from the head, up and to the bow-hand side (m, in the aim's frame: for TOTK's left-handed
## Link, him lower-left and the reticle over his right shoulder; mirrored for a right-handed
## archer), the camera near the arrow's line; and the blend in / out.
## (TOTK ~2.5 m at its ~50° FOV; the same framing at our 60° is ~2.1 m.)
const AIM_HEAD := 1.45
const AIM_BACK := 2.1
const AIM_RIGHT := 0.25
const AIM_UP := 0.28
const AIM_IN := 0.2
const AIM_OUT := 0.15
## Seconds: blending into a lock (7 frames), Parallel's swing behind (6 frames).
const Z_ENTRY := 0.35
const Z_SWING := 0.3

var player: Actor
var yaw: Node3D
var pitch: Node3D
var arm: SpringArm3D
var orbit: Camera3D
var view: Camera3D
## The zone in charge (null = free orbit).
var active: CameraZone
## A cutscene places the view itself meanwhile (resume() blends back afterwards).
var override := false

var _floor_id := 0
var _from := Transform3D()
var _blend := 1.0
var _blend_time := 0.5
var _base_length := 5.0
var _base_pitch := 0.0
var _base_fov := 60.0
var _held_basis: Variant = null
var _z := Z.NONE
var _z_target: Targetable
var _z_yaw := 0.0  # direction from the look-at point to the eye
var _z_pitch := 0.0
var _z_dist := 6.0
var _z_t := 1.0  # entry blend / Parallel swing, 0..1
var _z_from := Transform3D()
var _z_swing_from := 0.0
var _lag := Vector3.ZERO
var _aiming := false
## Slope tilt (OoT Normal1's slopePitchAdj): the smoothed slope ahead (radians, + uphill) and
## the tilt it last added to the rig's pitch (taken off again before the next one).
var _slope := 0.0
var _slope_applied := 0.0
var _slope_ground := 0.0

## Pixel-art camera (project settings n64/pixel_art/*): orthographic, a fixed pitch, the yaw
## in yaw_steps snap angles (camera_left / camera_right turn a step, eased over turn_time),
## framing view_height metres. The camera node stays at the player with its near plane
## `back` metres behind it (everything measured from the camera - LOD ranges, fog, rain -
## stays player-centred), and its position snaps to the render's pixel grid along the view's
## right / up so the picture doesn't crawl; the remainder goes to the screen layer
## (N64VideoOut.pixel_offset), which shifts the picture by it - smooth gliding, stable pixels.
const PIXEL_SETTING := "n64/pixel_art/camera"
var _px_yaw := 0.0
var _px_step := 0
## Where the bent ground's horizon sits on screen (UV y, 0 the top; -1: no bend) - the sky draws
## its horizon there (n64_sky screen_dir, AuroraBackdrop).
static var horizon_uv := -1.0
var _cull_margin := 0.0  # (the bend's culling margin applied to the scene's geometry)
var _cull_scene: Node
var _px_started := false  # (the first pixel-camera frame: the yaw set to the start angle)
var _px_vel := Vector3.ZERO
var _px_cam := Vector3.INF  # (the eased point the pixel camera centres on)
var _held_k := Vector2.INF  # (the player's whole-pixel place on screen from the camera, player_layer)
var _px_mark_left := 0
var _px_mark_t := 0.0
var _px_marked: Node  # (the scene whose level materials have their pattern strength set)


## Pixel art: ground textures that are noise (grass, dirt, gravel, sand, moss) show as flat
## colour - their pattern would only speckle; structured ones (shingles, paving, planks,
## bricks) keep it. Set once per scene on the level materials (base_pattern).
const NOISY_TEXTURES := ["/grass/", "/ground/", "moss", "gravel", "sand", "dirt", "mud", "earth"]


## Slope tilt (OoT z_camera.c Camera_GetPitchAdjFromFloorHeightDiffs + Normal1): the floor is
## probed ahead of the player along the view, near (SLOPE_NEAR x the player's height) and far
## (SLOPE_FAR x, the far probe stopping at walls), from SLOPE_PROBE_Y x height up; the two
## rises turn into angles (weighted SLOPE_NEAR_WEIGHT / the rest) and add up. Walking down a
## hill the eye rises to see down it; walking up, it drops to look up it (uphill softened by
## cos, as OoT does). Added on top of the stick / mouse pitch, eased in (slower while running).
const SLOPE_HEIGHT := 1.6  # the player's height (OoT: Player_GetHeight)
const SLOPE_PROBE_Y := 1.2
const SLOPE_NEAR := 1.0
const SLOPE_FAR := 2.5
const SLOPE_NEAR_WEIGHT := 0.8
## Easing: OoT's per-frame step at 20 Hz, (1/60)*0.5 running .. twice that standing - about
## 6 s / 3 s to settle. SLOPE_SPEED scales it (1 = OoT).
const SLOPE_SPEED := 1.0
const SLOPE_MAX := 0.6  # (radians: steeper probes - ledges, stairs' risers - clamp here)


## The see-through capsule: aimed this high on the player, this wide (metres).
const SEE_THROUGH_HEIGHT := 1.0
const SEE_THROUGH_RADIUS := 0.6


func _init(p_player: Actor, p_yaw: Node3D, p_pitch: Node3D, p_arm: SpringArm3D, p_orbit: Camera3D, p_view: Camera3D) -> void:
	player = p_player
	yaw = p_yaw
	pitch = p_pitch
	arm = p_arm
	orbit = p_orbit
	view = p_view
	_base_length = arm.spring_length
	_base_pitch = pitch.rotation.x
	_base_fov = view.fov
	name = "CameraDirector"


func _ready() -> void:
	process_priority = 100  # after the player moved
	view.global_transform = orbit.global_transform
	_from = view.global_transform


## The horizon bend draws a vertex k d^2 lower than it is, but culling sees the unbent bounds:
## tall pieces up past the screen's top would draw on screen yet get culled. So every piece of
## geometry gets a culling margin of the drop twice the horizon's distance out (tan^2 p / k;
## the horizon itself at tan p / 2k), new ones too as they enter the tree.
func _bend_cull(zone: Node, margin: float) -> void:
	margin = minf(margin, 120.0)
	if zone == _cull_scene and absf(margin - _cull_margin) <= _cull_margin * 0.25:
		return  # (re-walking the scene only when the margin moved a quarter: pitch eases)
	_cull_scene = zone
	_cull_margin = margin
	if zone:
		for g in zone.find_children("*", "GeometryInstance3D", true, false):
			_cull(g, margin)
	if not get_tree().node_added.is_connected(_on_node_added):
		get_tree().node_added.connect(_on_node_added)


func _on_node_added(n: Node) -> void:
	if _cull_margin > 0.0 and n is GeometryInstance3D:
		_cull.call_deferred(n, _cull_margin)  # (after its own _ready set any margin of its own)


## A margin of at least m, the node's own (meta cull_own: before the bend's) kept if larger.
func _cull(g, m: float) -> void:
	if not is_instance_valid(g):
		return
	if not g.has_meta(&"cull_own"):
		g.set_meta(&"cull_own", g.extra_cull_margin)
	g.extra_cull_margin = maxf(float(g.get_meta(&"cull_own")), m)


## The player is aiming (AimState): the aim camera has the view.
func aiming() -> bool:
	return player.has_tag(&"aiming")


## Pitch range for mouse / stick (rig pitch: - looks down).
func pitch_limits() -> Vector2:
	return Vector2(-1.0, 1.0) if aiming() else Vector2(-1.2, 0.4)


## The aim camera: behind the head along the rig's yaw and pitch, offset up and right,
## pulled in off walls (from the player's drawn position).
func aim_xf() -> Transform3D:
	var head := _ip(player) + Vector3.UP * AIM_HEAD
	var b := Basis.from_euler(Vector3(pitch.rotation.x, yaw.global_rotation.y, 0.0))
	# (Over the bow shoulder side, mirrored for the archer's hand: TOTK's left-handed Link has
	# the camera to his right; our right-handed archer has it to his left.)
	var rig = player.get(&"aim_rig")
	var hand := 1.0 if rig and rig.left_handed else -1.0
	var pivot := head + b * Vector3(AIM_RIGHT * hand, AIM_UP, 0.0)
	var eye := pivot + b * Vector3(0.0, 0.0, AIM_BACK)
	if _cam_ray(pivot, eye):
		eye = _cam_hit.position - b.z * 0.2
	return Transform3D(b, eye)


## Free mouse turning (yaw) applies.
func allows_turn() -> bool:
	if aiming():
		return true
	return active == null or (active.mode == CameraZone.Mode.FOLLOW and not active.lock_turn)


## Free mouse pitch applies.
func allows_pitch() -> bool:
	return active == null or aiming()


## Basis movement input is relative to (only its yaw matters). `moving`: the stick is held.
## Z-targeting, the player's facing (towards the target: sideways circles it, MM).
func input_basis(moving: bool) -> Basis:
	if aiming():
		_held_basis = null
		return yaw.global_basis
	if _z != Z.NONE:
		_held_basis = null
		return Basis(Vector3.UP, atan2(-player.facing.x, -player.facing.z))
	var b := yaw.global_basis if active == null or active.mode == CameraZone.Mode.FOLLOW else _view_yaw_basis()
	if not moving:
		_held_basis = null
		return b
	if _held_basis == null:
		_held_basis = b
	return _held_basis


func _view_yaw_basis() -> Basis:
	var fwd := -view.global_basis.z
	fwd.y = 0.0
	if fwd.length() < 0.1:
		fwd = view.global_basis.y  # looking straight down: screen up is forward
		fwd.y = 0.0
	return Basis(Vector3.UP, atan2(-fwd.x, -fwd.z)) if fwd.length() > 0.001 else yaw.global_basis


## After a cutscene: blend from wherever the view is back to the gameplay camera.
func resume(blend := 0.6) -> void:
	override = false
	_from = view.global_transform
	_blend = 0.0
	_blend_time = blend


## Where `n` is drawn this frame (between physics ticks).
static func _ip(n: Node3D) -> Vector3:
	return n.get_global_transform_interpolated().origin


func _process(delta: float) -> void:
	# Pixels between the lens and the player (and right in front of the lens) dither out
	# (n64_see_through: level and prop shaders); off while a cutscene holds the camera.
	RenderingServer.global_shader_parameter_set(&"n64_see_through",
		Vector4(0, 0, 0, 0) if override else Vector4(_ip(player).x, _ip(player).y + SEE_THROUGH_HEIGHT * _player_size(), _ip(player).z, SEE_THROUGH_RADIUS))
	if override:
		var vo0 := RenderScale.video_out()
		if vo0:
			vo0.set(&"held_code", -1.0)  # (a cutscene's camera: no player hold)
		_held_k = Vector2.INF
		return
	if bool(ProjectSettings.get_setting(PIXEL_SETTING, false)):
		_pixel_camera(delta)
		return
	pitch.rotation.x -= _slope_applied  # (this frame's tilt goes on in the follow branch)
	_slope_applied = 0.0
	_lag = _ip(player) - player.global_position
	if aiming():
		if not _aiming:
			_aiming = true
			_from = view.global_transform
			_blend = 0.0
			_blend_time = AIM_IN
			_z = Z.NONE
			_z_target = null
		_blend = minf(_blend + delta / _blend_time, 1.0)
		var axf := aim_xf()
		view.global_transform = _from.interpolate_with(axf, smoothstep(0.0, 1.0, _blend)) if _blend < 1.0 else axf
		view.fov = lerpf(view.fov, _base_fov, clampf(6.0 * delta, 0.0, 1.0))
		return
	if _aiming:
		# Back to the orbit (it kept the aim's yaw), from where the view is.
		_aiming = false
		_from = view.global_transform
		_blend = 0.0
		_blend_time = AIM_OUT
	if player.is_on_floor() and not player.has_tag(&"climbing"):
		_floor_id = Surface.camera_id(player.floor_surface)
	var zone := _pick()
	if zone != active:
		var leaving := active
		_from = view.global_transform
		_blend = 0.0
		_blend_time = zone.blend_time if zone else (leaving.blend_time if leaving else 0.5)
		active = zone
		if (zone == null or zone.mode == CameraZone.Mode.FOLLOW) and leaving and leaving.mode != CameraZone.Mode.FOLLOW:
			# Back to the orbit: start it looking the way the view did.
			yaw.global_rotation.y = _view_yaw_basis().get_euler().y
	if _z_update(delta):
		return
	var k := clampf(6.0 * delta, 0.0, 1.0)
	var target: Transform3D
	if active == null or active.mode == CameraZone.Mode.FOLLOW:
		var want_len := active.distance if active else _base_length
		if player.has_tag(&"climbing"):
			want_len *= CLIMB_PULL_BACK  # see more of the wall
		arm.spring_length = lerpf(arm.spring_length, want_len, k)
		if active:
			pitch.rotation.x = lerp_angle(pitch.rotation.x, -deg_to_rad(active.pitch), k)
			if active.lock_turn and Vector2(player.velocity.x, player.velocity.z).length() > 0.5:
				yaw.rotation.y = lerp_angle(yaw.rotation.y, atan2(-player.facing.x, -player.facing.z), clampf(2.5 * delta, 0.0, 1.0))
		_slope_tilt(delta)
		target = orbit.global_transform
		target.origin += _lag
	else:
		target = active.shot(yaw.global_position + _lag, yaw.global_rotation.y)
	var want_fov := active.fov if active and active.fov > 0.0 else _base_fov
	view.fov = lerpf(view.fov, want_fov, k)
	_blend = minf(_blend + delta / maxf(_blend_time, 0.001), 1.0)
	view.global_transform = _from.interpolate_with(target, smoothstep(0.0, 1.0, _blend)) if _blend < 1.0 else target


func _pick() -> CameraZone:
	var zones := get_tree().get_nodes_in_group(CameraZone.GROUP)
	if _floor_id > 0:
		for z: CameraZone in zones:
			if z.camera_id == _floor_id:
				return z
	var best: CameraZone = null
	var at := yaw.global_position
	for z: CameraZone in zones:
		if z.contains(at) and (best == null or z.priority > best.priority):
			best = z
	return best


# --- Z-targeting ----------------------------------------------------------------------------

## A per-MM-frame rate `f` as this frame's weight.
static func _rate(f: float, delta: float) -> float:
	return 1.0 - pow(1.0 - f, delta * FPS)


func _z_mode() -> int:
	var lock: TargetLock = player.lock if "lock" in player else null
	if lock == null or (active and active.mode != CameraZone.Mode.FOLLOW) or player.has_tag(&"climbing"):
		return Z.NONE
	if lock.active():
		return Z.BATTLE if lock.hostile() else Z.FOLLOW
	if lock.parallel or lock.forced:
		return Z.PARALLEL
	return Z.NONE


## Z-targeting has the view (letterboxed).
func z_targeting() -> bool:
	return _z != Z.NONE


## Places the view while Z-targeting; false when not.
func _z_update(delta: float) -> bool:
	var mode := _z_mode()
	var lock: TargetLock = player.lock if "lock" in player else null
	var tgt: Targetable = lock.target if mode == Z.BATTLE or mode == Z.FOLLOW else null
	if mode != _z or tgt != _z_target:
		var was := _z
		_z = mode
		_z_target = tgt
		var off := view.global_position - _ip(player)
		if mode == Z.NONE:
			# Back to the orbit from where the view is: the rig takes the view's yaw, pitch and
			# distance (then eases to its own), and the view blends onto it.
			yaw.global_rotation.y = _view_yaw_basis().get_euler().y
			pitch.rotation.x = clampf(-asin(clampf(off.normalized().y, -1.0, 1.0)), -1.2, 0.4)
			arm.spring_length = clampf(view.global_position.distance_to(yaw.global_position + _lag), 1.0, maxf(_z_dist, 1.0))
			_from = view.global_transform
			_blend = 0.0
			_blend_time = 0.5
			return false
		_z_from = view.global_transform
		_z_t = 0.0
		if was == Z.NONE:
			_z_dist = minf(off.length(), 300.0 * U)
			_z_pitch = asin(clampf(off.normalized().y, -1.0, 1.0))
		_z_yaw = atan2(off.x, off.z)
		_z_swing_from = _z_yaw
		if tgt:
			_z_yaw = _behind_line(tgt)  # entry: straight behind the player on the line to it
	if mode == Z.NONE:
		return false
	var p := _ip(player)
	var at: Vector3
	var fov: float
	if mode == Z.PARALLEL:
		# Swing behind the facing in 6 frames (2/(t+1) of what's left each frame: an ease-out),
		# level, then hold there.
		var f: Vector3 = lock.parallel_facing if lock.parallel else player.facing
		var want := atan2(-f.x, -f.z)
		_z_t = minf(_z_t + delta / Z_SWING, 1.0)
		_z_yaw = lerp_angle(_z_swing_from, want, 1.0 - (1.0 - _z_t) * (1.0 - _z_t))
		_z_pitch = lerpf(_z_pitch, 0.0, _rate(0.2, delta))
		_z_dist = lerpf(_z_dist, 170.8 * U, _rate(0.2, delta))
		at = p + Vector3.UP * 44.0 * U
		fov = 45.0
	else:
		var d: Dictionary = Z_DATA[mode]
		var r := p.distance_to(tgt.origin() + (_ip(tgt) - tgt.global_position))
		var reach := minf(tgt.release_range(), 800.0 * U)
		var ratio := clampf(r / maxf(reach, 0.01), 0.0, 1.0)
		at = p + Vector3.UP * float(d.at) * U
		# Leaning towards the target: most at mid range, none adjacent or at the edge (Battle1);
		# friendly, most at ~5 m (KeepOn1).
		var lean: float
		if mode == Z.BATTLE:
			lean = 0.4 * r * (1.0 - ratio)
		else:
			var ru := r / U
			lean = (0.9 * ru - 0.7 * ru * ru / 200.0 if ru <= 200.0 else 40.0) * U
		var to := _ip(tgt) - at
		if to.length() > 0.01:
			at += to.normalized() * clampf(lean, 0.0, to.length())
		_z_dist = lerpf(_z_dist, lerpf(d.near, d.far, ratio) * U, _rate(0.5, delta))
		# The target stays within the off-axis limit of the line behind the player: side-on
		# up close, nearly behind at range; the further out, the faster it turns.
		var line := _behind_line(tgt)
		var limit := deg_to_rad(lerpf(d.off_near, d.off_far, ratio))
		var off_line := wrapf(_z_yaw - line, -PI, PI)
		if absf(off_line) > limit:
			var over := absf(off_line) - limit
			_z_yaw = lerp_angle(_z_yaw, line + signf(off_line) * limit, _rate(clampf(0.1 + over, 0.1, 0.6), delta))
		# Pitch: higher further off, lower for a target above.
		var up_to := rad_to_deg(atan2(to.y, maxf(Vector2(to.x, to.z).length(), 0.01)))
		var want_pitch := lerpf(d.pitch_near, d.pitch_far, ratio) - up_to * (0.5 + 0.5 * ratio)
		_z_pitch = lerpf(_z_pitch, deg_to_rad(clampf(want_pitch, -d.clamp, d.clamp)), _rate(1.0 / 9.0, delta))
		fov = lerpf(d.fov_near, d.fov_far, ratio)
		_z_t = minf(_z_t + delta / Z_ENTRY, 1.0)
	var dir := Vector3(sin(_z_yaw) * cos(_z_pitch), sin(_z_pitch), cos(_z_yaw) * cos(_z_pitch))
	var eye := at + dir * _z_dist
	if _cam_ray(at, eye):
		eye = _cam_hit.position - dir * 0.2  # (pulled in off a wall behind)
	var xf := Transform3D(Basis.looking_at(at - eye, Vector3.UP), eye)
	if mode != Z.PARALLEL and _z_t < 1.0:
		xf = _z_from.interpolate_with(xf, smoothstep(0.0, 1.0, _z_t))
	view.global_transform = xf
	view.fov = lerpf(view.fov, fov, _rate(0.2, delta))
	# The orbit rig turns along: movement stays relative to the view.
	yaw.global_rotation.y = _z_yaw
	return true


## The camera direction (look-at point to eye) straight behind the player on the line to `t`.
func _behind_line(t: Targetable) -> float:
	var to := _ip(t) - _ip(player)
	return atan2(-to.x, -to.z)


## The last _cam_ray's hit (reused: read it before the next ray).
var _cam_hit := PhysicsIntersectRayResult3D.new()
var _cam_q := PhysicsRayQueryParameters3D.new()


## From `a` to `b`, actors ignored; true with the hit in _cam_hit.
func _cam_ray(a: Vector3, b: Vector3) -> bool:
	_cam_q.from = a
	_cam_q.to = b
	var exclude: Array[RID] = []
	for n in get_tree().get_nodes_in_group(&"actors"):
		if n is CollisionObject3D:
			exclude.append((n as CollisionObject3D).get_rid())
	_cam_q.exclude = exclude
	return player.get_world_3d().direct_space_state.intersect_ray_into(_cam_q, _cam_hit)


## The slope ahead (see SLOPE_*), eased, added to the rig's pitch for this frame.
func _slope_tilt(delta: float) -> void:
	var climbing := player.has_tag(&"climbing")
	if player.is_on_floor():
		_slope_ground = player.global_position.y
	var want := 0.0 if climbing else _slope_probe()
	var speed_ratio := clampf(Vector2(player.velocity.x, player.velocity.z).length() / 6.0, 0.0, 1.0)
	# (OoT: LERP step (1/unk_10)*0.5 + the same x (1 - speedRatio), unk_10 = 60, per 20 Hz frame)
	var step := (0.5 / 60.0) * (2.0 - speed_ratio) * SLOPE_SPEED
	_slope = lerpf(_slope, want, 1.0 - pow(1.0 - minf(step, 1.0), delta * 20.0))
	# (Camera_CalcDefaultPitch: uphill counts cos(adj) x adj, downhill all of it; the eye pitch
	# target drops by it - the rig's pitch, - looking down, rises by it)
	var tilt := cos(_slope) * _slope if _slope > 0.0 else _slope
	var lim := pitch_limits()
	var before := pitch.rotation.x
	pitch.rotation.x = clampf(before + tilt, minf(lim.x, before), maxf(lim.y, before))
	_slope_applied = pitch.rotation.x - before


## Camera_GetPitchAdjFromFloorHeightDiffs: radians, + where the floor ahead (along the view)
## rises above the player's.
func _slope_probe() -> float:
	var fwd := -view.global_basis.z
	fwd.y = 0.0
	if fwd.length() < 0.01:
		return _slope
	fwd = fwd.normalized()
	var ground := _slope_ground
	var from := Vector3(player.global_position.x, ground + SLOPE_HEIGHT * _player_size() * SLOPE_PROBE_Y, player.global_position.z)
	var near_d := SLOPE_HEIGHT * _player_size() * SLOPE_NEAR
	var far_d := SLOPE_HEIGHT * _player_size() * SLOPE_FAR
	var far_at := from + fwd * far_d
	if _cam_ray(from, far_at):
		# (stopped by a wall: just off it, and the near probe no further)
		far_at = _cam_hit.position + _cam_hit.normal * 0.12
		far_d = Vector2(far_at.x - from.x, far_at.z - from.z).length()
	var near_at := from + fwd * minf(near_d, far_d)
	near_d = minf(near_d, far_d)
	var y_near := _floor_y(near_at, ground)
	var y_far := _floor_y(far_at, y_near)
	if near_d < 0.05 or far_d < 0.05:
		return 0.0
	var a := atan2(SLOPE_NEAR_WEIGHT * (y_near - ground), near_d)
	var b := atan2((1.0 - SLOPE_NEAR_WEIGHT) * (y_far - ground), far_d)
	return clampf(a + b, -SLOPE_MAX, SLOPE_MAX)


## The floor under `at` (from its height down 6 m), else `fallback`.
func _floor_y(at: Vector3, fallback: float) -> float:
	var hit := _cam_ray(at, at + Vector3.DOWN * (SLOPE_HEIGHT * _player_size() * SLOPE_PROBE_Y + 6.0))
	return _cam_hit.position.y if hit and _cam_hit.normal.y > 0.3 else fallback


func _pixel_camera(delta: float) -> void:
	var steps := maxi(int(ProjectSettings.get_setting("n64/pixel_art/yaw_steps", 8)), 1)
	var start := deg_to_rad(PixelArt.zone_setting(get_tree(), &"pixel_yaw", "start_yaw", 180.0))
	var can_turn := PixelArt.turns(get_tree())
	var height := PixelArt.view_height(get_tree())
	var tilt := _px_pitch_now(delta)
	var back := float(ProjectSettings.get_setting("n64/pixel_art/back", 60.0))
	# (the near plane past the screen's bottom edge: ground there lies (height / 2) / tan(pitch)
	# back along the view - 29 m at 15 degrees, so a flat view clipped what stands in the
	# foreground; plus room for walls and roofs rising in front of it)
	back = maxf(back, height * 0.5 / tan(maxf(tilt, deg_to_rad(5.0))) + 30.0)
	var turn := float(ProjectSettings.get_setting("n64/pixel_art/turn_time", 0.3))
	var follow := float(ProjectSettings.get_setting("n64/pixel_art/follow_time", 0.12))
	if not _px_started:
		# (a flag, not a negative step: turning clockwise from the start goes below 0)
		_px_started = true
		_px_step = 0
		_px_yaw = start
		var zs := get_tree().current_scene
		# (n64/pixel_art/vistas: arrival vistas on - off for now, user 2026-12-05)
		if zs and float(zs.get(&"vista_time") if zs.get(&"vista_time") != null else 0.0) > 0.0 \
				and bool(ProjectSettings.get_setting("n64/pixel_art/vistas", true)) \
				and not _vistas_seen.has(zs.scene_file_path):
			_vistas_seen[zs.scene_file_path] = true
			_vista = 0.0
	if can_turn and Input.is_action_just_pressed(&"camera_left"):
		_px_step -= 1
	if can_turn and Input.is_action_just_pressed(&"camera_right"):
		_px_step += 1
	# (the two rotate keys: yaw grows counter-clockwise seen from above)
	var it = player.get(&"item_targeting")
	var picking: bool = it != null and bool(it.get(&"active"))  # (item targeting: the d-pad picks targets then)
	if not can_turn:
		_px_step = 0
	if can_turn and not picking and InputMap.has_action(&"camera_rotate_cw") and Input.is_action_just_pressed(&"camera_rotate_cw"):
		_px_step -= 1
	if can_turn and not picking and InputMap.has_action(&"camera_rotate_ccw") and Input.is_action_just_pressed(&"camera_rotate_ccw"):
		_px_step += 1
	var want := start + TAU * _px_step / steps
	_px_yaw = lerp_angle(_px_yaw, want, 1.0 - exp(-delta * 4.0 / maxf(turn, 0.01)))
	if absf(angle_difference(_px_yaw, want)) < 0.0005:
		_px_yaw = want
	yaw.global_rotation.y = _px_yaw  # (the stick's movement follows the view)
	var vista_off := Vector3.ZERO
	var vb := _vista_now(delta, tilt, Basis.from_euler(Vector3(-tilt, _px_yaw, 0.0)))
	tilt = vb[0]
	vista_off = vb[1]
	var b := Basis.from_euler(Vector3(-tilt, _px_yaw, 0.0))
	# (pixel-art pixels: render rows / the coverage-majority resolve factor)
	var rows := maxf(roundf(float(get_window().size.y) * get_viewport().scaling_3d_scale) / float(RenderScale.pixel_resolve()), 1.0)
	var px := height / rows
	# The player drawn on the pixel grid (whole pixels, like a sprite: no shimmer, no wobble
	# against the world); the camera follows that snapped point, eased over follow_time.
	var p_true := _ip(player) + Vector3.UP * (_player_size() + _zone_look_up())
	var p_snap := p_true + b.x * (roundf(p_true.dot(b.x) / px) * px - p_true.dot(b.x)) \
		+ b.y * (roundf(p_true.dot(b.y) / px) * px - p_true.dot(b.y))
	# (snap_actor off: the player drawn where it is - the camera holds it exactly at the centre
	# of the screen while the world glides; on: it steps with the world's pixel grid)
	# (follow_whole_pixels - on by default - snaps the player rigidly in the actor shader, this
	# frame: snap_actor's body offset, a frame stale through physics interpolation, stays off)
	# (n64/pixel_art/player_layer - on by default - instead: the camera glides as it follows and
	# the screen layer holds the player's blocks at their own whole-pixel place, held_offset)
	var player_layer := bool(ProjectSettings.get_setting("n64/pixel_art/player_layer", true))
	var follow_whole := bool(ProjectSettings.get_setting("n64/pixel_art/follow_whole_pixels", true)) and not player_layer
	var snap_actor := bool(ProjectSettings.get_setting("n64/pixel_art/snap_actor", false)) and not follow_whole and not player_layer
	if not snap_actor:
		p_snap = p_true
	player.set(&"view_snap", p_snap - p_true)
	if player.has_method(&"apply_view_snap"):
		player.call(&"apply_view_snap")
	if _px_cam == Vector3.INF or _px_cam.distance_to(p_snap) > 8.0 or follow <= 0.0:
		_px_cam = p_snap  # (first frame, a teleport)
		_px_vel = Vector3.ZERO
	else:
		# Critically damped spring (smooth-damp): eases in and out after the player, no
		# overshoot; the player's own small hitches (diagonal stick steps, stride bobs,
		# ground steps) are absorbed. Settles exactly once within a tenth of a pixel.
		var w := 2.0 / follow
		var x := w * delta
		var e := 1.0 / (1.0 + x + 0.48 * x * x + 0.235 * x * x * x)
		var diff := _px_cam - p_snap
		var temp := (_px_vel + diff * w) * delta
		_px_vel = (_px_vel - temp * w) * e
		_px_cam = p_snap + (diff + temp) * e
		if _px_cam.distance_to(p_snap) < px * 0.1 and _px_vel.length() < px:
			_px_cam = p_snap
			_px_vel = Vector3.ZERO
	# The camera itself snapped along the view's right / up; the remainder slides the picture
	# (the screen layer): the world glides, every pixel stays put.
	var target := _px_cam + vista_off
	# (n64/pixel_art/follow_whole_pixels: the camera held a whole number of pixels from the
	# player's drawn place - actors step rigidly on the grid from their anchor (n64_actor) - so
	# the player stays put on screen while the world scrolls in whole pixels; else the world
	# glides by fractions under it and the player, on the world's grid, saws a pixel back and
	# forth against the screen)
	if follow_whole:
		var anchor := _ip(player)
		var lag := _px_cam - anchor
		var tx := roundf(anchor.dot(b.x) / px) * px + roundf(lag.dot(b.x) / px) * px
		var ty := roundf(anchor.dot(b.y) / px) * px + roundf(lag.dot(b.y) / px) * px
		target += b.x * (tx - target.dot(b.x)) + b.y * (ty - target.dot(b.y))
	var x := target.dot(b.x)
	var y := target.dot(b.y)
	var xs := roundf(x / px) * px
	var ys := roundf(y / px) * px
	# (depth too: the camera's distance along the view on the same grid - else every pixel's
	# depth shifts by a fraction as it moves, and depth-driven tones / edges / fog flicker)
	var z := target.dot(b.z)
	var zs := roundf(z / px) * px
	var snapped := target + b.x * (xs - x) + b.y * (ys - y) + b.z * (zs - z)
	# (n64_pixel_layers_ref: the focus - the horizon bend's centre (w: the zone's horizon_bend,
	# 0 flat). The snapped target: the bend moves in whole pixels with the camera, steady on
	# screen between its steps.)
	# The bend (Zone.horizon_bend; -1: from where the horizon should sit). Seen down the camera's
	# pitch p, ground d metres ahead drawn k d^2 lower sits d sin p - k d^2 cos p up the screen:
	# highest - the horizon - at sin p tan p / 4k (for ground at the focus's height). So k for a horizon at horizon_at of the way
	# from the middle to the top; the sky (n64_sky / AuroraBackdrop) reads horizon_uv.
	var bend_zone := get_tree().current_scene
	var bend: float = bend_zone.call(&"bend") if bend_zone and bend_zone.has_method(&"bend") else 0.0
	var sp := clampf(b.z.y, 0.05, 0.99)  # (sin of the pitch: the camera's back vector's rise)
	var tp := sp / sqrt(1.0 - sp * sp)
	if bend < 0.0:
		var at := float(ProjectSettings.get_setting("n64/pixel_art/horizon_at", 0.7))
		bend = sp * tp / (4.0 * maxf(at * height * 0.5, 0.5))
	# (n64/pixel_art/bend_scale: every bend scaled - off (0), user 2026-12-02 after trying 0.5 and 0.25: the horizon past
	# the screen's top at the default pitch, coming into view looking further out)
	bend *= float(ProjectSettings.get_setting("n64/pixel_art/bend_scale", 0.0))
	# (the far ground drawn below the focus: dy lower, dy cos p further down the screen)
	var dy: float = snapped.y - float(bend_zone.call(&"bend_ground")) if bend_zone and bend_zone.has_method(&"bend_ground") else 0.0
	horizon_uv = 0.5 - (sp * tp / (4.0 * bend) - dy * sqrt(1.0 - sp * sp)) / height if bend > 0.0 else -1.0
	_bend_cull(bend_zone, tp * tp / bend if bend > 0.0 else 0.0)
	RenderingServer.global_shader_parameter_set(&"n64_pixel_layers_ref", Vector4(snapped.x, snapped.y, snapped.z, bend))
	view.projection = Camera3D.PROJECTION_ORTHOGONAL
	view.size = height
	view.near = -back
	view.global_transform = Transform3D(b, snapped)
	RenderingServer.global_shader_parameter_set(&"n64_pixel_metres", px)
	# Time of day for the pixel stage: the world tint x the weather's (what darkens the scene).
	var wt := PixelArt.world_tint
	var we := PixelArt.weather_tint
	PixelArt.time_tint = Color(wt.r * we.r, wt.g * we.g, wt.b * we.b)
	var vo := RenderScale.video_out()
	if vo:
		var f := float(RenderScale.pixel_resolve())  # (the offset is in render pixels)
		vo.set(&"pixel_offset", Vector2((x - xs) / px, -(y - ys) / px) * f)
		_hold_player(vo, b, px, x, y, xs, ys, f, player_layer)
	# See-through from the eye far back along the view, a wider capsule (rocks and walls
	# between it and the player dither out round them).
	var r := float(ProjectSettings.get_setting("n64/pixel_art/see_through", 2.5))
	RenderingServer.global_shader_parameter_set(&"n64_see_through", Vector4(target.x, target.y, target.z, r))
	var eye := target + b.z * back
	RenderingServer.global_shader_parameter_set(&"n64_see_through_eye", Vector4(eye.x, eye.y, eye.z, 1.0))
	# Flat colour: textures as their LOD average (the RDP combiner taking PRIM from the texture).
	RenderingServer.global_shader_parameter_set(&"n64_flat_texture", float(ProjectSettings.get_setting("n64/pixel_art/flat_texture", 1.0)))
	RenderingServer.global_shader_parameter_set(&"n64_flat_detail", float(ProjectSettings.get_setting("n64/pixel_art/texture_detail", 0.5)))
	RenderingServer.global_shader_parameter_set(&"n64_flat_lod_bias", float(ProjectSettings.get_setting("n64/pixel_art/texture_lod_bias", 0.0)))
	RenderingServer.global_shader_parameter_set(&"n64_unbaked_light", 0.0 if bool(ProjectSettings.get_setting("n64/pixel_art/baked_shadows", true)) else 1.0)
	RenderingServer.global_shader_parameter_set(&"n64_light_steps", 0.0 if PixelArt.audit_unlocked else float(ProjectSettings.get_setting("n64/pixel_art/light_steps", 4.0)))
	RenderingServer.global_shader_parameter_set(&"n64_sharp_filter", 1.0 if bool(ProjectSettings.get_setting("n64/pixel_art/sharp_filter", true)) else 0.0)
	_mark_patterns()


## Arrival vista (Zone.vista_time): progress 0 (looking out) .. 1 (on the player); -1 none.
var _vista := -1.0
## Zones whose vista has played (scene paths) - once a session.
static var _vistas_seen := {}
## Tests (pixel_shot VISTA=): hold every vista at this progress (-1: play normally).
static var vista_hold := -1.0


## The vista's pitch and focus offset this frame: [pitch (radians), offset (world)].
func _vista_now(delta: float, tilt: float, b: Basis) -> Array:
	var z := get_tree().current_scene
	if z == null or z.get(&"vista_time") == null:
		return [tilt, Vector3.ZERO]
	var vt := float(z.get(&"vista_time"))
	if _vista < 0.0 and vista_hold < 0.0:
		return [tilt, Vector3.ZERO]
	if vista_hold >= 0.0:
		_vista = vista_hold
	elif vt > 0.0:
		var real := delta / maxf(Engine.time_scale, 0.01)
		var stick := Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back") if InputMap.has_action(&"move_left") else Vector2.ZERO
		_vista = minf(_vista + real / vt * (3.0 if stick.length() > 0.3 else 1.0), 1.0)
	if _vista >= 1.0 and vista_hold < 0.0:
		_vista = -1.0
		return [tilt, Vector3.ZERO]
	# (a slow start on the view, then down onto the player: eased in and out)
	var e := smoothstep(0.0, 1.0, clampf((_vista - 0.25) / 0.75, 0.0, 1.0))
	var fwd := Vector3(-b.z.x, 0.0, -b.z.z).normalized()
	var off := fwd * float(z.get(&"vista_ahead")) + Vector3.UP * float(z.get(&"vista_rise"))
	return [lerpf(deg_to_rad(float(z.get(&"vista_pitch"))), tilt, e), off * (1.0 - e)]


## The pixel camera's pitch: n64/pixel_art/pitch (30: 2:1 ground lines on the diagonals), eased
## over turn_time to n64/pixel_art/target_pitch while targeting - Z-targeting a target or
## picking one with an item - to see more of the floor round the player. 41.81 (sin = 2/3):
## 3:2 ground lines, the next clean pixel-art slope above 2:1.
var _px_pitch := -1.0
var _px_pitch_want := 0.0
## Standing still: after n64/pixel_art/idle_delay seconds (1) the view eases down to
## n64/pixel_art/idle_pitch (15: flatter - the buildings' fronts and more of the place behind),
## over idle_time (1.2 s); moving again, it eases back to the zone's pitch over turn_time.
var _px_idle := 0.0


## The zone's pixel_look_up (metres over the player the pixel camera centres on).
func _zone_look_up() -> float:
	var z := get_tree().current_scene
	var v = z.get(&"pixel_look_up") if z else null
	return float(v) if v != null else 0.0


var _px_lock := Vector4(INF, 0, 0, 0)
var _px_lock_u := Vector4.ZERO


func _px_pitch_now(delta: float) -> float:
	var base := deg_to_rad(PixelArt.pitch(get_tree()))
	# (the texel lock's camera - pixel_surface sizes each face's texels to a screen pixel seen
	# from it: the base pitch, held through the idle and targeting tilts, or the patterns would
	# slide; n64/pixel_art/wall_texel_lock walls, ground_texel_lock the rest - ground, roofs)
	var lk := (1 if bool(ProjectSettings.get_setting("n64/pixel_art/wall_texel_lock", true)) else 0) \
			+ (2 if bool(ProjectSettings.get_setting("n64/pixel_art/ground_texel_lock", true)) else 0)
	var lb := Basis.from_euler(Vector3(-base, _px_yaw, 0.0))
	var lv := Vector4(lb.x.x, lb.x.y, lb.x.z, float(lk))
	var lu := Vector4(lb.y.x, lb.y.y, lb.y.z, 0.0)
	if not lv.is_equal_approx(_px_lock) or not lu.is_equal_approx(_px_lock_u):
		_px_lock = lv
		_px_lock_u = lu
		RenderingServer.global_shader_parameter_set(&"n64_pixel_lock_r", lv)
		RenderingServer.global_shader_parameter_set(&"n64_pixel_lock_u", lu)
	var aim := deg_to_rad(float(ProjectSettings.get_setting("n64/pixel_art/target_pitch", 41.81)))
	if not PixelArt.turns(get_tree()):
		aim = base  # (a side-on zone holds its view while targeting)
	var lock: TargetLock = player.lock if "lock" in player else null
	var it = player.get(&"item_targeting")
	var targeting := (lock != null and lock.active()) or (it != null and bool(it.get(&"active")))
	# (in real time: item targeting slows the game down)
	var real := delta / maxf(Engine.time_scale, 0.01)
	var v: Vector3 = player.velocity if "velocity" in player else Vector3.ZERO
	var moving := Vector2(v.x, v.z).length() > 0.3
	_px_idle = 0.0 if moving or targeting else _px_idle + real
	var idle_pitch := deg_to_rad(float(ProjectSettings.get_setting("n64/pixel_art/idle_pitch", 15.0)))
	var idle := _px_idle >= float(ProjectSettings.get_setting("n64/pixel_art/idle_delay", 1.0)) and idle_pitch < base
	_px_pitch_want = aim if targeting else (idle_pitch if idle else base)
	if _px_pitch < 0.0:
		_px_pitch = _px_pitch_want
	var turn := float(ProjectSettings.get_setting("n64/pixel_art/turn_time", 0.3))
	if idle:
		turn = float(ProjectSettings.get_setting("n64/pixel_art/idle_time", 1.2))
	_px_pitch = lerpf(_px_pitch, _px_pitch_want, 1.0 - exp(-real * 4.0 / maxf(turn, 0.01)))
	if absf(_px_pitch - _px_pitch_want) < 0.0005:
		_px_pitch = _px_pitch_want
	return _px_pitch


## Turns the pixel-art camera a snap step (+1 clockwise seen from above).
func pixel_turn(step: int) -> void:
	_px_step += step


func _mark_patterns() -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return
	if scene != _px_marked:
		_px_marked = scene
		_px_mark_left = 6
		_px_mark_t = 0.0
	# (again every second for the first few: grass and scatter are built after the level loads)
	_px_mark_t -= get_process_delta_time()
	if _px_mark_left <= 0 or _px_mark_t > 0.0:
		return
	_px_mark_left -= 1
	_px_mark_t = 1.0
	# No distance swaps: the orthographic view is a fixed window over the ground, but ranges
	# are measured from the camera (at the player) - level chunks crossing their swap
	# distance at the screen's edges switched between detail and the flattened far stand-in
	# (lit a little differently) as the player moved: a straight-edged shading step that
	# followed the player. Detail everywhere, stand-ins off.
	# (everything: level chunks, tree cards, grass tufts and their cards, scattered plants)
	for g: GeometryInstance3D in scene.find_children("*", "GeometryInstance3D", true, false):
		if g.visibility_range_begin > 0.0:
			g.visible = false
		elif g.visibility_range_end > 0.0:
			g.visibility_range_end = 0.0
			if g.get_instance_shader_parameter(&"n64_lod_fade") != null:
				g.set_instance_shader_parameter(&"n64_lod_fade", Vector4.ZERO)
		# (grass tufts fade themselves by distance in the shader: out past the view)
		var mats: Array = [g.material_override]
		if g is MultiMeshInstance3D and g.multimesh and g.multimesh.mesh:
			for i in g.multimesh.mesh.get_surface_count():
				mats.append(g.multimesh.mesh.surface_get_material(i))
		for m in mats:
			if m is ShaderMaterial and m.get_shader_parameter(&"near_end") != null:
				m.set_shader_parameter(&"near_end", 1000.0)
				m.set_shader_parameter(&"far_end", 2000.0)
	var done := {}
	var n := 0
	for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var m := mi.get_surface_override_material(i) if mi.get_surface_override_material(i) else mi.mesh.surface_get_material(i)
			if not (m is ShaderMaterial) or done.has(m):
				continue
			done[m] = true
			var t = (m as ShaderMaterial).get_shader_parameter(&"base_tex")
			if not (t is Texture2D):
				continue
			var path: String = t.resource_path
			if t.has_meta(&"grade_source") and t.get_meta(&"grade_source") is Resource:
				path = (t.get_meta(&"grade_source") as Resource).resource_path
			# (embedded pictures - "level.res::ImageTexture" - are the ground's baked LOD
			# pictures: ground, flat)
			var baked_ground := path.contains("::") or path == ""
			for k in (["::"] if baked_ground else NOISY_TEXTURES):
				if baked_ground or path.contains(k):
					(m as ShaderMaterial).set_shader_parameter(&"base_pattern", 0.0)
					n += 1
					break
	print_verbose("pixel art: %d noisy ground materials flat" % n)


## The player's size (Actor.size; 1 without one): its height-relative distances scale with it.
func _player_size() -> float:
	var k = player.get(&"size") if player else null
	return float(k) if k != null else 1.0


## n64/pixel_art/player_layer: the player held at a whole-pixel place on screen while the world
## glides under it. The actor shader draws the player rigidly at its anchor's rounded place on the
## render grid (round(a) - the snapped camera); the screen layer reads the player's blocks at
## this offset instead of the world's slide, so it lands at k pixels from the camera's true place
## - k the anchor's offset rounded, held within 0.7 of a pixel (no flicker at a half).
func _hold_player(vo: Object, b: Basis, px: float, x: float, y: float, xs: float, ys: float, f: float, on: bool) -> void:
	var p := player as Actor
	if not on or p == null or p.object_id <= 0:
		vo.set(&"held_code", -1.0)
		_held_k = Vector2.INF
		return
	var a := _ip(p)
	var ax := a.dot(b.x) / px
	var ay := a.dot(b.y) / px
	var d := Vector2(ax - x / px, ay - y / px)  # (the anchor from the camera's true place, pixels)
	if _held_k == Vector2.INF or absf(d.x - _held_k.x) > 0.7:
		_held_k.x = roundf(d.x)
	if _held_k == Vector2.INF or absf(d.y - _held_k.y) > 0.7:
		_held_k.y = roundf(d.y)
	var art := Vector2(roundf(ax) - roundf(xs / px), roundf(ay) - roundf(ys / px))  # (where the render drew it, from the snapped camera)
	vo.set(&"held_code", float(64 + p.object_id))
	vo.set(&"held_offset", Vector2(art.x - _held_k.x, -(art.y - _held_k.y)) * f)
