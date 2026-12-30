extends SceneTree
## Renders the five vehicle models to PNG for review: a lineup (side-front three-quarter view) and a top view.
## Needs a real renderer, so do NOT pass --headless. Usage:
##   godot --path . --script res://tools/render_vehicles.gd -- [out dir]
## Default out dir: build/vehicles in the project folder.

const VehicleDB := preload("res://scripts/vehicle_db.gd")
const VehicleModel := preload("res://scripts/vehicle_model.gd")

const TYPES := ["sedan", "pickup", "jeepney", "tricycle", "van"]
const SPACING := 8.0


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else ProjectSettings.globalize_path("res://build/vehicles")
	DirAccess.make_dir_recursive_absolute(out)
	await process_frame  # the tree is not ready inside _init
	await _render(out + "/lineup.png", Vector2i(1800, 700), Vector3(-0.0, 7.5, 16.0), Vector3(0, 1.0, 0), 0.0)
	await _render(out + "/top.png", Vector2i(1800, 500), Vector3(0.0, 24.0, 0.01), Vector3(0, 0, 0), 0.0)
	await _render(out + "/rear.png", Vector2i(1800, 700), Vector3(0.0, 7.5, -16.0), Vector3(0, 1.0, 0), 0.0)
	print("wrote ", out)
	quit(0)


func _render(path: String, size: Vector2i, cam_pos: Vector3, look: Vector3, _unused: float) -> void:
	var vp := SubViewport.new()
	vp.size = size
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.62, 0.72, 0.8)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.7, 0.7, 0.75)
	env.ambient_light_energy = 0.7
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -30, 0)
	sun.light_energy = 1.1
	vp.add_child(sun)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(80, 30)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.32, 0.33, 0.34)
	ground.material_override = gm
	vp.add_child(ground)
	var colors := [Color(0.55, 0.12, 0.12), Color(0.2, 0.35, 0.55), Color.from_hsv(0.02, 0.35, 0.45), Color(0.25, 0.5, 0.35), Color(0.8, 0.8, 0.82)]
	for i in TYPES.size():
		var m: Node3D = VehicleModel.build(TYPES[i], colors[i])
		m.position = Vector3((i - 2) * SPACING * 0.62, 0, 0)
		m.rotation.y = deg_to_rad(35.0) if path.ends_with("lineup.png") else (PI if path.ends_with("rear.png") else 0.0)
		if path.ends_with("rear.png"):
			m.rotation.y = deg_to_rad(-35.0)
		vp.add_child(m)
	var cam := Camera3D.new()
	cam.fov = 45.0 if not path.ends_with("top.png") else 38.0
	cam.position = cam_pos
	vp.add_child(cam)
	cam.look_at(look, Vector3.UP if not path.ends_with("top.png") else Vector3(0, 0, -1))
	for i in 4:
		await process_frame
	var img := vp.get_texture().get_image()
	img.save_png(path)
	vp.queue_free()
