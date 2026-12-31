extends SceneTree
## Draws the character looks (scripts/character_model.gd) with the game's camera angle, daylight and drained
## colours: clothes and zombies close up, the hair styles, and at the size they have on a 1080p phone. Needs a real
## renderer, so do NOT pass --headless. Usage:
##   godot --path . --script res://tools/render_characters.gd -- [out dir]
## Default out dir: build/screenshots/next-round/character/final in the project folder.

const Model := preload("res://scripts/character_model.gd")
const CharData := preload("res://scripts/character_data.gd")
const YAW := PI / 4.0  # as player.gd
const PITCH := -0.6155
const CAM_SIZE := 11.0
const PEOPLE := [  # gender, hair, hair colour, skin, top style, top, legs style, legs, shoes, shoe colour
	["male", "short", "#1b1410", "#c68e63", "tshirt", "#4a78c2", "trousers", "#35384f", "sneakers", "#211f1f"],
	["female", "long", "#3a2616", "#e0b48e", "tank", "#c24a4a", "jeans", "#2f4a7a", "slippers", "#2e6f40"],
	["male", "buzz", "#1b1410", "#7a4a2c", "long_sleeve", "#d6d6d6", "shorts", "#5a5a3a", "boots", "#4a3320"],
	["female", "ponytail", "#1b1410", "#a06b43", "jacket", "#2e6f40", "cargo", "#a89674", "boots", "#4a3320"],
	["male", "spiky", "#b8602a", "#f1d0b4", "hoodie", "#7a2e3a", "jeans", "#5a7fa8", "sneakers", "#eeeeee"],
	["female", "bob", "#5b2a1a", "#e0b48e", "tshirt", "#e0b020", "shorts", "#35384f", "shoes", "#8a6a48"],
	["female", "pigtails", "#1b1410", "#c68e63", "hoodie", "#d88aa0", "trousers", "#3a3a3a", "sneakers", "#eeeeee"],
	["male", "curly", "#1b1410", "#5a3520", "tank", "#d6d6d6", "cargo", "#5a5a3a", "slippers", "#a83232"],
	["female", "bun", "#1b1410", "#a06b43", "long_sleeve", "#3a3a3a", "jeans", "#2f4a7a", "shoes", "#211f1f"],
	["male", "bald", "#1b1410", "#7a4a2c", "jacket", "#3b2a20", "trousers", "#1c1c24", "boots", "#211f1f"],
]
const NEW_PEOPLE := [  # as PEOPLE, with facial hair last
	["male", "undercut", "#1b1410", "#c68e63", "polo", "#c24a4a", "joggers", "#1c1c24", "high_tops", "#eeeeee", "stubble"],
	["female", "braid", "#1b1410", "#e0b48e", "uniform", "#2a3f6b", "trousers", "#1c1c24", "boots", "#211f1f", "none"],
	["male", "mohawk", "#a8321c", "#f1d0b4", "vest", "#e07a2a", "work", "#2f4a7a", "rubber_boots", "#211f1f", "goatee"],
	["female", "afro", "#1b1410", "#5a3520", "tank", "#4ac27a", "capri", "#a89674", "sandals", "#4a3320", "none"],
	["male", "short", "#1b1410", "#a06b43", "uniform", "#2e6f40", "cargo", "#a89674", "boots", "#4a3320", "moustache"],
	["male", "bald", "#6b4423", "#e0b48e", "tank", "#d6d6d6", "shorts", "#35384f", "sandals", "#2f4a7a", "beard"],
	["male", "afro", "#3a2616", "#7a4a2c", "hoodie", "#3a3a3a", "joggers", "#1c1c24", "sneakers", "#211f1f", "beard"],
	["female", "undercut", "#c4628a", "#f1d0b4", "polo", "#d6d6d6", "capri", "#2f4a7a", "high_tops", "#a83232", "none"],
]
const KEYS := ["gender", "hair_style", "hair_color", "skin", "top_style", "top", "legs_style", "legs", "shoes", "shoe_color", "beard"]


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else ProjectSettings.globalize_path("res://build/screenshots/next-round/character/final")
	DirAccess.make_dir_recursive_absolute(out)
	await process_frame
	await _close(out, "front", 0.4)
	await _close(out, "back", PI - 0.5)
	await _close(out, "new", 0.4, PEOPLE.size(), NEW_PEOPLE.size())
	await _close(out, "new_back", PI - 0.5, PEOPLE.size(), NEW_PEOPLE.size())
	await _heads(out, "heads_new", 0.45, PEOPLE.size(), NEW_PEOPLE.size())
	await _zombies(out)
	await _heads(out, "heads", 0.45)
	await _heads(out, "heads_back", PI - 0.7)
	await _ingame(out)
	quit(0)


func _stage(size: Vector2i, cam_size: float, look: Vector3, msaa: bool) -> SubViewport:
	var vp := SubViewport.new()
	vp.size = size
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X if msaa else Viewport.MSAA_DISABLED
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var env := Environment.new()  # clear noon, from world.gd _update_lighting
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.43, 0.43, 0.41)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.68, 0.68, 0.66)
	env.ambient_light_energy = 0.82
	env.fog_enabled = true
	env.fog_density = 0.006
	env.fog_light_color = Color(0.56, 0.54, 0.47)
	env.adjustment_enabled = true
	env.adjustment_saturation = 0.72
	env.adjustment_contrast = 1.08
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-58, 35, 0)
	sun.light_energy = 0.75
	sun.light_color = Color(1.0, 0.95, 0.83)
	vp.add_child(sun)
	_slab(vp, Vector3(60, 0.02, 60), Vector3(0, -0.01, 0), Color(0.36, 0.37, 0.36))
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = cam_size
	cam.rotation = Vector3(PITCH, YAW, 0)
	vp.add_child(cam)
	cam.position = look + cam.basis * Vector3(0, 0, 25)
	return vp


func _slab(vp: Node, size: Vector3, pos: Vector3, color: Color) -> void:
	var m := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	m.mesh = b
	m.position = pos
	m.material_override = StandardMaterial3D.new()
	m.material_override.albedo_color = color
	vp.add_child(m)


## `right` and `near` are metres across the screen and towards the camera; `turn` is from facing the camera.
## `who` indexes PEOPLE; a zombie takes it as its name.
func _put(vp: Node, who: int, right: float, near: float, turn: float, walk := 0.0, zombie := false) -> Node3D:
	var m = Model.new()
	vp.add_child(m)
	if zombie:
		m.setup_dead("zombie%d" % who)
	else:
		var look := {}
		var person: Array = PEOPLE[who] if who < PEOPLE.size() else NEW_PEOPLE[who - PEOPLE.size()]
		for i in person.size():
			look[KEYS[i]] = person[i]
		m.setup(Color(look["top"]), Color(look["legs"]))
		m.dress(CharData.sanitize(look))
	m.set_process(false)
	m.position = Vector3(right, 0, near).rotated(Vector3.UP, YAW)
	m.rotation.y = YAW + turn
	m._leg_l.rotation.x = walk
	m._leg_r.rotation.x = -walk
	if not zombie:
		m._arm_l.rotation.x = -walk * 0.8
		m._arm_r.rotation.x = walk * 0.8
	return m


func _shoot(vp: SubViewport, path: String) -> void:
	for i in 4:
		await process_frame
	vp.get_texture().get_image().save_png(path)
	print(path.get_file(), " draws ", vp.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME))
	vp.queue_free()


func _close(out: String, name: String, turn: float, first := 0, count := PEOPLE.size()) -> void:
	var vp := _stage(Vector2i(2000, 500), 2.3, Vector3(0, 0.86, 0), true)
	for i in count:
		_put(vp, first + i, -4.05 + 0.9 * i, 0, turn, 0.15 * (i % 3 - 1))
	await _shoot(vp, out + "/clothes_" + name + ".png")


func _zombies(out: String) -> void:
	var vp := _stage(Vector2i(2000, 500), 2.3, Vector3(0, 0.86, 0), true)
	for i in 8:
		_put(vp, i, -4.0 + 0.95 * i, 0, 0.6 - 0.15 * i, 0.15, true)
	var down := _put(vp, 1, 3.9, 0.3, 0.6, 0.0, true)
	down.rotation.x = -PI * 0.5
	down.position.y = 0.2
	down.set_downed(true)
	await _shoot(vp, out + "/zombies.png")


func _heads(out: String, name: String, turn: float, first := 0, count := PEOPLE.size()) -> void:
	var vp := _stage(Vector2i(2000, 300), 0.95, Vector3(0, 1.55, 0), true)
	for i in count:
		_put(vp, first + i, -2.93 + 0.65 * i, 0, turn)
	await _shoot(vp, out + "/" + name + ".png")


## 1800 pixels of a 1080p screen with the usual zoom, no anti-aliasing: what a phone shows.
func _ingame(out: String) -> void:
	var h := 420
	var vp := _stage(Vector2i(1800, h), CAM_SIZE * h / 1080.0, Vector3(0, 0.7, 0), false)
	var b := Basis(Vector3.UP, YAW)
	_slab(vp, Vector3(7, 0.04, 40), b * Vector3(-7.5, 0, 0), Color(0.33, 0.40, 0.24))
	_slab(vp, Vector3(4, 0.04, 40), b * Vector3(7.5, 0, 0), Color(0.55, 0.53, 0.49))
	for i in 5:
		_put(vp, i, -7.8 + 1.3 * i, -0.4 + 0.8 * (i % 2), [0.5, -0.6, 1.3, 2.7, 0.2][i], [0.0, 0.3, -0.3, 0.2, 0.0][i])
	for i in 5:
		_put(vp, i, -0.9 + 1.25 * i, -0.8 + 0.9 * (i % 3), [0.3, -0.7, 0.9, -1.4, 2.8][i], 0.25 * (i % 3 - 1), true)
	var down := _put(vp, 1, 6.3, 0.6, 0.6, 0.0, true)
	down.rotation.x = -PI * 0.5
	down.position.y = 0.2
	down.set_downed(true)
	var behind := _put(vp, 0, 7.7, 0, 0.4)
	_slab(vp, Vector3(1.0, 1.0, 0.1), behind.position + b * Vector3(0, 0.5, 0.6), Color(0.45, 0.36, 0.28))
	behind.set_silhouette(true)
	await _shoot(vp, out + "/ingame.png")
