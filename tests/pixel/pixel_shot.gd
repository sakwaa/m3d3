extends Node
## Pixel-art proof of concept renders through the real game camera (CameraDirector's
## orthographic pixel camera, project n64/pixel_art/*): loads ZONE, puts the player at each
## SPOTS entry "x,z[,step]" (yaw snap steps from the start angle), lets the camera settle,
## and saves OUT/px_<n>.png. WEATHER / HOUR as tests/zones/shot.gd; EDGES=1 shows the
## outline (red) and lip highlight (yellow) pixels; RAW=1 turns the pixel stage off (the same
## camera, plain colour) for comparison; HIDE_HUD=1 hides the debug HUD; NO_TUFTS=1 hides
## grass tufts and scatter cut-outs (MultiMeshes). AUTO_SPOTS=n (no SPOTS): n places on the
## zone's walkable ground, spread out, each at a different yaw step. YAW_STEPS=n: the camera's
## snap steps round for this run; HIDE_PLAYER=1 hides the player's model. LINES=n renders at
## n lines; PLAIN=1 samples textures as the 3D look does (with RAW=1: the plain 3D view).
## GREY=1: untextured, colourless (form, light and edges only). NPCS="dx,dz,character;...":
## townspeople standing round the player at each spot.
##   godot --path . --resolution 1280x960 tests/pixel/pixel_shot.tscn SPOTS="0,-120;30,-80,2" OUT=dir

func _ready() -> void:
	var path := OS.get_environment("ZONE") if OS.get_environment("ZONE") != "" else "res://zones/forest/forest_citadel.tscn"
	if OS.get_environment("PROJECT_SET") != "":
		# PROJECT_SET="n64/pixel_art/anim_fps=1;...": project settings, this run only.
		for kv in OS.get_environment("PROJECT_SET").split(";", false):
			var two := kv.split("=")
			ProjectSettings.set_setting(two[0], str_to_var(two[1]))
	# PX_RESOLVE=n: render pixels per pixel-art pixel this run (1: rendered at the pixel size - no
	# coverage-majority resolve); MSAA=0/2/4: the viewport's MSAA this run.
	var rs0 := get_node_or_null(^"/root/RenderScale")
	if OS.get_environment("PX_RESOLVE") != "" and rs0:
		var vo0 = rs0.call(&"video_out")
		if vo0 and vo0.get(&"pixel_art"):
			vo0.pixel_art.resolve = int(OS.get_environment("PX_RESOLVE"))
	# PX_SET="outline=0.0;highlight=0.0": PixelArt properties this run.
	if OS.get_environment("PX_SET") != "" and rs0:
		var vo1 = rs0.call(&"video_out")
		if vo1 and vo1.get(&"pixel_art"):
			for kv in OS.get_environment("PX_SET").split(";", false):
				var two := kv.split("=")
				vo1.pixel_art.set(two[0], str_to_var(two[1]))
	# TAPE=res://game/looks/tape_studio.tres[;prop=value;…]: the video tape look over the pixel
	# stage this run (lens defocus, bloom...), any of its settings overridden.
	if OS.get_environment("TAPE") != "" and rs0:
		var vo2 = rs0.call(&"video_out")
		if vo2:
			var parts := OS.get_environment("TAPE").split(";")
			var tp: Resource = (load(parts[0]) as Resource).duplicate()
			for kv in parts.slice(1):
				var pr := kv.split("=")
				tp.set(StringName(pr[0]), type_convert(float(pr[1]), typeof(tp.get(StringName(pr[0])))))
			vo2.set(&"tape", tp)
	# INJECT=path.gd: a probe script added to the tree this run (it reads what it likes)
	if OS.get_environment("INJECT") != "":
		get_tree().root.add_child.call_deferred((load(OS.get_environment("INJECT")) as GDScript).new())
	if OS.get_environment("MSAA") != "":
		get_viewport().msaa_3d = {"0": Viewport.MSAA_DISABLED, "2": Viewport.MSAA_2X, "4": Viewport.MSAA_4X}.get(OS.get_environment("MSAA"), Viewport.MSAA_2X)
		get_viewport().set_meta(&"msaa_forced", true)
	if rs0 and (OS.get_environment("PX_RESOLVE") != "" or OS.get_environment("MSAA") != ""):
		rs0.call(&"_apply")
	if OS.get_environment("LINES") != "":
		# LINES=n: the render's lines for this run (with RAW=1, the window's height: no pixels).
		ProjectSettings.set_setting("n64/render/target_lines", int(OS.get_environment("LINES")))
	if OS.get_environment("PLAIN") != "":
		# PLAIN=1: textures sampled as the 3D look does (no flat pixel-art sampling or sharp filter).
		ProjectSettings.set_setting("n64/pixel_art/flat_texture", 0.0)
		ProjectSettings.set_setting("n64/pixel_art/sharp_filter", false)
	if OS.get_environment("PITCH") != "":
		# PITCH=30: the camera's tilt in degrees, this run only (30 = 2:1 lines at 45 degrees).
		ProjectSettings.set_setting("n64/pixel_art/pitch", float(OS.get_environment("PITCH")))
	if OS.get_environment("VIEW_HEIGHT") != "":
		# VIEW_HEIGHT=15: the camera's framing in metres (n64/pixel_art/view_height), this run only.
		ProjectSettings.set_setting("n64/pixel_art/view_height", float(OS.get_environment("VIEW_HEIGHT")))
	if OS.get_environment("YAW_STEPS") != "":
		# YAW_STEPS=16: the camera's snap steps round (22.5 degrees each), this run only.
		ProjectSettings.set_setting("n64/pixel_art/yaw_steps", int(OS.get_environment("YAW_STEPS")))
	var zone: Node = (load(path) as PackedScene).instantiate()
	zone.set(&"intro", false)
	if OS.get_environment("VISTA") != "":
		# VISTA=0.1: an arrival vista (Zone.vista_*) held at this progress (0 looking out, 1 on the player)
		CameraDirector.vista_hold = float(OS.get_environment("VISTA"))
	else:
		zone.set(&"vista_time", 0.0)  # (no arrival vista: the shots on the player)
	if OS.get_environment("ZONE_SET") != "":
		# ZONE_SET="pixel_yaw=180;pixel_pitch=30": the zone's own settings, this run only
		for kv in OS.get_environment("ZONE_SET").split(";", false):
			var two := kv.split("=")
			zone.set(StringName(two[0]), str_to_var(two[1]))
	if OS.get_environment("ZONE_VIEW") != "":
		# ZONE_VIEW=m: the zone's own pixel-camera view height, this run only (rooms built for it)
		zone.set(&"pixel_view_height", float(OS.get_environment("ZONE_VIEW")))
	if OS.get_environment("NOFOG") != "":
		zone.set(&"fog", null)
	if OS.get_environment("LEVEL_OVERRIDE") != "":
		for lr in zone.find_children("*", "Node3D", true, false):
			if lr is LevelRoot:
				lr.set(&"data", ResourceLoader.load(OS.get_environment("LEVEL_OVERRIDE"), "", ResourceLoader.CACHE_MODE_IGNORE))
				break
	if OS.get_environment("LEVEL_SET") != "":
		# LEVEL_SET="pixel_outline=0.3,pixel_cap_lift=1.1": the zone's LevelData fields, this run only.
		for lr in zone.find_children("*", "Node3D", true, false):
			if lr is LevelRoot and lr.data:
				for kv in OS.get_environment("LEVEL_SET").split(","):
					var two := kv.split("=")
					if two.size() == 2:
						lr.data.set(StringName(two[0]), str_to_var(two[1]))
	if OS.get_environment("SHIPPED") != "":
		# SHIPPED=1: pixel-room LevelRoots replaced as the export does (n64_export_plugin:
		# a plain Node3D holding the room's PixelRoomView and the build's collision) - the
		# shipped game's level, run here (the export plugin can't be made outside the editor).
		for r in zone.find_children("*", "Node3D", true, false):
			if not (r is LevelRoot and r.data and r.data.pixel_mode):
				continue
			var out := Node3D.new()
			out.name = r.name
			out.transform = r.transform
			var room = load("res://addons/n64_level_tools/pixel/pixel_room.gd").attach(r)
			var view = room.call(&"to_view")
			r.remove_child(room)
			room.free()
			out.add_child(view)
			var c: Array = r.data.baked_collision_set()
			for body in Surface.build_bodies(c[0].map(func(shape): return shape.duplicate()), c[1]):
				out.add_child(body)
			for child in r.get_children():
				r.remove_child(child)
				out.add_child(child)
			var parent: Node = r.get_parent()
			var at := r.get_index()
			parent.remove_child(r)
			parent.add_child(out)
			parent.move_child(out, at)
			r.free()
		print("PIXEL shipped views: ", zone.find_children("*", "PixelRoomView", true, false).size(),
			" builders: ", zone.find_children("*", "PixelRoom", true, false).size())
	get_tree().root.add_child.call_deferred(zone)
	await get_tree().process_frame
	await get_tree().process_frame
	get_tree().current_scene = zone
	ZoneManager._adopt_current_scene(&"")
	GameState.set_time(float(OS.get_environment("HOUR")) if OS.get_environment("HOUR") != "" else 14.0)
	GameState.set_weather(StringName(OS.get_environment("WEATHER")) if OS.get_environment("WEATHER") != "" else &"sunny", 0.0)
	var vo := RenderScale.video_out()
	var px = vo.get(&"pixel_art") if vo else null
	if px and OS.get_environment("PALETTE") != "":
		# PALETTE=default (the preset's) or /abs/palette.png: final colours mapped to it.
		ProjectSettings.set_setting("n64/pixel_art/use_palette", true)
		if OS.get_environment("PALETTE") != "default":
			px.palette = ImageTexture.create_from_image(Image.load_from_file(OS.get_environment("PALETTE")))
	if px and OS.get_environment("PX_SET") != "":
		# PX_SET="cleanup=0,bands=0": PixelArt settings, this run only.
		for kv in OS.get_environment("PX_SET").split(","):
			var two := kv.split("=")
			if two.size() == 2:
				px.set(StringName(two[0]), str_to_var(two[1]))
	if px and OS.get_environment("EDGES") != "":
		px.show_edges = true
	if OS.get_environment("NOTINT") != "":
		PixelArt.no_time_tint = true
	if vo and OS.get_environment("SEAM") != "":
		vo.set(&"seam_dirt", float(OS.get_environment("SEAM")))
	if px and OS.get_environment("STABDBG") != "":
		px.show_stabilise = true
	if px and OS.get_environment("THIN") != "":
		px.thin_rescue = OS.get_environment("THIN") == "1"
	if px and OS.get_environment("STAB") != "":
		px.stabilise_frames = int(OS.get_environment("STAB"))
	if px and OS.get_environment("NOPAL") != "":
		px.palette = null
	if px and OS.get_environment("BEVEL") != "":
		px.bevel = float(OS.get_environment("BEVEL"))
	if px and OS.get_environment("NOBANDS") != "":
		px.bands = 0
	if OS.get_environment("GREY") != "":
		# GREY=1: no textures or colour - every surface a flat light grey under its light, and
		# the pixel stage's colour (saturation, warm / cool shifts, palette) off: form only.
		RenderingServer.global_shader_parameter_set(&"n64_debug_baked", 1.0)
		if px:
			px.saturation = 0.0
			px.shadow_amount = 0.0
			px.highlight_shift = 0.0
			px.palette = null
	if vo and OS.get_environment("CODES") != "":
		vo.set(&"pixel_art_debug_codes", true)  # (CODES=1: each block's winning surface)
	if vo and OS.get_environment("RAW") != "":
		vo.set(&"pixel_art", null)
	if OS.get_environment("RAW") != "" or OS.get_environment("LINES") != "" or OS.get_environment("PROJECT_SET") != "":
		# (the render scale again: RenderScale worked it out at start-up, before LINES and
		# with the pixel stage's resolve)
		var rs := get_node_or_null(^"/root/RenderScale")
		if rs:
			rs.call(&"_apply")
	if OS.get_environment("DIORAMA") != "":
		# DIORAMA=1: the level as a floating diorama - dark backdrop (no sky, fog or far
		# ground), a soft vignette over the picture.
		for we in get_tree().root.find_children("*", "WorldEnvironment", true, false):
			var env := (we as WorldEnvironment).environment.duplicate() as Environment
			env.background_mode = Environment.BG_COLOR
			env.background_color = Color(0.07, 0.09, 0.14)
			env.fog_enabled = false
			env.volumetric_fog_enabled = false
			(we as WorldEnvironment).environment = env
			(we as Node).set_process(false)
		for n in get_tree().root.find_children("*", "GeometryInstance3D", true, false):
			var lr = n
			while lr and not (lr is LevelRoot or lr is PixelRoomView):
				lr = lr.get_parent()
			var pl = ZoneManager.player
			if lr == null and not (pl and (pl == n or (pl as Node).is_ancestor_of(n))):
				(n as GeometryInstance3D).visible = false
		var vig := CanvasLayer.new()
		vig.layer = 5
		var rect := ColorRect.new()
		rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var sm := ShaderMaterial.new()
		sm.shader = Shader.new()
		sm.shader.code = "shader_type canvas_item;\nvoid fragment() { vec2 d = (UV - 0.5) * vec2(1.25, 1.0); COLOR = vec4(0.02, 0.03, 0.06, smoothstep(0.32, 0.78, length(d)) * 0.75); }"
		rect.material = sm
		vig.add_child(rect)
		get_tree().root.add_child(vig)
	if OS.get_environment("VOID") != "":
		# VOID=1: a black void - plain black background, no sky, fog or weather drawn.
		for we in get_tree().root.find_children("*", "WorldEnvironment", true, false):
			var env := (we as WorldEnvironment).environment.duplicate() as Environment
			env.background_mode = Environment.BG_COLOR
			env.background_color = Color.BLACK
			env.fog_enabled = false
			env.volumetric_fog_enabled = false
			(we as WorldEnvironment).environment = env
			(we as Node).set_process(false)
		for n in get_tree().root.find_children("*", "GeometryInstance3D", true, false):
			if not (n.get_parent() is LevelRoot or n.get_parent().get_parent() is LevelRoot) and not n.is_in_group(&"player"):
				var lr = n
				while lr and not (lr is LevelRoot or lr is PixelRoomView):
					lr = lr.get_parent()
				if lr == null:
					(n as GeometryInstance3D).visible = false
	var p := ZoneManager.player
	p.scripted = true
	p.intent.clear()
	var space := (p as Node3D).get_world_3d().direct_space_state
	var spots := OS.get_environment("SPOTS").split(";", false)
	if spots.is_empty() and OS.get_environment("AUTO_SPOTS") != "":
		spots = _auto_spots(space, int(OS.get_environment("AUTO_SPOTS")), p.get_rid(), (p as Node3D).global_position)
		print("PIXEL auto spots ", spots)
	if spots.is_empty():
		spots = PackedStringArray(["0,-120"])
	var out := OS.get_environment("OUT")
	# Shadow audit: DEBUG_BAKED=1 the level as grey under its baked light; NOLOCK=1 the baked
	# light as the N64 look shows it (the hour's keys, no steps); HOUR picks the keys.
	if OS.get_environment("DEBUG_BAKED") != "":
		RenderingServer.global_shader_parameter_set(&"n64_debug_baked", 1.0)
	if OS.get_environment("NOLOCK") != "":
		PixelArt.audit_unlocked = true
	if OS.get_environment("WATER_SET") != "":
		# WATER_SET="wobble=0,glints=0": pixel-water settings, this run only.
		for mi in get_tree().root.find_children("*", "MeshInstance3D", true, false):
			var m := (mi as MeshInstance3D).material_override as ShaderMaterial
			if m and m.shader and m.shader.resource_path.ends_with("pixel_water.gdshader"):
				for kv in OS.get_environment("WATER_SET").split(","):
					var two := kv.split("=")
					m.set_shader_parameter(StringName(two[0]), str_to_var(two[1]))
	if OS.get_environment("FLASH") != "":
		# FLASH=0..1: a lightning flash held (DynamicSky stopped from clearing it).
		for ds in get_tree().root.find_children("*", "WorldEnvironment", true, false):
			(ds as Node).set_process(false)
		PixelArt.flash = float(OS.get_environment("FLASH"))
		RenderingServer.global_shader_parameter_set(&"n64_pixel_flash", float(OS.get_environment("FLASH")))
	if OS.get_environment("SHARP") == "0":
		ProjectSettings.set_setting("n64/pixel_art/sharp_filter", false)
	if OS.get_environment("TIMELAPSE") != "" or OS.get_environment("SPIN") != "":
		await _video(p, out)
		get_tree().quit()
		return
	if OS.get_environment("MOTION") != "":
		await _motion(p, space, out)
		get_tree().quit()
		return
	var k := 0
	for spot in spots:
		var v := spot.split_floats(",")
		# (a 4th number: look for the floor from 1.5 m over that height down - a cave under the ground)
		var q := PhysicsRayQueryParameters3D.create(Vector3(v[0], v[3] + 1.5 if v.size() > 3 else 300.0, v[1]), Vector3(v[0], -60.0, v[1]))
		q.exclude = [p.get_rid()]
		var hit := space.intersect_ray(q)
		var y: float = hit.position.y if not hit.is_empty() else 0.0
		p.teleport(Transform3D(Basis.IDENTITY, Vector3(v[0], y + 0.3, v[1])))
		if OS.get_environment("NPCS") != "":
			# NPCS="dx,dz,character[,style];...": townspeople standing round the player (offsets; a style
			# from char_styles - "townsfolk:sumo" - faces them to the camera)
			for n in get_tree().get_nodes_in_group(&"pixel_shot_npc"):
				n.queue_free()
			for e in OS.get_environment("NPCS").split(";", false):
				var f := e.split(",")
				var npc := Npc.new()
				npc.character = StringName(f[2]) if f.size() > 2 else &""
				npc.add_to_group(&"pixel_shot_npc")
				# (placed before it enters: an NPC takes where it starts as its goal)
				var host := p.get_parent()
				var at := Vector3(v[0] + float(f[0]), y + 0.05, v[1] + float(f[1]))
				# (each on the ground under its own spot - terraces differ)
				var nq := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 6.0, at - Vector3.UP * 20.0)
				nq.exclude = [p.get_rid()]
				var nh := space.intersect_ray(nq)
				if not nh.is_empty():
					at.y = float(nh.position.y) + 0.05
				npc.position = (host as Node3D).global_transform.affine_inverse() * at if host is Node3D else at
				npc.rotation.y = float(k + e.length()) * 1.3
				if f.size() > 3:
					# (a 4th field: a char_styles style - "townsfolk:sumo" - facing the camera)
					npc.set_meta(&"shot_style", f[3])
					npc.rotation.y = 0.0
					# (a 5th field: facing, degrees round from the camera - 0 toward it)
					var fa := deg_to_rad(float(f[4])) if f.size() > 4 else 0.0
					npc.goal_facing = Vector3(0, 0, -1).rotated(Vector3.UP, fa)
					npc.set_meta(&"shot_facing", npc.goal_facing)
				p.get_parent().add_child(npc)
		var d: CameraDirector = p.director
		if v.size() > 2:
			d.pixel_turn(int(v[2]) - d._px_step)
		for i in 90:
			await get_tree().process_frame
		for n in get_tree().get_nodes_in_group(&"pixel_shot_npc"):
			if n.has_meta(&"shot_style") and not n.has_meta(&"shot_styled"):
				load("res://tests/pixel/char_styles.gd").apply(n, String(n.get_meta(&"shot_style")))
				n.set_meta(&"shot_styled", true)
				n.set(&"facing", n.get_meta(&"shot_facing", Vector3(0, 0, -1)))  # (toward the held camera unless told)
		for i in 6:
			await get_tree().process_frame
		if OS.get_environment("CHAR") != "":
			# CHAR="scale,head,limbs,skin,trousers,hair": the player's proportions (overall,
			# head, limb thickness) and colours (hex) - variations to choose from
			var cv := OS.get_environment("CHAR").split(",")
			var body := (p as Node).get_node_or_null(^"Body") as Node3D
			body.scale = Vector3.ONE * float(cv[0])
			var skel := (p as Node).find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
			var hb := skel.find_bone("head")
			skel.set_bone_pose_scale(hb, Vector3.ONE * float(cv[1]))
			for bn in ["upper_arm_L", "upper_arm_R", "forearm_L", "forearm_R", "thigh_L", "thigh_R", "shin_L", "shin_R"]:
				var bi := skel.find_bone(bn)
				if bi >= 0:
					skel.set_bone_pose_scale(bi, Vector3(float(cv[2]), 1.0, float(cv[2])))
			var mi: MeshInstance3D = skel.get_node(^"Mesh")
			var arrays: Array = mi.mesh.surface_get_arrays(0)
			var cols: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
			var remap := {"edbc99": cv[3], "e5dbbf": cv[4]}
			for i in cols.size():
				var key: String = cols[i].to_html(false)
				if remap.has(key):
					cols[i] = Color(remap[key])
			arrays[Mesh.ARRAY_COLOR] = cols
			var mat: Material = mi.mesh.surface_get_material(0)
			var nm := ArrayMesh.new()
			var fmt: int = (mi.mesh as ArrayMesh).surface_get_format(0) if mi.mesh is ArrayMesh else 0
			nm.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, fmt)
			nm.surface_set_material(0, mat)
			mi.mesh = nm
			# the face again, with this hair
			for f in skel.find_children("PixelFace", "BoneAttachment3D", true, false):
				f.free()
			(p as Node).set_meta(&"pixel_hair", Color(cv[5]) if cv[5] != "none" else Color(0, 0, 0, 0))
			(p as Node).remove_meta(&"pixel_face")
			for i in 4:
				await get_tree().process_frame
		if OS.get_environment("BUILD") != "" or OS.get_environment("COLORS") != "" or OS.get_environment("TONES") != "" or OS.get_environment("ARM_TUCK") != "":
			# BUILD="height,head,limbs,torso,legs,...": the player's pixel build (meta pixel_build);
			# COLORS="rrggbb:rrggbb,...": its colours remapped (pixel_colors); TONES=2|3: its
			# shading's steps (pixel_tones); ARM_TUCK=degrees (pixel_arm_tuck)
			if OS.get_environment("BUILD") != "":
				p.set_meta(&"pixel_build", Array(OS.get_environment("BUILD").split_floats(",")))
			if OS.get_environment("COLORS") != "":
				var cm := {}
				for pair in OS.get_environment("COLORS").split(","):
					var two := pair.split(":")
					cm[two[0]] = two[1]
				p.set_meta(&"pixel_colors", cm)
				# (the model was recoloured once already, with the defaults: again, from those -
				# keys of colours the defaults changed are those colours' new values)
				for m in (p as Node).find_children("*", "MeshInstance3D", true, false):
					m.remove_meta(&"pixel_recoloured")
			if OS.get_environment("TONES") != "":
				p.set_meta(&"pixel_tones", float(OS.get_environment("TONES")))
			if OS.get_environment("ARM_TUCK") != "":
				p.set_meta(&"pixel_arm_tuck", float(OS.get_environment("ARM_TUCK")))
			var skel := (p as Node).find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
			for rv in get_tree().root.find_children("*", "Node3D", true, false):
				if rv.has_method(&"_apply_proportions"):
					rv.call(&"_apply_proportions", p, skel)
					break
		if OS.get_environment("STYLE") != "" and not (p as Node).has_meta(&"shot_styled"):
			# STYLE="voxel:0.07" / "puppet": the player re-made on its rig (tests/pixel/
			# char_styles.gd), once (each spot again re-made the re-made one), after COLORS /
			# BUILD (its parts take the recoloured colours)
			load("res://tests/pixel/char_styles.gd").apply(p, OS.get_environment("STYLE"))
			(p as Node).set_meta(&"shot_styled", true)
		if OS.get_environment("PLAYER_SCALE") != "" and p.get(&"body"):
			# PLAYER_SCALE=0.5: the player's model drawn at that size (looks only)
			(p.get(&"_model") as Node3D).scale *= float(OS.get_environment("PLAYER_SCALE"))
			for i in 4:
				await get_tree().process_frame
		if OS.get_environment("FACE_CAM") != "":
			# FACE_CAM=1: the player's model turned to face the camera (models face -Z);
			# FACE_TURN=radians turns it on from there (0.8: three-quarter)
			var body := (p as Node).get_node_or_null(^"Body") as Node3D
			if body:
				body.global_rotation.y = d._px_yaw + PI + float(OS.get_environment("FACE_TURN"))
			for i in 6:
				await get_tree().process_frame
		if OS.get_environment("HIDE_PLAYER") != "":
			# HIDE_PLAYER=1: the player's model hidden (the camera still follows it).
			# (every visual under it, the top-level ones too - a part drawn in world space stayed
			# visible when only the children were hidden)
			for g in (p as Node).find_children("*", "VisualInstance3D", true, false):
				(g as VisualInstance3D).visible = false
				(g as VisualInstance3D).layers = 0
		if OS.get_environment("NO_TUFTS") != "":
			for n in get_tree().root.find_children("*", "MultiMeshInstance3D", true, false):
				n.visible = false
		if OS.get_environment("HIDE_HUD") != "":
			for n in get_tree().root.find_children("*", "CanvasLayer", true, false):
				if not String(n.name).contains("Upscale"):
					n.visible = false
		# (a few frames after hiding things: the pixel stage's stabiliser holds a changed pixel
		# for a frame or two, so the first frame after a hide showed stale pixels)
		for i in 4:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		if OS.get_environment("SCALE_INFO") != "":
			print("SCALE window ", get_window().size, " scale ", get_viewport().scaling_3d_scale, " px m ", RenderingServer.global_shader_parameter_get(&"n64_pixel_metres"))
		if out != "":
			get_viewport().get_texture().get_image().save_png(out.path_join("px_%d.png" % k))
			if OS.get_environment("TEXEL_CUTS") != "":
				# TEXEL_CUTS=1: px_<n>_cuts.png - face edges cutting the texel grid (TexelCuts)
				var counts := {}
				TexelCuts.overlay(get_viewport(), get_tree().current_scene, counts).save_png(out.path_join("px_%d_cuts.png" % k))
				print("CUTS ", counts)
			if OS.get_environment("PRIMS") != "":
				# PRIMS=1: what this frame drew (all viewports - the reflection too)
				print("PRIMS ", Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME), " draws ", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
			if OS.get_environment("SIZE_INFO") != "" and p.get(&"_model"):
				# SIZE_INFO=1: the player's drawn scale and capsule height
				var capsule_h := -1.0
				for c in p.get_children():
					if c is CollisionShape3D and (c as CollisionShape3D).shape is CapsuleShape3D:
						capsule_h = ((c as CollisionShape3D).shape as CapsuleShape3D).height
				print("SIZE model ", (p.get(&"_model") as Node3D).global_basis.get_scale(), " capsule ", capsule_h)
			# FRAMES=n: n more frames in a row after it (px_<k>_f<i>.png), for flicker checks;
			# the camera's state each frame printed.
			for f in int(OS.get_environment("FRAMES")) if OS.get_environment("FRAMES") != "" else 0:
				await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_png(out.path_join("px_%d_f%d.png" % [k, f]))
				var cam := get_viewport().get_camera_3d()
				print("PIXEL frame %d cam %s player %s offset %s" % [f, cam.global_position, (p as Node3D).global_position,
					vo.get(&"pixel_offset") if vo else null])
		print("PIXEL shot %d at %s step %d" % [k, p.global_position.snapped(Vector3.ONE * 0.1), d._px_step])
		print("PIXEL tint ", PixelArt.time_tint, " world ", PixelArt.world_tint, " weather ", PixelArt.weather_tint)
		k += 1
	get_tree().quit()


## MOTION=glide|turn: frames every other frame while the player walks slowly (glide) or the
## camera turns a snap step (turn), saved as OUT/m_###.png.
func _motion(p: Actor, space: PhysicsDirectSpaceState3D, out: String) -> void:
	var v := OS.get_environment("SPOTS").split(";", false)[0].split_floats(",")
	var q := PhysicsRayQueryParameters3D.create(Vector3(v[0], 300.0, v[1]), Vector3(v[0], -60.0, v[1]))
	q.exclude = [p.get_rid()]
	var hit := space.intersect_ray(q)
	p.teleport(Transform3D(Basis.IDENTITY, Vector3(v[0], (hit.position.y if not hit.is_empty() else 0.0) + 0.3, v[1])))
	for i in 60:
		await get_tree().process_frame
	for n in get_tree().root.find_children("*", "CanvasLayer", true, false):
		if not String(n.name).contains("Upscale"):
			n.visible = false
	var d: CameraDirector = p.director
	if v.size() > 2:
		d.pixel_turn(int(v[2]) - d._px_step)
	# BUILD / STYLE as for stills (the player's build, then re-made on its rig)
	if OS.get_environment("BUILD") != "":
		p.set_meta(&"pixel_build", Array(OS.get_environment("BUILD").split_floats(",")))
		var skel := (p as Node).find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
		for rv in get_tree().root.find_children("*", "Node3D", true, false):
			if rv.has_method(&"_apply_proportions"):
				rv.call(&"_apply_proportions", p, skel)
				break
	if OS.get_environment("STYLE") != "":
		load("res://tests/pixel/char_styles.gd").apply(p, OS.get_environment("STYLE"))
	if OS.get_environment("PLAYER_SCALE") != "" and p.get(&"body"):
		(p.get(&"_model") as Node3D).scale *= float(OS.get_environment("PLAYER_SCALE"))
	for i in 30:
		await get_tree().process_frame
	print("MOTION start ", p.global_position)
	if OS.get_environment("MOTION") == "facings":
		# MOTION=facings: the player turned to 8 facings (45 degree steps round from facing the
		# camera, counter-clockwise on screen) by a brief nudge of the stick, then standing - one
		# still each, f_0..f_7
		var cam := get_viewport().get_camera_3d()
		var fwd := Vector3(cam.global_basis.z.x, 0.0, cam.global_basis.z.z).normalized()
		var right := Vector3(cam.global_basis.x.x, 0.0, cam.global_basis.x.z).normalized()
		# (FACINGS_WALK="x,y,frames": first walk there - x right, y toward the camera - to
		# open ground)
		if OS.get_environment("FACINGS_WALK") != "":
			var fw := OS.get_environment("FACINGS_WALK").split_floats(",")
			for i in int(fw[2]):
				p.intent.move = right * fw[0] + fwd * fw[1]  # (set each frame: input clears it)
				await get_tree().process_frame
				await RenderingServer.frame_post_draw
			p.intent.move = Vector3.ZERO
		for k in 8:
			var a := TAU * k / 8.0
			for i in 10:
				p.intent.move = (fwd * cos(a) + right * sin(a)) * 0.2
				await get_tree().process_frame
				await RenderingServer.frame_post_draw
			p.intent.move = Vector3.ZERO
			for i in 40:
				await get_tree().process_frame
				await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(out.path_join("f_%d.png" % k))
			print("FACING ", k, " ", p.global_position)
		return
	if OS.get_environment("MOTION") == "cost":
		# MOTION=cost PAN="x,z,speed": the frame's real cost, uncapped (run without --fixed-fps):
		# COST_FRAMES frames standing, then as many panning - wall-clock frame time, the window's
		# GPU time, and each SubViewport's (the reflection's) GPU time
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps = 0
		var vps: Array[Viewport] = [get_viewport()]
		for sv in get_tree().root.find_children("*", "SubViewport", true, false):
			vps.append(sv as Viewport)
		for vv in vps:
			RenderingServer.viewport_set_measure_render_time(vv.get_viewport_rid(), true)
		var pc := OS.get_environment("PAN").split_floats(",") if OS.get_environment("PAN") != "" else PackedFloat64Array([1, 0, 3])
		var cdir := Vector3(pc[0], 0.0, pc[1]).normalized() * pc[2]
		var cn := int(OS.get_environment("COST_FRAMES")) if OS.get_environment("COST_FRAMES") != "" else 300
		p.set_physics_process(false)
		var c0: Vector3 = p.global_position
		for phase in ["stand", "pan"]:
			for i in 30:
				await get_tree().process_frame
			var gpu := {}
			var cpu := {}
			var proc := 0.0
			var setup := 0.0
			var t0 := Time.get_ticks_usec()
			var tp := 0.0
			var ft: Array[float] = []
			var tl := t0
			for f in cn:
				if phase == "pan":
					tp += get_process_delta_time()
					p.global_position = c0 + cdir * tp
				await RenderingServer.frame_post_draw
				var tn := Time.get_ticks_usec()
				ft.append((tn - tl) / 1000.0)
				tl = tn
				for vv in vps:
					if is_instance_valid(vv):
						gpu[vv.name] = gpu.get(vv.name, 0.0) + RenderingServer.viewport_get_measured_render_time_gpu(vv.get_viewport_rid())
						cpu[vv.name] = cpu.get(vv.name, 0.0) + RenderingServer.viewport_get_measured_render_time_cpu(vv.get_viewport_rid())
				proc += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
				setup += RenderingServer.get_frame_setup_time_cpu()
			var ms := (Time.get_ticks_usec() - t0) / 1000.0 / cn
			var parts := []
			for k in cpu:
				if cpu[k] / cn > 0.05:
					parts.append("%s %.2f" % [k, cpu[k] / cn])
			ft.sort()
			print("COST %s p95 %.1f max %.1f ms" % [phase, ft[int(ft.size() * 0.95)], ft[-1]])
			print("COST %s frame %.2f ms (%d fps) process %.2f setup %.2f render-cpu: %s" % [phase, ms, int(1000.0 / ms), proc / cn, setup / cn, ", ".join(parts)])
		return
	if OS.get_environment("MOTION") == "pan":
		# MOTION=pan PAN="x,z,speed": the player carried along a straight line at a steady
		# speed (m/s, world x / z direction), physics off - the camera follows the whole way
		# (a walk can stop at a wall or drop off a ledge); m_###.png every frame
		var pv := OS.get_environment("PAN").split_floats(",") if OS.get_environment("PAN") != "" else PackedFloat64Array([1, 0, 3])
		var dir := Vector3(pv[0], 0.0, pv[1]).normalized() * pv[2]
		p.set_physics_process(false)  # (only its physics: the camera rig is under it)
		var start: Vector3 = p.global_position
		var nf := int(OS.get_environment("MOTION_FRAMES")) if OS.get_environment("MOTION_FRAMES") != "" else 90
		for f in nf:
			p.global_position = start + dir * (float(f) / 60.0)
			p.reset_physics_interpolation()  # (the camera follows the interpolated place)
			await get_tree().process_frame
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(out.path_join("m_%03d.png" % f))
		print("PAN end ", p.global_position)
		return
	var turn := OS.get_environment("MOTION") == "turn"
	# (TURN_ACTION=camera_rotate_cw: the turns pressed as that input action instead)
	var turn_action := OS.get_environment("TURN_ACTION")
	var press := func() -> void:
		if turn_action != "":
			# (as input events, like a key: a press from script between frames isn't "just")
			var ev := InputEventAction.new()
			ev.action = turn_action
			ev.pressed = true
			Input.parse_input_event(ev)
			await get_tree().process_frame
			await get_tree().process_frame
			var up := InputEventAction.new()
			up.action = turn_action
			up.pressed = false
			Input.parse_input_event(up)
		else:
			d.pixel_turn(1)
	if turn:
		print("TURN yaw before ", rad_to_deg(get_viewport().get_camera_3d().global_rotation.y))
		await press.call()
	# (MOTION_FRAMES=n: how many frames - 48 by default)
	var frames := int(OS.get_environment("MOTION_FRAMES")) if OS.get_environment("MOTION_FRAMES") != "" else 48
	# (TURN_EVERY=n with MOTION=turn: another snap step every n frames - a full circle)
	var turn_every := int(OS.get_environment("TURN_EVERY")) if OS.get_environment("TURN_EVERY") != "" else 0
	for f in frames:
		if turn and turn_every > 0 and f > 0 and f % turn_every == 0:
			print("TURN yaw ", rad_to_deg(get_viewport().get_camera_3d().global_rotation.y))
			await press.call()
		if not turn:
			# MOTION_DIR="x,z": the stick (camera-relative, full = run); else a slow diagonal walk
			if OS.get_environment("MOTION_DIR") != "":
				# ("right" / "left": along the screen)
				var cr := get_viewport().get_camera_3d().global_basis.x
				cr = Vector3(cr.x, 0.0, cr.z).normalized()
				# (MOTION_SPEED: the stick's strength, 0..1 - full is a run)
				var ms := float(OS.get_environment("MOTION_SPEED")) if OS.get_environment("MOTION_SPEED") != "" else 1.0
				match OS.get_environment("MOTION_DIR"):
					"right": p.intent.move = cr * ms
					"left": p.intent.move = -cr * ms
					"up": p.intent.move = Vector3(get_viewport().get_camera_3d().global_basis.z.x, 0.0, get_viewport().get_camera_3d().global_basis.z.z).normalized() * -ms
					"down": p.intent.move = Vector3(get_viewport().get_camera_3d().global_basis.z.x, 0.0, get_viewport().get_camera_3d().global_basis.z.z).normalized() * ms
					_:
						var md := OS.get_environment("MOTION_DIR").split_floats(",")
						p.intent.move = Vector3(md[0], 0.0, md[1])
			else:
				p.intent.move = Vector3(0.35, 0.0, 0.2)
				p.set(&"_walk_scale", 0.25)
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var every := OS.get_environment("EVERY") != ""
		if every or f % 2 == 0:
			get_viewport().get_texture().get_image().save_png(out.path_join("m_%03d.png" % (f if every else f / 2)))
	p.intent.move = Vector3.ZERO
	print("MOTION end ", p.global_position)


## `n` spots "x,z,step" on the zone's walkable ground the player can reach: a 3 m grid of
## upward hits (not roofs or wall tops: the ground doesn't drop away on two sides),
## flood-filled from the player's start through neighbours within a step's height, then
## spread by farthest-point picking from the start, keeping off the reach's very edge.
func _auto_spots(space: PhysicsDirectSpaceState3D, n: int, player: RID, origin: Vector3) -> PackedStringArray:
	var box := AABB()
	var first := true
	for lr in get_tree().current_scene.find_children("*", "Node3D", true, false):
		if lr is LevelRoot and lr.data:
			for m in lr.data.baked_meshes():
				var b: AABB = (lr as Node3D).global_transform * m.get_aabb()
				box = b if first else box.merge(b)
				first = false
	var step := 3.0
	var cells := {}  # Vector2i -> ground point
	var nx := ceili(box.size.x / step)
	var nz := ceili(box.size.z / step)
	for ix in nx:
		for iz in nz:
			var x := box.position.x + (ix + 0.5) * step
			var z := box.position.z + (iz + 0.5) * step
			var q := PhysicsRayQueryParameters3D.create(Vector3(x, box.end.y + 50.0, z), Vector3(x, box.position.y - 10.0, z))
			q.exclude = [player]
			var hit := space.intersect_ray(q)
			if hit.is_empty() or hit.normal.y < 0.8:
				continue
			var drops := 0
			for d in [Vector3(1.2, 0, 0), Vector3(-1.2, 0, 0), Vector3(0, 0, 1.2), Vector3(0, 0, -1.2)]:
				var q2 := PhysicsRayQueryParameters3D.create(hit.position + d + Vector3.UP, hit.position + d + Vector3.DOWN * 1.5)
				q2.exclude = [player]
				if space.intersect_ray(q2).is_empty():
					drops += 1
			if drops <= 1:
				cells[Vector2i(ix, iz)] = hit.position
	if cells.is_empty():
		return PackedStringArray()
	# From the cell nearest the player's start, through neighbours a walkable step apart.
	var seed_cell: Vector2i = cells.keys()[0]
	for c in cells:
		if (cells[c] as Vector3).distance_squared_to(origin) < (cells[seed_cell] as Vector3).distance_squared_to(origin):
			seed_cell = c
	var reach := {seed_cell: true}
	var todo := [seed_cell]
	while not todo.is_empty():
		var c: Vector2i = todo.pop_back()
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var o: Vector2i = c + d
			if cells.has(o) and not reach.has(o) and absf((cells[o] as Vector3).y - (cells[c] as Vector3).y) < 1.6:
				reach[o] = true
				todo.append(o)
	# Off the very edge (all four neighbours reachable too), when there's enough inside.
	var inner := reach.keys().filter(func(c): return reach.has(c + Vector2i(1, 0)) and reach.has(c - Vector2i(1, 0)) \
		and reach.has(c + Vector2i(0, 1)) and reach.has(c - Vector2i(0, 1)))
	var cand: Array = (inner if inner.size() >= n else reach.keys()).map(func(c): return cells[c])
	var picked: Array = [cells[seed_cell]]
	while picked.size() < mini(n, cand.size()):
		var best = null
		var best_d := -1.0
		for c in cand:
			var dmin := INF
			for p2 in picked:
				dmin = minf(dmin, (c as Vector3).distance_squared_to(p2))
			if dmin > best_d:
				best_d = dmin
				best = c
		picked.append(best)
	var out := PackedStringArray()
	for i in picked.size():
		out.append("%.1f,%.1f,%d" % [picked[i].x, picked[i].z, (i * 3) % 8])
	print("PIXEL reachable ground cells %d of %d" % [reach.size(), cells.size()])
	return out



## Video frames (OUT/v_####.png) from the first spot:
## TIMELAPSE="h0,h1,frames": the hour from h0 to h1 (the room's sun following it, rebaked
##   every frame before it's captured);
## SPIN="brush,frames,degrees": that brush turned about its centre a step a frame (the room
##   rebuilt - light, shadows, grass - each frame).
func _video(p: Actor, out: String) -> void:
	var v := OS.get_environment("SPOTS").split(";", false)[0].split_floats(",")
	p.teleport(Transform3D(Basis.IDENTITY, Vector3(v[0], 0.3, v[1])))
	var d: CameraDirector = p.director
	if v.size() > 2:
		d.pixel_turn(int(v[2]) - d._px_step)
	for i in 90:
		await get_tree().process_frame
	for g in (p as Node).find_children("*", "VisualInstance3D", true, false):
		(g as VisualInstance3D).visible = false
	for n in get_tree().root.find_children("*", "CanvasLayer", true, false):
		if not String(n.name).contains("Upscale") and n.layer != 5:
			n.visible = false
	var level: LevelRoot = null
	for lr in get_tree().root.find_children("*", "Node3D", true, false):
		if lr is LevelRoot:
			level = lr
			break
	var room: Node = level.get(&"_pixel_room")
	if OS.get_environment("TIMELAPSE") != "":
		var t := OS.get_environment("TIMELAPSE").split_floats(",")
		room.set(&"sun_step", 0.05)
		for f in int(t[2]):
			var hour := lerpf(t[0], t[1], float(f) / maxf(t[2] - 1.0, 1.0))
			GameState.set_time(hour)
			# (until the room's light is baked for this hour's sun)
			for guard in 300:
				await get_tree().process_frame
				if int(room.get(&"_baking")) < 0 and rad_to_deg((room.get(&"_sun") as Vector3).angle_to(room.call(&"_sun_now"))) < 0.05:
					break
			for i in 3:
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(out.path_join("v_%04d.png" % f))
			print("PIXEL video frame %d hour %.2f" % [f, hour])
	else:
		var sp := OS.get_environment("SPIN").split_floats(",")
		var b: LevelBrush = level.data.brushes[int(sp[0])]
		var xf0 := b.transform
		var box := AABB(b.vertices[0], Vector3.ZERO)
		for vv in b.vertices:
			box = box.expand(vv)
		var c := xf0 * box.get_center()
		print("PIXEL spin brush centre %s origin %s" % [c, xf0.origin])
		for f in int(sp[1]):
			var ang := deg_to_rad(sp[2] * float(f) / sp[1])
			var rot := Transform3D(Basis(Vector3.UP, ang), Vector3.ZERO)
			b.transform = Transform3D(Basis.IDENTITY, c) * rot * Transform3D(Basis.IDENTITY, -c) * xf0
			room.call(&"build")
			for i in 4:
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(out.path_join("v_%04d.png" % f))
			print("PIXEL video frame %d angle %.1f" % [f, rad_to_deg(ang)])
		b.transform = xf0
