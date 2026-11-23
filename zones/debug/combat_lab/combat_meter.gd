extends Control
## The combat lab's frame meter (fighting-game style): one column per physics frame, the last
## FRAMES of them, a row for Aspect and one for the focused enemy (the locked target, else the
## nearest), each frame coloured by what that actor was doing:
##   grey idle / dark grey moving   orange wind-up   red active   blue recovery
##   green roll   pale green invincible   cyan guarding   purple hurt / reeling
##   white parry window (then pale blue: the swipe's late part)   gold stunned
##   yellow top line: hitstop
## Ticks above Aspect's row: the presses (A attack, R roll, G guard). Under the rows: the last
## finished attack of each - frames of wind-up / active / recovery - and the roll's i-frames.

const FRAMES := 150
const CELL := Vector2(6, 22)
const C_IDLE := Color(0.32, 0.32, 0.34)
const C_MOVE := Color(0.22, 0.22, 0.24)
const C_WIND := Color(0.95, 0.6, 0.15)
const C_ACTIVE := Color(0.95, 0.18, 0.15)
const C_RECOVER := Color(0.25, 0.45, 0.95)
const C_ROLL := Color(0.25, 0.75, 0.35)
const C_INV := Color(0.7, 1.0, 0.7)
const C_GUARD := Color(0.2, 0.85, 0.9)
const C_HURT := Color(0.7, 0.3, 0.85)
const C_DEAD := Color(0.05, 0.05, 0.05)
const C_HITSTOP := Color(1.0, 0.9, 0.2)
const C_PARRY := Color(0.95, 1.0, 0.98)
const C_SWIPE := Color(0.55, 0.7, 0.8)
const C_STUN := Color(0.85, 0.7, 0.2)
const C_ONTIME := Color(0.4, 1.0, 0.5)
const C_EARLY := Color(1.0, 0.85, 0.3)
const C_LATE := Color(1.0, 0.35, 0.3)

var _rows := [[], []]  # per row: [[colour, hitstop], ...]
var _ticks := []  # [frame index from the end, letter]
var _frame := 0
var _focus: Actor
var _cur := [{}, {}]  # per row: the attack being counted {wind, active, recover, name}
var _last := ["", ""]  # per row: the last attack's frame data, as text
var _inv_run := 0
## Parry timing: the last guard press (frame) and the enemy's last blow starting (frame), and
## the verdict text / colour of the last press.
var _guard_press := -1000
var _blow_start := -1000
var _was_active := false
var _parry_text := ""
var _parry_col := Color.WHITE
var _inv_last := 0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	process_mode = Node.PROCESS_MODE_ALWAYS


func _physics_process(_delta: float) -> void:
	var p := ZoneManager.player as Actor
	if p == null:
		return
	_focus = _pick_focus(p)
	_frame += 1
	for row in 2:
		var a: Actor = p if row == 0 else _focus
		_rows[row].append(_sample(a, row))
		if _rows[row].size() > FRAMES:
			_rows[row].pop_front()
	for spec in [[&"attack", "A"], [&"roll", "R"], [&"guard", "G"]]:
		if InputMap.has_action(spec[0]) and Input.is_action_just_pressed(spec[0]):
			_ticks.append([_frame, spec[1]])
			if spec[0] == &"guard":
				_guard_press = _frame
				# (pressed after the blow started: late)
				if _frame - _blow_start <= 30:
					_verdict(_blow_start - _frame)
	if p.has_meta(&"debug_parry_press"):
		# (a scripted press: the probes)
		p.remove_meta(&"debug_parry_press")
		_ticks.append([_frame, "G"])
		_guard_press = _frame
		if _frame - _blow_start <= 30:
			_verdict(_blow_start - _frame)
	# the focused enemy's blow starting (its active window opening)
	var fa := _focus.state_of(Actor.ACTION) if _focus and is_instance_valid(_focus) else null
	var active := fa is AttackState and (fa as AttackState).in_window(&"active")
	if active and not _was_active:
		_blow_start = _frame
		if _frame - _guard_press <= 30:
			_verdict(_frame - _guard_press)
	_was_active = active
	_ticks = _ticks.filter(func(t): return _frame - int(t[0]) < FRAMES)
	# the roll's invincible run
	if p.has_meta(&"invulnerable"):
		_inv_run += 1
	elif _inv_run > 0:
		_inv_last = _inv_run
		_inv_run = 0
	queue_redraw()


## `d`: frames from the guard press to the blow starting (< 0: the press came after it).
## Inside the parry window: on time; more: early; less than 0: late.
func _verdict(d: int) -> void:
	var w := int(round(CombatTuning.shared().parry_window * 60.0))
	if d < 0:
		_parry_text = "parry LATE by %d f" % -d
		_parry_col = C_LATE
	elif d > w:
		_parry_text = "parry EARLY by %d f (window %d f)" % [d - w, w]
		_parry_col = C_EARLY
	else:
		_parry_text = "parry ON TIME (%d f before the blow, window %d f)" % [d, w]
		_parry_col = C_ONTIME
	for t in _ticks:
		if int(t[0]) == _guard_press:
			t.resize(3)
			t[2] = _parry_col


## The locked target's actor, else the nearest living enemy.
func _pick_focus(p: Actor) -> Actor:
	var lock = p.get(&"lock")
	if lock and lock.get(&"target"):
		var n: Node = lock.target
		while n and not n is Actor:
			n = n.get_parent()
		if n:
			return n as Actor
	var best: Actor = null
	var bd := INF
	for a in get_tree().get_nodes_in_group(&"actors"):
		if a == p or not a is Enemy or (a as Actor).is_dead():
			continue
		var d := (a as Node3D).global_position.distance_squared_to(p.global_position)
		if d < bd:
			bd = d
			best = a
	return best


func _sample(a: Actor, row: int) -> Array:
	if a == null or not is_instance_valid(a):
		_count(row, "", "")
		return [Color(0, 0, 0, 0), false]
	var stop := a.in_hitstop()
	if a.is_dead():
		_count(row, "", "")
		return [C_DEAD, stop]
	var act := a.state_of(Actor.ACTION)
	var loco := a.machine(&"Locomotion").current if a.machine(&"Locomotion") else null
	if act is AttackState:
		var at := act as AttackState
		var phase := "active" if at.in_window(&"active") else ("wind" if not at.windows.has(&"active") or at.progress() < at.windows[&"active"].x else "recover")
		_count(row, String(at.name), phase, at.time)
		return [C_ACTIVE if phase == "active" else (C_WIND if phase == "wind" else C_RECOVER), stop]
	_count(row, "", "")
	if act is ParryState:
		return [C_PARRY if (act as ParryState).in_window(&"parry") else C_SWIPE, stop]
	if act and act.has_tag(&"stunned"):
		return [C_STUN, stop]
	if act and act.has_tag(&"reeling"):
		return [C_HURT, stop]
	if a.has_meta(&"invulnerable"):
		return [C_INV, stop]
	if loco is LocoRoll:
		return [C_ROLL, stop]
	if act is GuardState:
		return [C_GUARD, stop]
	var moving := Vector2(a.velocity.x, a.velocity.z).length() > 0.3
	return [C_MOVE if moving else C_IDLE, stop]


## Counts an attack's frames by phase; when it ends, its frame data becomes the row's "last".
func _count(row: int, attack: String, phase: String, t := 0.0) -> void:
	var cur: Dictionary = _cur[row]
	# (the same cut again restarts its time: a new swing, counted on its own)
	if attack != "" and cur.get("name", "") == attack and t >= float(cur.get("t", 0.0)):
		cur[phase] = int(cur.get(phase, 0)) + 1
		cur["t"] = t
		return
	if cur.has("name"):
		_last[row] = "%s  %d wind-up / %d active / %d recovery  (%d f = %.2f s)" % [cur.name, cur.get("wind", 0), cur.get("active", 0), cur.get("recover", 0),
			int(cur.get("wind", 0)) + int(cur.get("active", 0)) + int(cur.get("recover", 0)), (int(cur.get("wind", 0)) + int(cur.get("active", 0)) + int(cur.get("recover", 0))) / 60.0]
	_cur[row] = {"name": attack, phase: 1, "t": t} if attack != "" else {}


func _draw() -> void:
	var font := get_theme_default_font()
	var w := CELL.x * FRAMES
	var origin := Vector2((size.x - w) * 0.5, size.y - 150.0)
	draw_rect(Rect2(origin - Vector2(12, 34), Vector2(w + 24, 150)), Color(0, 0, 0, 0.55))
	var names := ["Aspect", (_focus.name if _focus and is_instance_valid(_focus) else "-")]
	for row in 2:
		var y := origin.y + row * (CELL.y + 6.0)
		var cells: Array = _rows[row]
		var start := FRAMES - cells.size()
		for i in cells.size():
			var c: Color = cells[i][0]
			if c.a <= 0.0:
				continue
			var r := Rect2(origin.x + (start + i) * CELL.x, y, CELL.x - 1.0, CELL.y)
			draw_rect(r, c)
			if cells[i][1]:
				draw_rect(Rect2(r.position, Vector2(r.size.x, 3)), C_HITSTOP)
		draw_string(font, Vector2(origin.x - 8.0 - 80.0, y + 16.0), String(names[row]), HORIZONTAL_ALIGNMENT_RIGHT, 80, 14, Color(0.9, 0.9, 0.85))
	for t in _ticks:
		var x := origin.x + (FRAMES - (_frame - int(t[0])) - 1) * CELL.x
		var tc: Color = t[2] if t.size() > 2 and t[2] is Color else Color.WHITE
		draw_line(Vector2(x + 3, origin.y - 4), Vector2(x + 3, origin.y - 14), tc, 2.0)
		draw_string(font, Vector2(x - 2, origin.y - 18), t[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, tc)
	var ty := origin.y + 2.0 * (CELL.y + 6.0) + 16.0
	draw_string(font, Vector2(origin.x, ty), "Aspect: " + (_last[0] if _last[0] != "" else "-") + ("    roll i-frames %d f" % _inv_last if _inv_last > 0 else ""), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.9, 0.9, 0.85))
	draw_string(font, Vector2(origin.x, ty + 20.0), "%s: %s" % [names[1], _last[1] if _last[1] != "" else "-"], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.9, 0.9, 0.85))
	if _parry_text != "":
		draw_string(font, Vector2(origin.x + w - 330.0, ty), _parry_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, _parry_col)
	var lx := origin.x
	for leg in [["parry", C_PARRY], ["stunned", C_STUN], ["idle", C_IDLE], ["move", C_MOVE], ["wind-up", C_WIND], ["active", C_ACTIVE], ["recovery", C_RECOVER], ["roll", C_ROLL], ["invincible", C_INV], ["guard", C_GUARD], ["hurt", C_HURT], ["hitstop", C_HITSTOP]]:
		draw_rect(Rect2(lx, ty + 32.0, 10, 10), leg[1])
		draw_string(font, Vector2(lx + 14, ty + 42.0), leg[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.85, 0.85, 0.8))
		lx += 14 + font.get_string_size(leg[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 14
