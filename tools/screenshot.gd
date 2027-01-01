extends SceneTree
## Runs the real game windowed, hosts a solo world on a map and saves screenshots to build/screenshots/.
## Usage: godot --path . --script res://tools/screenshot.gd -- [map] [x,z[,size] ...]
## Without spots it picks them itself: street, inside, behind, door and block for the suburb (plus mall, the largest
## building of the map), street and block for other maps. A spot puts the player at x,z; size (m of view height)
## zooms out. Needs a window: do not pass --headless. Saves go to user://screenshot_saves, never the real ones.

const SIZE := Vector2i(1600, 720)
const PORT := 8937  # not the game port, so a running game does not block it
const SEARCH := 4  # chunks around the spawn searched for buildings
const BLOCK_VIEW := 60.0  # m
const DIRS := {"n": Vector2(0, -1), "s": Vector2(0, 1), "w": Vector2(-1, 0), "e": Vector2(1, 0)}

var map_name := "suburb"
var shots: Array = []  # {name, at: Vector2 (the player), view: float (0 = the player camera), look: Vector2, door: String}
var out := ""
var world: Node
var player
var zoom_cam: Camera3D
var booted := false
var shot := -1
var wait := 0
var door_asked := false


func _process(_delta: float) -> bool:
	if not booted:
		booted = true
		_boot()
		return false
	world = current_scene
	if world == null or world.name != "World":
		return false
	_hold_still()
	if player == null:
		player = get_first_node_in_group("local_player")
		if player != null:
			player.create_character({"profession": "carpenter", "gender": "male", "hair_style": "short"})
			player.invulnerable = true
			player.collision_mask = 0  # a spot may be inside a piece of furniture
		return false
	if world.loading:
		return false
	if shot < 0:
		if shots.is_empty():
			_pick_shots()
		_next_shot()
		return false
	if not world._wanted.is_empty():
		wait = 0
		return false
	wait += 1
	var s: Dictionary = shots[shot]
	if wait == 30 and s.get("door", "") != "" and not door_asked:
		door_asked = true
		if not world.door_state.get(s["door"], false):
			world.request_door.rpc_id(1, s["door"])
	if wait < 90:  # roofs, wall cuts and sight lines settle
		return false
	var path := out.path_join("%s_%s.png" % [map_name, s["name"]])
	var err := root.get_texture().get_image().save_png(path)
	print("%s %s at %s" % ["wrote" if err == OK else "FAILED to write", path, s["at"]])
	print("  draw calls %d, primitives %d, chunk build max %.1f ms" % [
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME), world.chunk_stats["max_ms"]])
	_next_shot()
	return false


func _boot() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		map_name = args[0]
	for i in range(1, args.size()):
		var p := args[i].split_floats(",")
		if p.size() >= 2:
			shots.append({"name": "spot%d" % i, "at": Vector2(p[0], p[1]), "view": p[2] if p.size() > 2 else 0.0})
	out = ProjectSettings.globalize_path("res://build/screenshots")
	DirAccess.make_dir_recursive_absolute(out)
	DisplayServer.window_set_size(SIZE)
	root.get_node("/root/Settings").view_distance = 2  # the largest, not saved
	root.get_node("/root/GameState").map_name = map_name
	root.get_node("/root/SaveSystem").dir = "user://screenshot_saves"  # never touch real saves
	var net = root.get_node("/root/Net")
	net.pending_load = {}
	var err: int = net.host(PORT, 1, true)
	if err != OK:
		push_error("Could not host: %s" % error_string(err))
		quit(1)
		return
	change_scene_to_file("res://scenes/world.tscn")


## Noon, clear sky, no zombies.
func _hold_still() -> void:
	var state := root.get_node("/root/GameState")
	state.time = 12.0
	state.weather = "clear"
	state.weather_until = 1e9
	world._spawn_timer = 1e9
	for z in get_nodes_in_group("zombies").filter(func(n): return n.scene_file_path != ""):  # playtest dummies stay
		z.queue_free()


func _next_shot() -> void:
	shot += 1
	wait = 0
	door_asked = false
	if shot >= shots.size():
		quit(0)
		set_process_frame_off()
		return
	var s: Dictionary = shots[shot]
	var at: Vector2 = s["at"]
	player.position = Vector3(at.x, 0.0, at.y)
	if zoom_cam == null:
		zoom_cam = Camera3D.new()
		zoom_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		zoom_cam.far = 600.0
		world.add_child(zoom_cam)
	if s["view"] > 0.0:
		zoom_cam.size = s["view"]
		zoom_cam.rotation = player.cam.rotation
		var look: Vector2 = s.get("look", at)
		zoom_cam.position = Vector3(look.x, 0.0, look.y) + zoom_cam.basis.z * 200.0
		zoom_cam.current = true
	else:
		player.cam.current = true
	world._env.fog_enabled = s["view"] <= 0.0  # fog by distance would wash out a zoomed-out view


func set_process_frame_off() -> void:
	shot = shots.size() - 1
	wait = -1000000  # quit() takes effect at the end of the frame: take no more pictures


## The buildings near `at`, nearest first.
func _buildings_near(at: Vector3) -> Array:
	var found := {}  # full rect -> building
	var c: Vector2i = world.map.chunk_of(at)
	for x in range(-SEARCH, SEARCH + 1):
		for z in range(-SEARCH, SEARCH + 1):
			var chunk := c + Vector2i(x, z)
			if not world.map.in_bounds(chunk):
				continue
			for b in world.map.plan(chunk)["buildings"]:
				var full: Rect2i = b.get("full", b["rect"])
				if not found.has(full):
					found[full] = {"full": full, "kind": str(b["kind"]), "doors": []}
				found[full]["doors"].append_array(b["doors"])
	var list: Array = found.values()
	var here := Vector2(at.x, at.z)
	list.sort_custom(func(a, b): return Rect2(a["full"]).get_center().distance_squared_to(here) \
		< Rect2(b["full"]).get_center().distance_squared_to(here))
	return list


func _pick_shots() -> void:
	var spawn: Vector3 = world.map.spawn_points[0]
	var street := Vector2(spawn.x, spawn.z)
	if map_name == "city":
		spawn = Vector3(-268, 0, -29)  # the city's spawns are on its wooded edge: this is a downtown street
		street = Vector2(spawn.x, spawn.z)
	shots.append({"name": "street", "at": street, "view": 0.0})
	var near := _buildings_near(spawn)
	if near.is_empty():
		return
	var houses := near.filter(func(b): return "house" in b["kind"] and not b["doors"].is_empty())
	if houses.is_empty():
		houses = near.filter(func(b): return not b["doors"].is_empty())
	var block := Rect2(near[0]["full"])
	if map_name != "suburb":
		shots.append({"name": "block", "at": street, "view": BLOCK_VIEW})
		return
	if not houses.is_empty():
		var house: Dictionary = houses[0]
		var r := Rect2(house["full"])
		block = r
		shots.append({"name": "inside", "at": r.get_center(), "view": 0.0})
		# The camera looks towards -x -z, so that side of a building is behind it.
		shots.append({"name": "behind", "at": Vector2(r.position.x - 1.0, r.get_center().y), "view": 0.0})
		# A door in a far wall (n or w) is not cut down, so it shows best from inside.
		for side in ["n", "w", "s", "e"]:
			var picked := false
			for h in houses.slice(0, 5):
				for d in h["doors"]:
					if d["side"] == side:
						shots.append({"name": "door", "at": Vector2(d["pos"]) - DIRS[side] * 2.0, "view": 0.0, "door": d["id"]})
						picked = true
						break
				if picked:
					break
			if picked:
				break
	# The player stands outdoors: indoors, everything else is darkened.
	shots.append({"name": "block", "at": block.end + Vector2(2, 2), "look": block.get_center(), "view": BLOCK_VIEW})
	var biggest := Rect2()
	for b in world.map.large_buildings():
		var r := Rect2(b["rect"])
		if r.get_area() > biggest.get_area():
			biggest = r
	if biggest.has_area():
		# Just off its +x +z corner: the whole building stays roofed.
		shots.append({"name": "mall", "at": biggest.end + Vector2(3, 3), "view": maxf(40.0, biggest.size.length())})
