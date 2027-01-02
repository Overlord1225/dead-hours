extends SceneTree
## Headless test of walking between floors on the lab map. Run with:
##   godot --headless --fixed-fps 60 --path <project> --script res://tests/floors_game.gd

const DriveHelper := preload("res://tests/drive_helper.gd")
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
	var v := dir.rotated(Vector3.UP, -player.cam_yaw)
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
	load("res://scripts/break_in.gd").forced = 0  # OPEN: no locked or boarded doors
	load("res://scripts/zombie.gd").stair_fall_chance = 0.0  # the follow checks need them to arrive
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
	# Not the carpenter: these walks are timed for the usual walking speed.
	player.create_character({"profession": "security_guard"})
	player.invulnerable = true
	await _frames(120)

	await _check_wall()
	await _check_corridors()
	await _check_walking()
	await _check_blocked()
	await _check_saving()
	await _check_no_floor()
	await _check_follow()
	await _check_visibility()
	await _check_fading()
	await _check_rooms()
	await _check_same_floor()
	_finish()


## A sedan at full throttle for 3 s into the lab map's wall (x = 48, from z = 4 to 20) stays on its side.
func _check_wall() -> void:
	world._spawn_timer = 1.0e9
	for z in get_nodes_in_group("zombies"):
		z.queue_free()
	await _put(Vector3(38, 0, 14))
	await _frames(60)
	world.vehicle_state["v_wall"] = {"type": "sedan", "seats": world._new_seats("sedan"), "hp": 100.0, "flipped": false,
		"keyed": false, "locked": false, "pos": Vector3(38, 0, 12), "rot": PI * 0.5, "fuel": 20.0, "driver": 0, "touched": false}
	world._stream_vehicle.rpc("v_wall", true)
	await _frames(3)
	world.request_enter.rpc_id(1, "v_wall", false)
	await _frames(3)
	var car: Node3D = player.driving
	check("the player drives the test sedan", car != null)
	if car == null:
		return
	for i in 180:
		player.controls.move_vector = DriveHelper.input_for(car, 60.0, 12.0, 100.0)
		await physics_frame
	player.controls.move_vector = Vector2.ZERO
	check("the sedan reached the wall and stayed on its side", car.position.x > 44.0 and car.position.x < 48.0, str(car.position))
	player.exit_vehicle()
	await _frames(10)
	world._stream_vehicle.rpc("v_wall", false)
	world.vehicle_state.erase("v_wall")
	await _frames(3)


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
				await _walk(push, 57)
			await _walk(DOWN, 240, func(): return player.position.z >= 16.5)
			check(name + ": walks south", _at_height(y) and player.position.z >= 16.5, str(player.position))
			if push != null:
				await _walk(UP, 120, func(): return player.position.z <= 12.5)
				await _walk(push, 57)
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


# ---------------------------------------------------------------- zombies following

func _shut_doors() -> void:
	for d in get_nodes_in_group("doors"):
		world._apply_door(d.id, false, 0)


func _near_player(zed: Node3D) -> bool:
	return absf(zed.position.y - player.position.y) < 0.7 and zed.position.distance_to(player.position) <= 1.5


## Puts the player at `at` and a zombie at `from`, keeps telling the zombie where the player is for up to 30 s.
func _follows(label: String, ename: String, from: Vector3, at: Vector3) -> void:
	_shut_doors()
	await _put(at)
	await _frames(60)  # the path grids follow the player into its chunk
	var zed := _zombie(ename, from)
	zed.set_physics_process(true)
	for i in 1800:
		if _near_player(zed):
			break
		if i % 60 == 0:
			zed.hear(at)
		await physics_frame
	check(label, _near_player(zed), "zombie %s, player %s" % [zed.position, player.position])
	zed.queue_free()
	await _frames(3)


## A zombie at `from` sees the player at the start of `route`, who then walks it at full speed. Nothing makes a noise.
func _chases(label: String, ename: String, from: Vector3, route: Array) -> void:
	_shut_doors()
	await _put(route[0])
	await _frames(60)
	var zed := _zombie(ename, from)
	zed.rotation.y = atan2(route[0].x - from.x, route[0].z - from.z)
	zed.set_physics_process(true)
	await _frames(5)
	for i in range(1, route.size()):
		var to := Vector2(route[i].x, route[i].z)
		var flat := Vector2(player.position.x, player.position.z)
		while flat != to:
			flat = flat.move_toward(to, player.SPEED / 60.0)
			var next := Vector3(flat.x, player.position.y, flat.y)
			next.y = world.height_at(next)
			player.position = next
			await physics_frame
	check(label + ": the player walked to the other floor", absf(player.position.y - route[-1].y) < 0.05, str(player.position))
	for i in 1800:
		if _near_player(zed):
			break
		await physics_frame
	check(label, _near_player(zed), "zombie %s, player %s" % [zed.position, player.position])
	zed.queue_free()
	await _frames(3)


func _upper_cells() -> Array:
	var out: Array = []
	for f in [1, 2]:
		for x in range(4, 21):
			for z in range(6, 21):
				out.append(world.is_solid_cell(Vector2i(x, z), f))
	return out


func _check_follow() -> void:
	world._spawn_timer = 1.0e9
	for z in get_nodes_in_group("zombies"):
		z.queue_free()
	player.set_physics_process(false)  # the player stays where each check puts it

	await _put(Vector3(12, 0, 16))
	await _frames(60)
	check("upstairs the floor of a building is open to paths", not world.is_solid_cell(Vector2i(12, 12), 1))
	check("upstairs the walls block paths", world.is_solid_cell(Vector2i(13, 12), 1))
	check("upstairs there is no path outside a building", world.is_solid_cell(Vector2i(2, 22), 1))
	check("there is no third floor over a two storey house", world.is_solid_cell(Vector2i(12, 12), 2))
	var before := _upper_cells()
	world._unload_chunk(Vector2i(0, 0))
	check("unloading a chunk closes its upper floor", world.is_solid_cell(Vector2i(12, 12), 1))
	await _frames(120)
	check("reloading a chunk leaves the upper grid as before", _upper_cells() == before)

	await _follows("a zombie follows from the front door to upstairs", "Z910", Vector3(12, 0, 20), Vector3(12, 2.8, 11))
	await _follows("a zombie follows from upstairs to the ground", "Z911", Vector3(12, 2.8, 11), Vector3(14, 0, 16))
	await _follows("a zombie follows from the ground to the third storey", "Z912", Vector3(-16, 0, 20), Vector3(-13, 5.6, 14))
	await _follows("a zombie follows from the third storey to the ground", "Z913", Vector3(-13, 5.6, 14), Vector3(-10, 0, 16))
	await _follows("a zombie half way up turns round for a player on the ground", "Z914", Vector3(9.5, 1.4, 12.5), Vector3(14, 0, 16))
	await _follows("a zombie on the stairs does not stick to the side wall", "Z915", Vector3(9.5, 1.2, 13), Vector3(12, 0, 13))
	await _follows("a zombie on the stairs carries on to a player upstairs", "Z916", Vector3(9.5, 1.6, 12), Vector3(12, 2.8, 12))
	await _follows("a zombie beside the stairs goes round to a player on them", "Z917", Vector3(12, 0, 13), Vector3(9.5, 1.2, 13))
	await _follows("a zombie upstairs bashes a room door to reach the player", "Z918", Vector3(11, 2.8, 15), Vector3(16, 2.8, 15))

	# A zombie that was chasing by sight goes on up after the player, with no noise to tell it.
	_shut_doors()
	await _put(Vector3(12, 0, 14))
	var zed := _zombie("Z919", Vector3(12, 0, 16))
	zed.rotation.y = PI
	zed.set_physics_process(true)
	await _frames(5)
	player.position = Vector3(12, 2.8, 11)
	for i in 1800:
		if _near_player(zed):
			break
		await physics_frame
	check("a zombie follows a player it saw go upstairs", _near_player(zed), str(zed.position))
	zed.queue_free()
	await _frames(3)
	await _chases("a zombie chases a walking player upstairs", "Z920", Vector3(9.5, 0, 17.5),
		[Vector3(9.5, 0, 16.5), Vector3(9.5, 2.8, 9.3), Vector3(12, 2.8, 9.3), Vector3(12, 2.8, 12)])
	await _chases("a zombie chases a walking player downstairs", "Z921", Vector3(12, 2.8, 9.3),
		[Vector3(9.8, 2.8, 9.3), Vector3(9.5, 0, 16), Vector3(14, 0, 16)])
	_shut_doors()
	# A crate on the middle cell at the foot of the stairs: the flight is 3 m wide, so there is a way round it.
	world._apply_built.rpc(9001, "crate", Vector3(9.5, 0, 15.5), 0.0, 1, {})
	await _follows("a zombie goes round a crate at the foot of the stairs", "Z922", Vector3(12, 0, 20), Vector3(12, 2.8, 11))
	await _follows("a zombie coming down goes round a crate at the foot of the stairs", "Z923", Vector3(12, 2.8, 11), Vector3(14, 0, 16))
	world._remove_built.rpc(9001)
	await _frames(3)

	# Nothing may be dropped on a flight itself: it would be buried in the steps or float over them.
	for c in [["low on the stairs", 9001, Vector3(9.5, 0.7, 13.75), 0.0], ["high on the stairs", 9002, Vector3(9.5, 2.1, 11.25), 2.8]]:
		world.request_drop.rpc_id(1, "crackers", 1, 0, c[2])
		var gid: int = world._next_id - 1
		var at: Vector3 = world.ground[gid]["pos"]
		check("an item dropped %s lies on a floor" % c[0], absf(at.y - c[3]) < 0.05, str(at))
		check("an item dropped %s lies off the flight, beside its middle" % c[0],
			not HOUSE_FLIGHT.has_point(Vector2(at.x, at.z)) and absf(absf(at.x - 9.5) - 1.0) < 0.05, str(at))
		var bid: int = world.spawn_loot_bag(c[2], "someone", [])
		check("a loot bag dropped %s lies there too" % c[0], world.built[bid]["pos"] == at, str(world.built[bid]["pos"]))
		world._remove_built.rpc(bid)
	_shut_doors()
	player.set_physics_process(true)
	await _frames(3)


func _check_visibility() -> void:
	var zed = world.ZOMBIE_SCENE.instantiate()
	zed.name = "Z900"
	zed.set_meta("kind", "zombie")
	zed.position = Vector3(13, 0, 12)
	world.entities.add_child(zed, true)
	zed.set_physics_process(false)
	var other = world.PLAYER_SCENE.instantiate()
	other.name = "2"
	other.position = Vector3(11, 2.8, 12)  # in the upstairs hall, as the player will be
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
	check("on the ground a friend upstairs is still seen through the floor", other.visible and other.shows_through())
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


# ---------------------------------------------------------------- rooms in sight

func _check_rooms() -> void:
	_shut_doors()
	# house2 spans x 6..18, z 8..18; upstairs a hall (x 6..13), a bedroom and a bathroom east of it, doors shut.
	var bedroom := Vector3(15, 2.8, 10)
	await _put(Vector3(12, 2.8, 16))
	check("the hall is in sight", world.can_see(Vector3(9, 2.8, 16)))
	check("the room behind a shut door is not", not world.can_see(bedroom))
	var door := _door_at(Vector3(13, 2.8, 10))
	world._apply_door.rpc(door.id, true, 0)
	await _frames(12)
	check("an open door shows the room behind it", world.can_see(bedroom))
	world._apply_door.rpc(door.id, false, 0)
	await _frames(12)
	check("shut again, nobody in it is in sight", not world.can_see(bedroom))

	# The front door of the ground floor, at (12, 18).
	var out := Vector3(12, 0, 20)
	await _put(Vector3(12, 0, 16))
	check("outside is not in sight behind a shut front door", not world.can_see(out))
	var front := _door_at(Vector3(12, 0, 18))
	world._apply_door.rpc(front.id, true, 0)
	await _frames(12)
	check("and is through the open one", world.can_see(out))
	world._apply_door.rpc(front.id, false, 0)
	await _frames(3)


# ---------------------------------------------------------------- fading walls

## The walls and doors faded now, as sorted "x,y,z" of their positions.
func _faded() -> Array:
	var out: Array = []
	for chunk in world._chunks.values():
		for e in chunk.get_meta("view"):
			if e["node"].cut:
				var p: Vector3 = e["node"].position
				out.append(Vector3i(roundi(p.x), floori(p.y / 2.8), roundi(p.z)))
	out.sort()
	return out


## True if a faded wall or door lies across the flat line from `a` to `b` on floor `f`.
func _fades(a: Vector2, b: Vector2, f: int) -> bool:
	for chunk in world._chunks.values():
		for e in chunk.get_meta("view"):
			if e["floor"] == f and e["node"].cut and e["rect"].intersects(Rect2(a, b - a).abs().grow(0.01)):
				return true
	return false


func _check_fading() -> void:
	# house2 spans x 6..18, z 8..18.
	await _put(Vector3(14, 0, 16))
	check("the wall south of the player is faded", _fades(Vector2(14, 17), Vector2(14, 19), 0), str(_faded()))
	check("the wall north of the player is not", not _fades(Vector2(14, 7), Vector2(14, 9), 0), str(_faded()))
	var ray := PhysicsRayQueryParameters3D.create(Vector3(14, 1, 16), Vector3(14, 1, 20))
	ray.exclude = [player.get_rid()]
	var hit: Dictionary = player.get_world_3d().direct_space_state.intersect_ray(ray)
	check("a faded wall still stops a ray", not hit.is_empty() and absf(hit["position"].z - 18.0) < 0.3
		and hit["collider"].get("cut") == true, str(hit))
	await _put(Vector3(14, 2.8, 16))
	check("upstairs only that floor's walls fade", not _faded().is_empty()
		and _faded().all(func(p): return p.y == 1), str(_faded()))
	await _put(Vector3(2, 0, 22))
	check("after leaving no wall is faded", _faded().is_empty(), str(_faded()))
	await _put(Vector3(12, 0, 17.8))  # in the front doorway
	var first := _faded()
	var steady := not first.is_empty()
	for i in 30:
		await _frames(1)
		steady = steady and _faded() == first
	check("standing in the doorway never changes what is faded", steady, str(first))
	await _check_fading_outside()
	# hall2 spans x -10..10, z 36..48: its south wall is in two chunks.
	await _put(Vector3(-1, 0, 46))
	check("a building across a chunk border fades walls of both chunks",
		_fades(Vector2(-1.5, 47), Vector2(-1.5, 49), 0) and _fades(Vector2(1, 47), Vector2(1, 49), 0), str(_faded()))
	await _put(Vector3(2, 0, 22))


## The roof over `at`.
func _roof(at: Vector2) -> Node3D:
	for roof in get_nodes_in_group("roofs"):
		if roof.get_meta("rect").has_point(at):
			return roof
	return null


## Outdoors every building stays whole, also one between the camera and the player: house2 spans x 6..18, z 8..18.
func _check_fading_outside() -> void:
	var house := Vector2(12, 12)
	# north of it facing its far side, west of it, south of it, and away from every building
	for at in [Vector3(14, 0, 6.5), Vector3(4.5, 0, 12), Vector3(14, 0, 20), Vector3(2, 0, 22)]:
		await _put(at)
		check("outside at %s no wall is cut and the house is whole" % at,
			_faded().is_empty() and _roof(house).visible and _storey(house, 1).visible, str(_faded()))


# ---------------------------------------------------------------- same-floor rules

func _zombie(ename: String, pos: Vector3) -> Node3D:
	var z = world.ZOMBIE_SCENE.instantiate()
	z.name = ename
	z.set_meta("kind", "zombie")
	z.position = pos
	world.entities.add_child(z, true)
	z.set_physics_process(false)
	return z


## Lets `zed` think for a while beside the player, who stands at `at`. Returns [health lost, metres the zombie moved].
func _encounter(zed: Node3D, zpos: Vector3, at: Vector3) -> Array:
	player.position = at
	player.health = 100.0
	zed.position = zpos
	zed.rotation.y = atan2(at.x - zpos.x, at.z - zpos.z)  # facing the player
	zed._investigate_t = 0.0
	zed._wander = Vector3.ZERO
	zed._wander_t = 100.0
	zed._bite_cd = 0.0
	zed.set_physics_process(true)
	await _frames(30)
	zed.set_physics_process(false)
	var from := Vector2(zpos.x, zpos.z)
	return [100.0 - player.health, from.distance_to(Vector2(zed.position.x, zed.position.z))]


func _check_fight() -> void:
	var zed := _zombie("Z901", Vector3(12, 0, 16))
	player.invulnerable = false
	var r: Array = await _encounter(zed, Vector3(12, 0, 16), Vector3(12.6, 2.8, 16))
	check("a zombie does not bite a player upstairs", r[0] == 0.0, str(r))
	r = await _encounter(zed, Vector3(12, 0, 13), Vector3(12, 2.8, 17))
	check("a zombie does not see a player upstairs", r[1] < 0.05, str(r))
	# On the flight, 1.3 m above the player.
	r = await _encounter(zed, Vector3(9.5, 1.3, 12.68), Vector3(9.5, 0, 13.4))
	check("half a flight apart a zombie still bites", r[0] > 0.0, str(r))
	r = await _encounter(zed, Vector3(9.5, 1.3, 12.68), Vector3(9.5, 0, 17))
	check("half a flight apart a zombie still sees", r[1] > 0.3, str(r))
	player.invulnerable = true
	player.health = 100.0
	player.wounds.clear()
	player.infected = false

	player.inv.equipped = {}
	player.aiming = true
	player.aim_dir = Vector3(0, 0, 1)
	player.position = Vector3(12, 0, 15)
	for c in [["melee does not hit upstairs", 2.8, false], ["melee hits half a flight up", 1.3, true]]:
		zed.position = Vector3(12, c[1], 16)
		zed.hp = 50
		zed.get_up()
		player._attack()
		check(c[0], (zed.hp < 50) == c[2], str(zed.hp))
	player.position = Vector3(12, 0, 13)  # inside the house with the target, no wall between
	player.inv.add("pistol", 1)
	player.inv.add("ammo_9mm", 10)
	for s in player.inv.stacks:
		if s["id"] == "pistol":
			player.inv.equipped = s
			s["dur"] = root.get_node("/root/ItemDB").with_loaded(int(s["dur"]), 5)
	for c in [["a shot does not hit upstairs", 2.8, false], ["a shot hits half a flight up", 1.3, true]]:
		zed.position = Vector3(12, c[1], 17)
		zed.hp = 50
		player._recoil = 0.0
		player._moving = false
		player.aim_dir = Vector3(0, 0, 1)
		zed.get_up()
		player._settle_t = float(player.weapon_stats()["settle"])
		player._attack()
		check(c[0], (zed.hp < 50 or zed.is_queued_for_deletion()) == c[2], str(zed.hp))
	player.inv.equipped = {}
	zed.get_up()

	zed.position = Vector3(12, 2.8, 16)
	zed._investigate_t = 0.0
	world.noise.rpc_id(1, Vector3(12, 0, 16), 10.0)
	check("a zombie upstairs hears a noise downstairs", zed._investigate_t > 0.0)
	zed.queue_free()
	await _frames(3)


func _near_item(at: Vector3, gid: int) -> bool:
	player.position = at
	var spot: Vector3 = world._ground_nodes[gid].position
	player.rotation.y = atan2(spot.x - at.x, spot.z - at.z)
	player._update_near()
	return player._near != null and player._near == world._ground_nodes.get(gid)


func _door_at(pos: Vector3) -> Node:
	for d in get_nodes_in_group("doors"):
		if d.global_position.distance_to(pos) < 0.5:
			return d
	return null


func _check_reach() -> void:
	world._apply_ground(910, "crackers", 1, 0, Vector3(11, 0, 16))
	check("USE ignores an item on the floor below", not _near_item(Vector3(11, 1.5, 15.4), 910))
	check("USE reaches an item half a flight down", _near_item(Vector3(11, 1.3, 15.4), 910))
	world._remove_ground(910)

	world._apply_built(920, "workbench", Vector3(11.5, 0, 16.5), 0.0, 1, {})
	player.position = Vector3(11.5, 2.8, 16.5)
	check("a workbench downstairs is out of reach", not player.has_station("workbench"))
	player.position = Vector3(11.5, 1.3, 16.5)
	check("a workbench half a flight down is in reach", player.has_station("workbench"))
	world._remove_built(920)

	# A room door directly above the outer door of house2.
	var outer := _door_at(Vector3(12, 0, 18))
	check("house2 has an outer door", outer != null)
	if outer == null:
		return
	var above = world.DOOR_SCRIPT.new()
	above.id = "test_above"
	above.position = Vector3(12, 2.8, 17.7)  # short of the wall, which has no door upstairs
	world.add_child(above)
	world._apply_door(outer.id, false, 5)  # already barricaded, so only the one above is free
	player.inv.add("hammer", 1)
	player.inv.add("barricade_kit", 1)
	var kit: Dictionary = player.inv.stacks.filter(func(s): return s["id"] == "barricade_kit")[0]
	player.position = Vector3(12, 0, 17.3)
	player.use_stack(kit)
	player.finish_use()
	check("barricading ignores the door upstairs", above.barricade == 0 and player.inv.count_of("barricade_kit") == 1)
	player.position = Vector3(12, 1.5, 17.3)
	player.use_stack(kit)
	player.finish_use()
	check("barricading works on the door within half a flight", above.barricade > 0)
	world._apply_door(outer.id, false, 0)
	above.queue_free()
	await _frames(3)


func _check_drops() -> void:
	var here := Vector3(11, 2.8, 14)
	var gid: int = world._next_id
	world.request_drop.rpc_id(1, "crackers", 1, 0, here)
	check("an item dropped upstairs stays upstairs", world._ground_nodes.has(gid) and absf(world._ground_nodes[gid].position.y - 2.8) < 0.01)
	var low: int = world._next_id
	world.request_drop.rpc_id(1, "crackers", 1, 0, Vector3(11, 1.3, 14))
	check("an item dropped low on the stairs lands on the ground", world.ground[low]["pos"].y == 0.0)
	var high: int = world._next_id
	world.request_drop.rpc_id(1, "crackers", 1, 0, Vector3(11, 1.5, 14))
	check("an item dropped high on the stairs lands upstairs", absf(world.ground[high]["pos"].y - 2.8) < 0.01)
	var bag: int = world._next_id
	var cell := Vector2i(12, 14)
	var was_solid: bool = world.is_solid_cell(cell)
	# Eight different stacks: the death penalty takes at most five, so a bag is always made.
	var carried: Array = ["crackers", "soda", "bandage", "cloth", "plank", "nails", "splint", "antibiotics"].map(
		func(id): return {"id": id, "count": 1, "dur": 0})
	world.request_death.rpc_id(1, Vector3(12.5, 2.8, 14.5), {"inv": {"stacks": carried}})
	check("a death bag made upstairs is upstairs", world._built_nodes.has(bag) and absf(world._built_nodes[bag].position.y - 2.8) < 0.01)
	check("a bag upstairs does not block the ground under it", world.is_solid_cell(cell) == was_solid)
	player.position = Vector3(11, 0, 16)
	await _frames(3)
	check("on the ground a bag upstairs is not drawn", not world._built_nodes[bag].visible)
	var data: Dictionary = JSON.parse_string(JSON.stringify(world._save_data()))
	world._load_save(data)
	check("saved drops and bags stay upstairs", absf(world.ground[gid]["pos"].y - 2.8) < 0.01 and absf(world.built[bag]["pos"].y - 2.8) < 0.01)
	world._remove_built(bag)
	for id in [gid, low, high]:
		world._remove_ground(id)


func _check_placing() -> void:
	player.inv.clear()
	player.inv.add("hammer", 1)
	for id in ["wall_kit", "crate_kit", "seed_potato"]:
		player.position = Vector3(11, 2.8, 14)
		player.inv.add(id, 1)
		var stack: Dictionary = player.inv.stacks.filter(func(s): return s["id"] == id)[0]
		var before: int = world.built.size()
		player.hud.toast("")
		player.use_stack(stack)
		check("%s upstairs is refused and kept" % id, player.inv.count_of(id) == 1 and world.built.size() == before
			and player.hud._toast.text == "Only on the ground floor", player.hud._toast.text)
	var count: int = world.built.size()
	world.request_place.rpc_id(1, "crate", Vector3(11.5, 2.8, 14.5), 0.0, 0, {})
	check("the host refuses to place upstairs", world.built.size() == count)
	player.position = Vector3(2, 0, 22)
	player.inv.add("crate_kit", 1)
	player.use_stack(player.inv.stacks.filter(func(s): return s["id"] == "crate_kit")[0])
	check("placing on the ground still works", world.built.size() == count + 1)


func _check_beds() -> void:
	var upstairs: Array = world.container_meta.values().filter(func(m): return m.get("floor", 0) == 1)
	check("containers know their floor", not upstairs.is_empty())
	var net = root.get_node("/root/Net")
	world.container_meta["test_bed"] = {"kind": "bed", "table": "bed", "tags": [], "pos": Vector2(11, 14), "floor": 1}
	player.position = Vector3(12, 2.8, 14)
	world.request_claim_bed.rpc_id(1, "test_bed")
	check("the claimed bed keeps its floor", world.beds.get(net.player_uid, {}).get("floor") == 1, str(world.beds))
	world._apply_built(930, "crate", Vector3(11.5, 0, 14.5), 0.0, 1, {})  # under the bed, not on it
	var data: Dictionary = JSON.parse_string(JSON.stringify(world._save_data()))
	world._load_save(data)
	check("a saved bed keeps its floor", world.beds.get(net.player_uid, {}).get("floor") == 1)
	player.position = Vector3(2, 0, 22)
	net.rules["respawn"] = true  # a host starts with permadeath on
	player.respawn()
	await _frames(3)
	check("respawning at an upstairs bed wakes the player upstairs", _at_height(2.8), str(player.position))
	data["beds"][net.player_uid].erase("floor")
	world._load_save(data)
	check("a bed from an old save is on the ground", world.beds[net.player_uid]["floor"] == 0)


func _check_same_floor() -> void:
	world._spawn_timer = 1.0e9
	for z in get_nodes_in_group("zombies"):
		z.queue_free()
	world.entities.get_node("2").queue_free()
	world._remove_ground(900)
	await _put(Vector3(12, 0, 16))
	player.set_physics_process(false)  # the checks below hold the player at heights of their own
	await _check_fight()
	await _check_reach()
	await _check_drops()
	_check_placing()
	await _check_beds()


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
