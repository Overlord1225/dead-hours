extends SceneTree
## Contact sheets of a character walking, reloading and fighting, to look at. Needs a window.
## Run: godot --path <project> --script res://tools/render_poses.gd -- <walk|run|reload|moves|stomp> <out.png> [weapon ids]

const Model := preload("res://scripts/character_model.gd")
const STEP := 1.0 / 120.0
const CELL := Vector2(1.9, 2.5)  # m
const TILT := 0.5  # rad the bodies are tipped towards the camera, as the game looks down on them

var rows: Array = []  # [label, Array of [weapon, yaw, setup Callable, until Callable, speed]]


func _initialize() -> void:
	_run()


func _run() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	var what: String = args[0]
	var out: String = args[1]
	var ids: PackedStringArray = args[2].split(",") if args.size() > 2 else PackedStringArray()
	match what:
		"walk", "run":
			var running: bool = what == "run"
			var weapon: String = "" if ids.is_empty() else ids[0]
			for d in 8:
				var cells: Array = []
				for c in 8:
					cells.append([weapon, d * PI / 4.0, func(m): m.running = running,
						func(m, _t): return m._phase >= TAU * (1.0 + c / 8.0), 4.6 if running else 3.0])
				rows.append(["%d" % (d * 45), cells])
		"reload":
			for id in ids:
				var info: Dictionary = root.get_node("/root/ItemDB").info(id)
				var total := maxf(0.5, float(info.get("reload", 2.0)))
				var cells: Array = []
				for c in 8:
					var at: float = total * c / 7.0
					cells.append([id, PI / 2.0 if c % 1 == 0 else 0.0, func(m):
						m.held = "reload"
						m.held_seconds = total, func(_m, t): return t >= at, 0.0])
				rows.append([id, cells])
		"moves":
			for id in ids:
				var info: Dictionary = root.get_node("/root/ItemDB").info(id)
				var gun: bool = info.get("type", "") == "firearm"
				var cells: Array = []
				cells.append([id, PI / 2.0, func(_m): pass, func(_m, t): return t >= 0.5, 0.0])
				cells.append([id, PI / 2.0, func(m): m.stance = 2 if gun else 1, func(_m, t): return t >= 0.5, 0.0])
				for c in 5:
					var part: float = [0.15, 0.3, 0.42, 0.55, 0.8][c]
					cells.append([id, PI / 2.0, func(m):
						m.stance = 2 if gun else 1
						m.act(1 if gun else 0), func(m, t): return t >= part * load("res://scripts/anim.gd").seconds(m._clip if m._clip != "" else "shove"), 0.0])
				cells.append([id, 0.0, func(m): m.stance = 2 if gun else 1, func(_m, t): return t >= 0.5, 0.0])
				rows.append([id, cells])
		"stomp":
			var held: Array = ids if not ids.is_empty() else PackedStringArray([""])
			for id in held:
				for yaw in [PI / 2.0, PI / 4.0, 0.0]:
					var cells: Array = []
					for c in 8:
						var at: float = [0.0, 0.2, 0.3, 0.4, 0.48, 0.55, 0.68, 0.88][c]
						cells.append([id, yaw, func(m): m.act(2), func(_m, t): return t >= at * 0.7, 0.0])
					rows.append(["%s %d" % [id, roundi(rad_to_deg(yaw))], cells])
	await _draw_sheet(out)
	quit()


func _draw_sheet(out: String) -> void:
	var cols: int = rows[0][1].size()
	var size := Vector2(cols * CELL.x + 1.2, rows.size() * CELL.y)
	var px := minf(110.0, minf(1900.0 / size.x, 1050.0 / size.y))
	root.size = Vector2i((size * px).round())
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.55, 0.56, 0.58)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color.WHITE
	env.environment.ambient_light_energy = 0.7
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.8, 0.5, 0)
	root.add_child(sun)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = size.y
	cam.position = Vector3(size.x * 0.5 - 1.2, -size.y * 0.5, 20)
	root.add_child(cam)
	cam.make_current()
	for r in rows.size():
		var label := Label3D.new()
		label.text = rows[r][0]
		label.font_size = 40
		label.pixel_size = 0.005
		label.position = Vector3(-0.65, -(r + 0.5) * CELL.y, 0)
		root.add_child(label)
		for c in cols:
			var cell: Array = rows[r][1][c]
			var holder := Node3D.new()
			root.add_child(holder)
			var home := Vector3((c + 0.5) * CELL.x, -(r + 1) * CELL.y + 0.25, 0)
			holder.transform = Transform3D(Basis(Vector3.RIGHT, TILT) * Basis(Vector3.UP, float(cell[1])), home)
			var m = Model.new()
			holder.add_child(m)
			m.setup(Color(0.3, 0.45, 0.6), Color(0.25, 0.22, 0.2))
			m.set_process(false)
			m._clock = 0.0
			m.hold(str(cell[0]))
			(cell[2] as Callable).call(m)
			var t := 0.0
			var speed: float = cell[4]
			while t < 20.0 and not (cell[3] as Callable).call(m, t):
				holder.position.x += speed * STEP
				m._process(STEP)
				t += STEP
			if speed > 0.0 or t == 0.0:
				m._apply(1.0, speed > 0.0, Model.GAIT)
			holder.position = home
	for i in 5:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out)
	print("saved ", out)
