class_name DayNightSun
extends DirectionalLight3D
## Drives a directional light from GameState.time_of_day: sun arc by day, dim moon by night.
## Also sets the `n64_world_tint` shader global, so levels with single-bake vertex
## lighting (which ignore scene lights) still warm up at dusk and cool down at night.
## With a project LightingSchedule, the sun's colour / energy follow its keys, so actors
## are lit to match Baked Timed levels.

@export var day_energy := 1.2
@export var night_energy := 0.15
@export var day_color := Color(1.0, 0.96, 0.88)
@export var dusk_color := Color(1.0, 0.6, 0.35)
@export var night_color := Color(0.45, 0.55, 0.9)
@export var world_day := Color.WHITE
@export var world_dusk := Color(1.0, 0.78, 0.6)
@export var world_night := Color(0.32, 0.38, 0.62)


func _process(_delta: float) -> void:
	var t: float = GameState.time_of_day / 24.0
	var height := sin((t - 0.25) * TAU)  # 1 at noon, -1 at midnight
	var world := world_tint(GameState.time_of_day, world_day, world_dusk, world_night)
	if height >= 0.0:
		rotation.x = -(t - 0.25) * TAU
		light_energy = lerpf(night_energy, day_energy, clampf(height * 3.0, 0.0, 1.0))
		light_color = dusk_color.lerp(day_color, clampf(height * 2.5, 0.0, 1.0))
	else:
		rotation.x = -(t - 0.75) * TAU
		light_energy = night_energy
		light_color = night_color
	# Never lower than the level's bake lifts it (LevelData.light_min_sun_elevation), so
	# real-time shadows (actors) match the baked ones instead of stretching at dusk / night.
	var lift := deg_to_rad(_min_elevation())
	if lift > 0.0:
		rotation.x = -clampf(fposmod(-rotation.x, TAU), lift, PI - lift)
	if GameState.lighting_schedule:
		var sun: Array = GameState.lighting_schedule.sun_at(GameState.time_of_day)
		light_color = sun[0]
		light_energy = sun[1]
	# Weather (overcast, storm) dims the sun / moon.
	light_energy *= GameState.weather_now.get("sun_strength", 1.0)
	PixelArt.world_tint = world
	if PixelArt.active():
		# (pixel art: the scene lit as at noon - live lights too - so tones and the palette
		# match at every hour; the hour is the stage's single tint after its palette)
		t = 0.5
		rotation.x = -(t - 0.25) * TAU
		if GameState.lighting_schedule:
			var noon: Array = GameState.lighting_schedule.sun_at(12.0)
			light_color = noon[0]
			light_energy = noon[1]
		else:
			light_color = day_color
			light_energy = day_energy
	# (pixel art: the scene drawn at noon colour - the stage tints it once, after its palette)
	RenderingServer.global_shader_parameter_set(&"n64_world_tint", Color.WHITE if PixelArt.active() else world)  # (the pixel-art stage's time of day; globals can't be read back at run time)


var _lift_root: Node


func _min_elevation() -> float:
	if not is_instance_valid(_lift_root) or not _lift_root.is_inside_tree():
		_lift_root = get_tree().get_first_node_in_group(&"level_root")
	var data: Resource = _lift_root.get(&"data") if _lift_root else null
	var deg = data.get(&"light_min_sun_elevation") if data else null
	return deg if deg != null else 0.0


## The n64_world_tint at `hour` (also the editor's preview hour: level tools / Paint).
static func world_tint(hour: float, day: Color, dusk: Color, night: Color) -> Color:
	var height := sin((fposmod(hour, 24.0) / 24.0 - 0.25) * TAU)
	if height >= 0.0:
		return dusk.lerp(day, clampf(height * 2.5, 0.0, 1.0))
	return dusk.lerp(night, clampf(-height * 4.0, 0.0, 1.0))
