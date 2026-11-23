extends Node3D
## The combat lab's tools (zones/debug: never exported). Keys:
##   1 dummy   2 shield dummy   3 armoured dummy   4 Wolfos   5 two Wolfos   6 shield Wolfos
##   Backspace clear
##   ` (backquote) the frame meter on / off
## Enemies are placed in the yard ahead of Aspect. The frame meter (CombatMeter) shows Aspect's
## and the focused enemy's (the locked target, else the nearest) last 2.5 s frame by frame.
## Numbers: game/actors/combat_tuning.tres (live). Spec: references/combat/combat_spec.md.

const WOLFOS := preload("res://game/actors/enemies/wolfos/wolfos.gd")
const SHIELD_WOLFOS := preload("res://game/actors/enemies/wolfos/shield_wolfos.gd")
const DUMMY := preload("res://tests/targeting/combat_dummy.gd")
const METER := preload("res://zones/debug/combat_lab/combat_meter.gd")

var spawned: Array[Node3D] = []
var meter: Control
var _help: Label


func _ready() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 6
	add_child(layer)
	meter = METER.new()
	layer.add_child(meter)
	_help = Label.new()
	_help.text = "COMBAT LAB   1 dummy  2 shield  3 armoured  4 Wolfos  5 two Wolfos  6 shield Wolfos  Bksp clear  ` meter"
	_help.position = Vector2(24, 84)  # (under the hearts)
	_help.add_theme_font_size_override(&"font_size", 22)
	_help.add_theme_color_override(&"font_color", Color(0.95, 0.9, 0.75))
	_help.add_theme_color_override(&"font_shadow_color", Color(0, 0, 0, 0.8))
	layer.add_child(_help)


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


func clear() -> void:
	for n in spawned:
		if is_instance_valid(n):
			n.queue_free()
	spawned.clear()
