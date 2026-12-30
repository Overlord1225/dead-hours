extends SceneTree
## Draws the character styles of tools/character_styles.gd beside the current model, with the game's camera angle,
## daylight and drained colours: close up, and at the size they have on a 1080p phone. Needs a real renderer, so do
## NOT pass --headless. Usage:
##   godot --path . --script res://tools/render_characters.gd -- [out dir]
## Default out dir: build/screenshots/next-round/character in the project folder.

const Current := preload("res://scripts/character_model.gd")
const Styled := preload("res://tools/character_styles.gd")
const YAW := PI / 4.0  # as player.gd
const PITCH := -0.6155
const CAM_SIZE := 11.0
const ALL := ["current", "rounded", "natural", "stylised"]
const GREEN := Color(0.55, 0.68, 0.45)
const PEOPLE := [  # gender, hair, hair colour, skin, top, trousers
	["male", "short", "#1b1410", "#c68e63", "#4a78c2", "#35384f"],
	["female", "long", "#3a2616", "#e0b48e", "#c24a4a", "#2f4a7a"],
	["male", "buzz", "#1b1410", "#7a4a2c", "#d6d6d6", "#5a5a3a"],
	["female", "bun", "#1b1410", "#a06b43", "#e0b020", "#3a3a3a"],
]


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else ProjectSettings.globalize_path("res://build/screenshots/next-round/character")
	DirAccess.make_dir_recursive_absolute(out)
	await process_frame
	for s in ALL:
		await _close(out, s)
		await _heads(out, s)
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
func _put(vp: Node, style: String, who: int, right: float, near: float, turn: float, walk := 0.0, zombie := false) -> Node3D:
	var m = Current.new() if style == "current" else Styled.new()
	if style != "current":
		m.style = style
		m.variant = who
	vp.add_child(m)
	if zombie:
		m.setup(Color(0.36 + 0.06 * who, 0.33, 0.28 + 0.04 * who), Color(0.22, 0.22, 0.28), GREEN, true)
	else:
		var p: Array = PEOPLE[who]
		m.setup(Color(p[4]), Color(p[5]))
		m.apply_look(p[0], p[1], Color(p[2]), Color(p[3]))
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


func _close(out: String, style: String) -> void:
	var vp := _stage(Vector2i(1800, 560), 2.35, Vector3(0, 0.86, 0), true)
	var first := _put(vp, style, 0, -3.1, 0, 0.45)
	_put(vp, style, 1, -2.05, 0, -0.35)
	_put(vp, style, 2, -1.0, 0, 0.9, 0.35)
	_put(vp, style, 3, 0.0, 0, PI - 0.5, 0.3)
	var gun := _put(vp, style, 0, 1.0, 0, 1.1)
	gun._arm_l.rotation.x = -1.4
	gun._arm_r.rotation.x = -1.4
	_put(vp, style, 0, 2.05, 0, 0.5, 0.2, true)
	_put(vp, style, 1, 3.05, 0, -0.5, -0.2, true)
	var tris := 0
	for n in first.find_children("*", "MeshInstance3D", true, false):
		tris += n.mesh.get_faces().size() / 3
	print(style, " triangles ", tris, " meshes ", first.find_children("*", "MeshInstance3D", true, false).size())
	await _shoot(vp, out + "/close_" + style + ".png")


func _heads(out: String, style: String) -> void:
	var vp := _stage(Vector2i(1800, 420), 0.95, Vector3(0, 1.5, 0), true)
	for i in 4:
		_put(vp, style, i, -1.6 + 0.64 * i, 0, [0.35, -0.35, 0.8, 2.4][i])
	_put(vp, style, 0, 0.98, 0, 0.2, 0.0, true)
	_put(vp, style, 2, 1.66, 0, -0.4, 0.0, true)
	await _shoot(vp, out + "/heads_" + style + ".png")


## 1800 pixels of a 1080p screen with the usual zoom, no anti-aliasing: what a phone shows.
func _ingame(out: String) -> void:
	for style in ALL:
		var h := 420
		var vp := _stage(Vector2i(1800, h), CAM_SIZE * h / 1080.0, Vector3(0, 0.7, 0), false)
		var b := Basis(Vector3.UP, YAW)
		_slab(vp, Vector3(7, 0.04, 40), b * Vector3(-7.5, 0, 0), Color(0.33, 0.40, 0.24))
		_slab(vp, Vector3(4, 0.04, 40), b * Vector3(7.5, 0, 0), Color(0.55, 0.53, 0.49))
		for i in 4:
			_put(vp, style, i, -7.6 + 1.5 * i, -0.4 + 0.8 * (i % 2), [0.5, -0.6, 1.3, 2.7][i], [0.0, 0.3, -0.3, 0.2][i])
		for i in 5:
			_put(vp, style, i % 4, -0.9 + 1.25 * i, -0.8 + 0.9 * (i % 3), [0.3, -0.7, 0.9, -1.4, 2.8][i], 0.25 * (i % 3 - 1), true)
		var down := _put(vp, style, 1, 6.3, 0.6, 0.6, 0.0, true)
		down.rotation.x = -PI * 0.5
		down.position.y = 0.2
		down.set_downed(true)
		var behind := _put(vp, style, 0, 7.7, 0, 0.4)
		_slab(vp, Vector3(1.0, 1.0, 0.1), behind.position + b * Vector3(0, 0.5, 0.6), Color(0.45, 0.36, 0.28))
		behind.set_silhouette(true)
		await _shoot(vp, out + "/ingame_" + style + ".png")
