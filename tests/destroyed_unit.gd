extends SceneTree
## Headless test of doors and windows torn out for good, and zombies getting in through them. Also takes pictures when
## run with a window. Run: godot --headless --fixed-fps 60 --path <project> --script res://tests/destroyed_unit.gd

const Windows := preload("res://scripts/windows.gd")
const BreakIn := preload("res://scripts/break_in.gd")

var fails := 0
var world
var p
var win := {}  # a ground floor window with room on both sides
var outside := Vector3.ZERO
var inside := Vector3.ZERO


func check(name: String, cond: bool, detail: String = "") -> void:
	if cond:
		print("PASS  ", name)
	else:
		fails += 1
		print("FAIL  ", name, "  ", detail)


func _initialize() -> void:
	_run()


func frames(n: int) -> void:
	for i in n:
		await physics_frame


func _find_window() -> void:
	var space: PhysicsDirectSpaceState3D = world.get_world_3d().direct_space_state
	for w in get_nodes_in_group("windowed_walls"):
		if w.global_position.y > 2.0:
			continue
		for spot: Vector2 in Windows.spots(w.global_position, w.size):
			var out := Vector3(w.outward.x, 0, w.outward.y)
			var at := Vector3(spot.x, 0, spot.y)
			var free := true
			for side in [0.75, -0.75]:
				var shape := SphereShape3D.new()
				shape.radius = 0.35
				var query := PhysicsShapeQueryParameters3D.new()
				query.shape = shape
				query.transform = Transform3D(Basis.IDENTITY, at + out * side + Vector3(0, 0.6, 0))
				query.exclude = [p.get_rid()]
				free = free and not space.intersect_shape(query).any(func(h): return h["collider"] is StaticBody3D)
			if not free or not world.is_indoors(at - out * 0.75) or world.is_indoors(at + out * 0.75):
				continue
			p.position = at + out * 0.75
			p.rotation.y = atan2(-out.x, -out.z)
			var found: Dictionary = world.window_near(p)
			await frames(2)
			if found.get("id", "") == Windows.id_of(spot, 0) and p._near == null:
				win = found
				outside = at + out * 0.75
				inside = at - out * 0.75
				return


func shot(name: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("user://destroyed_%s.png" % name)
	print("SHOT ", ProjectSettings.globalize_path("user://destroyed_%s.png" % name))


func zombie(at: Vector3) -> Node3D:
	world._spawn_entity("zombie", "9001", at)
	return world.entities.get_node("9001")


func _run() -> void:
	await process_frame
	root.get_node("/root/SaveSystem").dir = "user://destroyed_test_saves"  # never touch real saves
	root.get_node("/root/GameState").map_name = "town"
	Windows.forced = Windows.WHOLE
	BreakIn.forced = BreakIn.OPEN
	BreakIn.destroy_chance = 1.0
	var net = root.get_node("/root/Net")
	net.pending_load = {}
	net.host(18997, 1, true)
	change_scene_to_file("res://scenes/world.tscn")
	for i in 3000:
		await process_frame
		p = get_first_node_in_group("local_player")
		if p != null and current_scene._world_ready and not current_scene.loading:
			break
	world = current_scene
	p.create_character({"profession": "carpenter"})
	p.invulnerable = true
	world._spawn_timer = 1.0e9
	await frames(60)
	for z in get_nodes_in_group("zombies"):
		z.free()
	await _find_window()
	check("there is a window with room on both sides", not win.is_empty())

	# a zombie outside beats the window in, then climbs through it
	var out: Vector3 = (outside - inside).normalized()
	p.position = inside - out * 0.5
	p.rotation.y = atan2(out.x, out.z)
	var z := zombie(outside + out * 0.6)
	var climbed := false
	var seen_mid := false
	for i in 1500:
		z.hear(p.position)
		await physics_frame
		if z.climbing:
			climbed = true
			if not seen_mid and z._climb_t > 1.25:
				seen_mid = true
				await shot("climb")
		elif climbed:
			break
	var info: Dictionary = world.window_info(win["id"])
	check("the zombie's blows tear the window out", info["gone"] and info["broken"], str(info))
	check("it climbs in", climbed and world.is_indoors(z.position), "climbed=%s at=%s" % [climbed, z.position])
	await frames(30)
	await shot("window")
	world.request_board_window(win["id"], 40)
	check("a torn out window takes no boards", world.window_info(win["id"])["barricade"] == 0)
	z.free()

	# a door bashed in comes off its hinges
	var door: Node3D = null
	for d in get_nodes_in_group("doors"):
		if not d.id.contains("_r") and (door == null or d.global_position.distance_to(p.position) < door.global_position.distance_to(p.position)):
			door = d
	var front: Vector3 = door.global_transform * Vector3(0, 0, 1.6)
	var step := 1.0 if not world.is_indoors(front) else -1.0
	p.position = door.global_transform * Vector3(0.3, 0, -2.6 * step)
	for i in 40:
		world.bash("d:" + door.id, 1, door.global_transform * Vector3(0, 0, step))
		if world.door_info(door.id)["gone"]:
			break
	await frames(12)
	await shot("door_falling")
	await frames(90)
	await shot("door")
	check("the door is torn off and open", door.gone and door.open and world.door_info(door.id)["gone"])
	world.request_door(door.id)
	world.request_barricade(door.id, 20)
	check("it cannot be shut or boarded", world.door_info(door.id)["open"] and door.barricade == 0 and door.open)
	check("it falls away from the blows", signf(door._wreck.rotation.x) == -step, str(door._wreck.rotation))

	var data: Dictionary = JSON.parse_string(JSON.stringify(world._save_data()))
	world.door_gone = {}
	world.window_gone = {}
	world._load_save(data)
	check("both stay so after a load", world.door_info(door.id)["gone"] and world.window_info(win["id"])["gone"])
	_end()


func _end() -> void:
	print("FAILS ", fails)
	quit(1 if fails > 0 else 0)
