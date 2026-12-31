extends SceneTree
## Pictures of every suburb building type, from outside and with the roof off, taken in the real game.
## Usage: python tools/suburb_templates.py   (writes build/showroom_suburb)
##        godot --path . --script res://tools/template_sheet.gd   (needs a window)
##        python tools/template_sheet.py   (puts the pictures on the contact sheets)

const SIZE := Vector2i(720, 540)
const PORT := 8939
const MAP := "../build/showroom_suburb"  # seen from res://maps

var out := ""
var world: Node
var player
var cam: Camera3D
var booted := false
var shots: Array = []  # {name, rect: Rect2, open: bool}
var shot := -1
var wait := 0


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
	if shot < 0:
		cam = Camera3D.new()
		cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		cam.far = 600.0
		world.add_child(cam)
		RenderingServer.frame_pre_draw.connect(_dress)
		_next()
		return false
	if not world._wanted.is_empty():
		wait = 0
		return false
	wait += 1
	if wait < 150:  # a jump across the map brings up the loading screen, which then fades
		return false
	var s: Dictionary = shots[shot]
	var path := out.path_join("%s_%s.png" % [s["name"], "in" if s["open"] else "out"])
	var err := root.get_texture().get_image().save_png(path)
	print("%s %s" % ["wrote" if err == OK else "FAILED to write", path])
	_next()
	return false


func _boot() -> void:
	out = ProjectSettings.globalize_path("res://build/screenshots/sheet")
	DirAccess.make_dir_recursive_absolute(out)
	var dir := "res://build/showroom_suburb"
	var layout: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(dir + "/map.json"))
	var templates: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(dir + "/buildings.json"))
	for b in layout["large"]:
		var name: String = b["template"]
		var bare := name.trim_suffix("_s")
		if bare == name and not name.begins_with("hall"):
			continue  # the other facings
		if bare.ends_with("_m"):
			continue  # mirrored copies
		var size: Array = templates[name]["size"]
		for open in [false, true]:
			shots.append({"name": bare, "rect": Rect2(b["x"], b["z"], size[0], size[1]), "open": open})
	var only := OS.get_cmdline_user_args()
	if not only.is_empty():
		shots = shots.filter(func(s): return s["name"] in only)
	DisplayServer.window_set_size(SIZE)
	root.content_scale_size = SIZE
	root.get_node("/root/Settings").view_distance = 2
	root.get_node("/root/GameState").map_name = MAP
	root.get_node("/root/SaveSystem").dir = "user://screenshot_saves"  # never touch real saves
	var net = root.get_node("/root/Net")
	net.pending_load = {}
	net.host(PORT, 1, true)
	change_scene_to_file("res://scenes/world.tscn")


func _next() -> void:
	shot += 1
	wait = 0
	if shot >= shots.size():
		quit(0)
		shot -= 1
		wait = -1000000
		return
	var r: Rect2 = shots[shot]["rect"]
	player.position = Vector3(r.get_center().x, 0.0, r.end.y + 8.0)


## Just before drawing, after the world has done its own roofs: the camera, and the roof off for an inside picture.
func _dress() -> void:
	if shot < 0 or shot >= shots.size() or player == null:
		return
	var s: Dictionary = shots[shot]
	var r: Rect2 = s["rect"]
	var look := r.get_center()
	cam.rotation = player.cam.rotation
	cam.position = Vector3(look.x, 1.0, look.y) + cam.basis.z * 200.0
	cam.size = maxf(r.size.x, r.size.y) * (0.82 if s["open"] else 0.95) + (2.0 if s["open"] else 5.0)
	cam.current = true
	world._env.fog_enabled = false
	player.visible = false
	player.hud.visible = false
	player.controls.visible = false

	for node in get_nodes_in_group("roofs") + get_nodes_in_group("storeys"):
		if world._footprint(node) == r:
			node.visible = not s["open"]
	for chunk in world._chunks.values():
		for e in chunk.get_meta("view"):
			if e["full"] == r and is_instance_valid(e["node"]):
				# every wall of the house comes down, so that nothing hides a room
				e["node"].set_cut(s["open"])
