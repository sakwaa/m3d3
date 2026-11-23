extends Node3D
## The combat lab's tools (zones/debug: never exported). Keys:
##   1 dummy   2 shield dummy   3 armoured dummy   4 Wolfos   5 two Wolfos   6 shield Wolfos
##   Backspace clear   7 start a take   8 replay it   9 save it (user://combat_lab_take.json)
##   ` (backquote) the frame meter on / off
## A take: from 7, Aspect's inputs every physics frame (stick, attack / roll / guard / target),
## with where Aspect and the enemies stood and the random seed; 8 puts them all back and plays
## the inputs again (the enemies' choices re-seeded: the same fight, near enough), for clips.
## Enemies are placed in the yard ahead of Aspect. The frame meter (CombatMeter) shows Aspect's
## and the focused enemy's (the locked target, else the nearest) last 2.5 s frame by frame.
## Numbers: game/actors/combat_tuning.tres (live). Spec: references/combat/combat_spec.md.

const WOLFOS := preload("res://game/actors/enemies/wolfos/wolfos.gd")
const SHIELD_WOLFOS := preload("res://game/actors/enemies/wolfos/shield_wolfos.gd")
const DUMMY := preload("res://tests/targeting/combat_dummy.gd")
const METER := preload("res://zones/debug/combat_lab/combat_meter.gd")

var spawned: Array[Node3D] = []
const TAKE_ACTIONS := [&"attack", &"roll", &"guard", &"target"]
const TAKE_AXES := [&"move_left", &"move_right", &"move_forward", &"move_back"]
var _take := {}  # {seed, player: [xf, facing, health], enemies: [[script, name, xf, health]], frames: [[axes..., bits]]}
var _recording := false
var _replay := -1  # frame being played, -1 = not
var _status: Label
var meter: Control
var _help: Label


func _ready() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 6
	add_child(layer)
	meter = METER.new()
	layer.add_child(meter)
	_help = Label.new()
	_help.text = "COMBAT LAB   1 dummy  2 shield  3 armoured  4 Wolfos  5 two Wolfos  6 shield Wolfos  Bksp clear  7 take  8 replay  9 save  ` meter"
	_help.position = Vector2(24, 84)  # (under the hearts)
	_help.add_theme_font_size_override(&"font_size", 22)
	_help.add_theme_color_override(&"font_color", Color(0.95, 0.9, 0.75))
	_help.add_theme_color_override(&"font_shadow_color", Color(0, 0, 0, 0.8))
	layer.add_child(_help)
	_status = Label.new()
	_status.position = Vector2(24, 112)
	_status.add_theme_font_size_override(&"font_size", 20)
	_status.add_theme_color_override(&"font_color", Color(1.0, 0.6, 0.5))
	_status.add_theme_color_override(&"font_shadow_color", Color(0, 0, 0, 0.8))
	layer.add_child(_status)
	process_physics_priority = -10  # (replayed input set before Aspect reads it)


func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	match k.physical_keycode:
		KEY_1:
			_dummy("Dummy", false, false)
		KEY_2:
			_dummy("Shield dummy", true, false)
		KEY_3:
			_dummy("Armoured dummy", false, true)
		KEY_4:
			_wolfos(1)
		KEY_5:
			_wolfos(2)
		KEY_6:
			_shield_wolfos()
		KEY_BACKSPACE:
			clear()
		KEY_QUOTELEFT:
			meter.visible = not meter.visible
		KEY_7:
			start_take()
		KEY_8:
			replay()
		KEY_9:
			save_take()


## Where a new enemy goes: 4 m ahead of Aspect (on the floor), spread sideways for each one
## already there.
func _spot(i: int) -> Vector3:
	var p := ZoneManager.player as Node3D
	var at := Vector3(0, 0, 0)
	var f := Vector3.FORWARD
	if p:
		f = -p.global_basis.z
		var face = p.get(&"facing")
		if face is Vector3 and (face as Vector3).length() > 0.1:
			f = face
		f.y = 0.0
		f = f.normalized()
		at = p.global_position + f * 4.0
	var side := f.cross(Vector3.UP).normalized()
	at += side * (float(i % 3) - 1.0) * 2.2 * (1.0 if i > 0 else 0.0)
	return at


func _place(n: Node3D, i: int) -> void:
	var at := _spot(i)
	add_child(n)
	n.global_position = at + Vector3.UP * 0.1
	var p := ZoneManager.player as Node3D
	if p:
		n.look_at(Vector3(p.global_position.x, n.global_position.y, p.global_position.z), Vector3.UP, true)
	spawned.append(n)


func _alive() -> int:
	spawned = spawned.filter(func(n): return is_instance_valid(n))
	return spawned.size()


func _dummy(title: String, shield: bool, armored: bool) -> void:
	var d = DUMMY.new()
	d.name = title
	d.shield = shield
	d.armored = armored
	_place(d, _alive())


func _wolfos(count: int) -> void:
	for i in count:
		var w: Node3D = WOLFOS.new()
		w.name = "Wolfos"
		_place(w, _alive())


func _shield_wolfos() -> void:
	var w: Node3D = SHIELD_WOLFOS.new()
	w.name = "Shield Wolfos"
	_place(w, _alive())


func start_take() -> void:
	var p := ZoneManager.player as Actor
	if p == null:
		return
	_replay = -1
	_release_all()
	var sd := randi()
	seed(sd)
	_take = {"seed": sd, "player": [p.global_transform, p.facing, p.health], "enemies": [], "frames": []}
	for n in spawned:
		if is_instance_valid(n) and not (n as Actor).is_dead():
			_take.enemies.append([(n.get_script() as Script).resource_path, String(n.name), n.global_transform, (n as Actor).health])
	_recording = true


func replay() -> void:
	if _take.is_empty() or _take.frames.is_empty():
		return
	_recording = false
	var p := ZoneManager.player as Actor
	clear()
	p.global_transform = _take.player[0]
	p.facing = _take.player[1]
	p.health = _take.player[2]
	p.velocity = Vector3.ZERO
	for e in _take.enemies:
		var n: Node3D = load(e[0]).new()
		n.name = e[1]
		add_child(n)
		n.global_transform = e[2]
		(n as Actor).health = e[3]
		spawned.append(n)
	seed(int(_take.seed))
	_replay = 0


func save_take() -> void:
	if _take.is_empty():
		return
	var out := _take.duplicate(true)
	out.player = [var_to_str(_take.player[0]), var_to_str(_take.player[1]), _take.player[2]]
	out.enemies = _take.enemies.map(func(e): return [e[0], e[1], var_to_str(e[2]), e[3]])
	var f := FileAccess.open("user://combat_lab_take.json", FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(out))
		print("combat lab: take saved to ", ProjectSettings.globalize_path("user://combat_lab_take.json"), " (%d frames)" % _take.frames.size())


func _physics_process(_delta: float) -> void:
	if _recording:
		var fr := []
		for a in TAKE_AXES:
			fr.append(snappedf(Input.get_action_raw_strength(a), 0.001))
		var bits := 0
		for i in TAKE_ACTIONS.size():
			if Input.is_action_pressed(TAKE_ACTIONS[i]):
				bits |= 1 << i
		fr.append(bits)
		_take.frames.append(fr)
		_status.text = "● TAKE  %.1f s" % (_take.frames.size() / 60.0)
	elif _replay >= 0:
		if _replay >= _take.frames.size():
			_replay = -1
			_release_all()
			_status.text = "replay done (8 again, 7 a new take)"
			return
		var fr: Array = _take.frames[_replay]
		for i in TAKE_AXES.size():
			if float(fr[i]) > 0.0:
				Input.action_press(TAKE_AXES[i], float(fr[i]))
			else:
				Input.action_release(TAKE_AXES[i])
		for i in TAKE_ACTIONS.size():
			if int(fr[4]) & (1 << i):
				if not Input.is_action_pressed(TAKE_ACTIONS[i]):
					Input.action_press(TAKE_ACTIONS[i])
			else:
				Input.action_release(TAKE_ACTIONS[i])
		_status.text = "▶ REPLAY  %.1f / %.1f s" % [_replay / 60.0, _take.frames.size() / 60.0]
		_replay += 1
	elif _status:
		_status.text = ""


func _release_all() -> void:
	for a in TAKE_AXES + TAKE_ACTIONS:
		Input.action_release(a)


func clear() -> void:
	for n in spawned:
		if is_instance_valid(n):
			n.queue_free()
	spawned.clear()
