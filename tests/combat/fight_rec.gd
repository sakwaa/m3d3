extends Node
## A recorded lab fight (INJECT for tests/pixel/play_override.tscn, ZONE = the combat lab): a
## simple bot Aspect against one Wolfos - closes in, swings a 3-cut string, rolls away when the
## Wolfos winds up. Frames every 2nd physics frame to OUT/f_####.png; a log line per event.
## ENEMY=shield: the shield Wolfos. SMART=1: rolls away on the Wolfos's tell, waits out its guard. PARRY=1: parries it instead -
## guard pressed PARRY_AT s after the flash (default: the window's middle on the blow). Env: OUT, SECS (default 10).
## Log lines starting TELL: the Wolfos is between its tell flash and its blow.
var p: Actor
var w: Actor
var _f := 0
var _cuts := 0
var _cool := 0.0
var _last := ""
var _pressed_for := -1.0

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OS.get_environment("OUT"))
	for i in 40:
		await get_tree().process_frame
	while Cutscenes.is_playing():
		await get_tree().process_frame
	var lab := get_tree().current_scene.get_node_or_null(^"CombatLab")
	p = ZoneManager.player
	p.scripted = true
	lab.meter.visible = true
	if OS.get_environment("HP") != "":
		p.health = int(OS.get_environment("HP"))  # (HP=1: the death and respawn)
	if OS.get_environment("ENEMY") == "two":
		lab._wolfos(2)
	elif OS.get_environment("ENEMY") == "shield":
		lab._shield_wolfos()
	else:
		lab._wolfos(1)
	w = lab.spawned[0]
	if OS.get_environment("WHP") != "":
		w.health = int(OS.get_environment("WHP"))  # (WHP=1: the kill)
	w.global_position = p.global_position + Vector3(0, 0, -5)
	var secs := float(OS.get_environment("SECS")) if OS.get_environment("SECS") != "" else 10.0
	for i in int(secs * 60):
		await get_tree().physics_frame
		_bot(1.0 / 60.0)
		_log()
		if i % 2 == 0:
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(OS.get_environment("OUT").path_join("f_%04d.png" % _f))
			_f += 1
	get_tree().quit()

func _bot(dt: float) -> void:
	if not is_instance_valid(w) or w.is_dead():
		p.intent.move = Vector3.ZERO
		return
	_cool -= dt
	var to := w.global_position - p.global_position
	to.y = 0
	var d := to.length()
	var brain := w.machine(&"Brain").current
	var wa := w.state_of(Actor.ACTION)
	var winding: bool = wa is AttackState and (wa as AttackState).progress() < (wa as AttackState).windows[&"active"].x
	var telling: bool = brain.name == &"Attack" and float(brain.get(&"_tell")) >= 0.0 and (not brain.get(&"_struck") or winding)
	if brain.name != &"Attack":
		_pressed_for = -1.0  # (a new attack: a new tell)
	if OS.get_environment("PARRY") == "1" and not w.has_tag(&"stunned"):
		var tl := float(brain.get(&"_tell")) if brain.name == &"Attack" else -1.0
		var at := float(OS.get_environment("PARRY_AT")) if OS.get_environment("PARRY_AT") != "" else CombatTuning.shared().tell_flash - CombatTuning.shared().parry_window * 0.5
		if tl >= 0.0 and not _pressed_for == tl and brain.time - tl >= at:
			_pressed_for = tl
			p.intent.move = Vector3.ZERO
			p.facing = Vector3(to.x, 0, to.z).normalized()
			p.intent.press(&"parry")
			p.set_meta(&"debug_parry_press", true)
			_cool = 0.4
			return
		if tl >= 0.0:
			p.intent.move = Vector3.ZERO
			return
	if OS.get_environment("SMART") == "1":
		# reads the fight: rolls away on the tell, punishes the rest, waits out a guard
		if telling and d < 3.5 and _cool <= 0.3 and not p.machine(&"Locomotion").current is LocoRoll:
			var away2 := -to.normalized()
			p.intent.move = away2
			p.intent.press(&"roll")
			_cool = 0.6
			return
		if wa is GuardState and _cool <= 0.0:
			p.intent.move = Vector3.ZERO
			return
	if wa is AttackState and (wa as AttackState).progress() < 0.35 and d < 3.5 and _cool <= 0.0:
		var away := -to.normalized()
		p.intent.move = away
		p.intent.press(&"roll")
		_cool = 0.6
		return
	if _cool > 0.0:
		return
	if d > 1.7:
		var n := to.normalized()
		p.intent.move = n
	else:
		p.intent.move = Vector3.ZERO
		p.facing = Vector3(to.x, 0, to.z).normalized()
		p.intent.press(&"attack")
		_cuts += 1
		_cool = 0.16
		if _cuts % 3 == 0:
			_cool = 1.0

var _claw := {}

func _log() -> void:
	# (every enemy starting a claw: taking turns, ENEMY=two)
	for e in get_tree().get_nodes_in_group(&"actors"):
		if e is Enemy and is_instance_valid(e):
			var a = (e as Actor).state_of(Actor.ACTION)
			var c: bool = a != null and a.name == &"Claw"
			if c and not _claw.get(e, false):
				print("CLAW %s t=%.2f" % [e.get_instance_id() % 1000, Engine.get_physics_frames() / 60.0])
			_claw[e] = c
	var tl = w.machine(&"Brain").current.get(&"_tell") if is_instance_valid(w) else null
	if p.is_dead() or p.health <= 0:
		pass
	var s := ("TELL " if tl != null and float(tl) >= 0.0 else "") + "%s/%s P%d | %s/%s W%d d=%.1f" % [p.state_of(Actor.ACTION).name, p.machine(&"Locomotion").current.name, p.health,
		w.state_of(Actor.ACTION).name if is_instance_valid(w) else "-", w.machine(&"Brain").current.name if is_instance_valid(w) else "-", w.health if is_instance_valid(w) else 0,
		(w.global_position - p.global_position).length() if is_instance_valid(w) else 0.0]
	var key := s.split(" d=")[0]
	if key != _last:
		print("t=%.2f %s" % [Engine.get_physics_frames() / 60.0, s])
		_last = key
