extends SceneTree
## Renders a home and a shop with the roof off to build/screenshots/interior_look_NAME.png, and prints what each costs
## to draw and the slowest chunk build. For judging the look of interiors before and after a change.
## Usage: python tools/suburb_templates.py   (writes build/showroom_suburb)
##        godot --path . --script res://tools/interior_look.gd -- [name]   (needs a window)

const SIZE := Vector2i(800, 600)
const MAP := "../build/showroom_suburb"
const PICK := ["bungalow_s", "pharmacy_s"]

var world: Node
var player
var cam: Camera3D
var rects: Array[Rect2] = []
var shot := 0
var wait := 0
var booted := false
var images: Array[Image] = []
var costs: Array = []
var times: Array[float] = []
var last_usec := 0


func _process(_delta: float) -> bool:
	if not booted:
		booted = true
		_boot()
		return false
	world = current_scene
	if world == null or world.name != "World":
		return false
	var state := root.get_node("/root/GameState")
	state.time = 12.0
	state.weather = "clear"
	state.weather_until = 1e9
	world._spawn_timer = 1e9
	for z in get_nodes_in_group("zombies"):
		z.queue_free()
	if player == null:
		player = get_first_node_in_group("local_player")
		if player != null:
			player.create_character({"profession": "carpenter"})
			player.invulnerable = true
			player.collision_mask = 0
		return false
	if world.loading:
		return false
	if cam == null:
		cam = Camera3D.new()
		cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		cam.far = 600.0
		world.add_child(cam)
		RenderingServer.frame_pre_draw.connect(_dress)
		_aim()
		return false
	if not world._wanted.is_empty():
		wait = 0
		return false
	wait += 1
	var now := Time.get_ticks_usec()
	if wait > 180:
		times.append((now - last_usec) / 1000.0)
	last_usec = now
	if wait < 480:
		return false
	times.sort()
	costs.append([RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576.0,
		times[times.size() / 2]])
	images.append(root.get_texture().get_image())
	times.clear()
	shot += 1
	wait = 0
	if shot < 2:
		_aim()
		return false
	_save()
	quit(0)
	return false


func _boot() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 90  # the world needs time, not only frames, to settle
	var dir := "res://build/showroom_suburb"
	var layout: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(dir + "/map.json"))
	var templates: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(dir + "/buildings.json"))
	for name in PICK:
		for b in layout["large"]:
			if b["template"] == name:
				var size: Array = templates[name]["size"]
				rects.append(Rect2(b["x"], b["z"], size[0], size[1]))
	DisplayServer.window_set_size(SIZE)
	root.content_scale_size = SIZE
	root.get_node("/root/Settings").view_distance = 2
	root.get_node("/root/GameState").map_name = MAP
	root.get_node("/root/SaveSystem").dir = "user://screenshot_saves"
	var net = root.get_node("/root/Net")
	net.pending_load = {}
	net.host(8938, 1, true)
	change_scene_to_file("res://scenes/world.tscn")


func _aim() -> void:
	var r := rects[shot]
	player.position = Vector3(r.get_center().x, 0.0, r.end.y + 8.0)


func _dress() -> void:
	if shot >= 2 or player == null:
		return
	var r := rects[shot]
	var look := r.get_center()
	cam.rotation = player.cam.rotation
	cam.position = Vector3(look.x, 1.0, look.y) + cam.basis.z * 200.0
	cam.size = maxf(r.size.x, r.size.y) * 0.82 + 2.0
	cam.current = true
	world._env.fog_enabled = false
	player.visible = false
	player.hud.visible = false
	player.controls.visible = false
	for node in get_nodes_in_group("roofs") + get_nodes_in_group("storeys"):
		if world._footprint(node) == r:
			node.visible = false
	for chunk in world._chunks.values():
		for e in chunk.get_meta("view"):
			if e["full"] == r and is_instance_valid(e["node"]):
				e["node"].set_cut(true)


func _save() -> void:
	var out := ProjectSettings.globalize_path("res://build/screenshots/")
	var args := OS.get_cmdline_user_args()
	var page := Image.create(SIZE.x * 2, SIZE.y, false, images[0].get_format())
	for i in 2:
		page.blit_rect(images[i], Rect2i(Vector2i.ZERO, SIZE), Vector2i(i * SIZE.x, 0))
		var c: Array = costs[i]
		print("%s: %d draw calls, %d primitives, %.1f MB textures, %.2f ms a frame" % [PICK[i], c[0], c[1], c[2], c[3]])
	print("chunk build max %.1f ms" % world.chunk_stats["max_ms"])
	page.save_png(out + "interior_look_%s.png" % (args[0] if not args.is_empty() else "after"))
