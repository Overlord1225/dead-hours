extends SceneTree
## Headless test of walking between floors on the lab map. Run with:
##   godot --headless --fixed-fps 60 --path <project> --script res://tests/floors_game.gd

const SAVE_DIR := "user://test_saves_floors"  # never the player's own saves
const HOUSE_FLIGHT := Rect2(8, 10, 3, 5)  # house2 at (6, 8): runs north, floor 0 to 1
const UP := Vector3(0, 0, -1)
const DOWN := Vector3(0, 0, 1)
const EAST := Vector3(1, 0, 0)
const WEST := Vector3(-1, 0, 0)

var fails := 0
var world
var player


func check(name: String, cond: bool, detail: String = "") -> void:
	if cond:
		print("PASS  ", name)
	else:
		fails += 1
		print("FAIL  ", name, "  ", detail)


func _initialize() -> void:
	_run()


func _frames(n: int) -> void:
	for i in n:
		await physics_frame
	await process_frame
	await process_frame


func _put(pos: Vector3) -> void:
	player.velocity = Vector3.ZERO
	player.position = pos
	await _frames(3)


## Pushes the touch stick towards the world direction `dir` for up to `frames`, or until `done` is true.
func _walk(dir: Vector3, frames: int, done: Callable = Callable()) -> void:
	var v := dir.rotated(Vector3.UP, -player.CAM_YAW)
	for i in frames:
		if done.is_valid() and done.call():
			break
		player.controls.move_vector = Vector2(v.x, v.z)
		await physics_frame
	player.controls.move_vector = Vector2.ZERO
	await _frames(2)


func _at_height(y: float) -> bool:
	return absf(player.position.y - y) < 0.05


func _storey(rect_point: Vector2, f: int) -> Node3D:
	for s in get_nodes_in_group("storeys"):
		if s.get_meta("floor") == f and s.get_meta("rect").has_point(rect_point):
			return s
	return null


func _run() -> void:
	await process_frame
	var saves = root.get_node("/root/SaveSystem")
	saves.dir = SAVE_DIR
	var gs = root.get_node("/root/GameState")
	gs.map_name = "lab"
	var net = root.get_node("/root/Net")
	net.pending_load = {}
	net.host()
	change_scene_to_file("res://scenes/world.tscn")
	for i in 600:
		await process_frame
		if current_scene != null and current_scene.name == "World" and get_first_node_in_group("local_player") != null:
			break
	world = current_scene
	player = get_first_node_in_group("local_player")
	check("local player exists on the lab map", player != null)
	if player == null:
		_finish()
		return
	player.create_character({"profession": "carpenter"})
	player.invulnerable = true
	await _frames(120)

	await _check_corridors()
	await _check_walking()
	await _check_blocked()
	await _check_saving()
	await _check_no_floor()
	await _check_visibility()
	_finish()


## Where a 1 m gap between two walls used to jam the player: each corridor that replaced one, both ways.
## [name, x of the middle of the corridor, floor]
const CORRIDORS := [
	["house2 west of the stairs", 7.0, 0], ["house2 west of the stairs", 7.0, 1],
	["tower3 west of the stairs", -21.0, 0], ["tower3 west of the stairs", -21.0, 1],
	["tower3 east of the stairs", -13.0, 1], ["tower3 east of the second stairs", -13.0, 2]]


func _check_corridors() -> void:
	for c in CORRIDORS:
		var y: float = c[2] * 2.8
		# Straight through, then pressed into either wall half way: it must still walk on.
		for push in [null, WEST, EAST]:
			var name := "%s, floor %d%s" % [c[0], c[2], "" if push == null else ", pressed %s" % ("west" if push == WEST else "east")]
			await _put(Vector3(c[1], y, 9))
			if push != null:
				await _walk(DOWN, 120, func(): return player.position.z >= 12.5)
				await _walk(push, 45)
			await _walk(DOWN, 240, func(): return player.position.z >= 16.5)
			check(name + ": walks south", _at_height(y) and player.position.z >= 16.5, str(player.position))
			if push != null:
				await _walk(UP, 120, func(): return player.position.z <= 12.5)
				await _walk(push, 45)
			await _walk(UP, 240, func(): return player.position.z <= 9.2)
			check(name + ": walks back north", _at_height(y) and player.position.z <= 9.2, str(player.position))


func _check_walking() -> void:
	await _put(Vector3(9.5, 0, 16))
	await _walk(UP, 120, func(): return player.position.z <= 12.5)
	check("half way along a flight is half a storey up", absf(player.position.y - 1.4) < 0.15, str(player.position))
	await _walk(UP, 120, func(): return player.position.z <= 9.2)
	check("walking up the flight ends upstairs", _at_height(2.8) and player.position.z <= 9.2, str(player.position))
	await _walk(DOWN, 180, func(): return player.position.z >= 16.0)
	check("walking back down ends on the ground", _at_height(0.0) and player.position.z >= 16.0, str(player.position))
	# A touch stick is rarely straight: a diagonal push slides along the flight wall and still gets up.
	await _put(Vector3(9.5, 0, 16))
	await _walk(Vector3(0.35, 0, -1).normalized(), 150, func(): return player.position.z <= 9.2)
	check("walking up at an angle still gets upstairs", _at_height(2.8), str(player.position))
	# The second flight of the three-storey building (tower3 at (-22, 8)), floor 1 to 2.
	await _put(Vector3(-15.5, 2.8, 16))
	await _walk(UP, 180, func(): return player.position.z <= 9.2)
	check("the second flight leads to the third storey", _at_height(5.6), str(player.position))
	await _walk(DOWN, 180, func(): return player.position.z >= 16.0)
	check("and back down to the second", _at_height(2.8), str(player.position))


func _blocked(name: String, from: Vector3, dir: Vector3) -> void:
	await _put(from)
	await _walk(dir, 90)
	var flat := Vector2(player.position.x, player.position.z)
	check(name, _at_height(from.y) and not HOUSE_FLIGHT.has_point(flat), str(player.position))


func _check_blocked() -> void:
	await _blocked("flight east side blocks on the ground", Vector3(12, 0, 12.5), WEST)
	await _blocked("flight west side blocks on the ground", Vector3(7.6, 0, 12.5), EAST)
	await _blocked("flight high end blocks on the ground", Vector3(9.5, 0, 8.9), DOWN)
	await _blocked("flight low end blocks upstairs", Vector3(9.5, 2.8, 16), UP)
	await _blocked("flight east side blocks upstairs", Vector3(12, 2.8, 12.5), WEST)
	await _blocked("flight west side blocks upstairs", Vector3(7.6, 2.8, 12.5), EAST)


## Saves at `pos`, moves away, loads and returns where the player ends up.
func _reload(pos: Vector3, unload_first: bool = false) -> Vector3:
	await _put(pos)
	var data: Dictionary = JSON.parse_string(JSON.stringify(player.to_save()))
	await _put(Vector3(2, 0, 22))
	if unload_first:
		world._unload_chunk(Vector2i(floori(pos.x / 32.0), floori(pos.z / 32.0)))
	player.load_save(data)
	await _frames(90)
	return player.position


func _check_saving() -> void:
	for spot in [
			["upstairs", Vector3(12, 2.8, 12)],
			["half way up the stairs", Vector3(9.5, 1.4, 12.5)],
			["near the top of the stairs", Vector3(9.5, 2.1, 11.25)],
			["half way up the second flight", Vector3(-15.5, 4.2, 12.5)],
			["on the third storey", Vector3(-11, 5.6, 15)]]:
		for unloaded in [false, true]:
			var got: Vector3 = await _reload(spot[1], unloaded)
			check("saved %s comes back at the same height%s" % [spot[0], " before the chunk is loaded" if unloaded else ""],
				got.distance_to(spot[1]) < 0.05, str(got))
	var high: Dictionary = player.to_save()
	high["pos"] = [2, 99, 22]
	player.load_save(high)
	check("a saved height is clamped to the top storey", player.position.y <= 5.6001, str(player.position))


func _check_no_floor() -> void:
	await _put(Vector3(2, 2.8, 22))
	check("upstairs height over the road comes down", _at_height(0.0), str(player.position))
	await _put(Vector3(2, 1.4, 22))
	check("half a flight over the road comes down", _at_height(0.0), str(player.position))
	await _put(Vector3(12, 5.6, 12))
	check("a floor the building does not have puts the player on the ground", _at_height(0.0), str(player.position))


func _check_visibility() -> void:
	var zed = world.ZOMBIE_SCENE.instantiate()
	zed.name = "Z900"
	zed.set_meta("kind", "zombie")
	zed.position = Vector3(13, 0, 12)
	world.entities.add_child(zed, true)
	zed.set_physics_process(false)
	var other = world.PLAYER_SCENE.instantiate()
	other.name = "2"
	other.position = Vector3(14, 2.8, 12)
	world.entities.add_child(other, true)
	world._apply_ground(900, "crackers", 1, 0, Vector3(12, 2.8, 14))
	var item: Node3D = world._ground_nodes[900]
	var house := Vector2(12, 12)
	var tower := Vector2(-16, 12)

	await _put(Vector3(12, 0, 16))
	check("a zombie on the player's floor is drawn", zed.visible)
	zed.position.y = 2.8
	other.show_bubble("up here")
	await _frames(3)
	check("on the ground a zombie upstairs is not drawn", not zed.visible)
	check("on the ground a player upstairs is not drawn", not other.visible)
	check("on the ground an item upstairs is not drawn", not item.visible)
	check("the storey above is hidden inside its building", not _storey(house, 1).visible)
	check("storeys of another building stay shown", _storey(tower, 1).visible and _storey(tower, 2).visible)
	zed.position.y = 1.2
	await _frames(3)
	check("a zombie less than half a storey up is drawn", zed.visible)

	await _put(Vector3(12, 2.8, 16))
	zed.position.y = 0.0
	await _frames(3)
	check("upstairs a zombie on the ground is drawn", zed.visible)
	check("upstairs a player on the same floor is drawn with the bubble", other.visible and other._bubble.visible)
	check("upstairs an item upstairs is drawn", item.visible)
	check("the storey the player is on is shown", _storey(house, 1).visible)
	other.position.y = 0.0
	other.show_bubble("down here")
	await _frames(3)
	check("a player below is drawn but the bubble is not", other.visible and not other._bubble.visible)

	await _put(Vector3(-12, 2.8, 15))
	check("on the second storey the third is hidden", _storey(tower, 1).visible and not _storey(tower, 2).visible)

	await _put(Vector3(2, 0, 22))
	check("outside, the storeys above are shown", _storey(house, 1).visible and _storey(tower, 2).visible)

	# A zombie on a flight stands on the slope.
	await _put(Vector3(12, 0, 16))
	zed.position = Vector3(9.5, 0, 12.5)
	zed.set_physics_process(true)
	await _frames(1)
	check("a zombie on a flight follows its height", zed.position.y > 1.0 and absf(zed.position.y - world.height_at(zed.position)) < 0.05,
		str(zed.position))


func _finish() -> void:
	var saves = root.get_node("/root/SaveSystem")
	if world != null:
		world._world_ready = false  # no save on the way out
	var d := DirAccess.open(SAVE_DIR)
	if d != null and saves.dir == SAVE_DIR:
		for f in d.get_files():
			d.remove(f)
		DirAccess.remove_absolute(SAVE_DIR)
	print("floors game done: %d failure(s)" % fails)
	quit(1 if fails > 0 else 0)
