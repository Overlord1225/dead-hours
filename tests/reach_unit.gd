extends SceneTree
## Headless reach test: melee, the attack wedge and USE stop at walls and shut doors.
## Run: godot --headless --path <project> --script res://tests/reach_unit.gd

const SPOT := Vector3(30, 0, 14)  # open ground on the lab map
const EAST := Vector3(1, 0, 0)

var fails := 0
var world
var p
var made := 0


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


func add(node: Node3D, at: Vector3) -> Node3D:
	node.position = at
	world.add_child(node)
	return node


func wall(at: Vector3) -> Node3D:
	var w = load("res://scripts/wall.gd").new()
	w.size = Vector3(0.3, 2.4, 6.0)
	return add(w, at + Vector3(0, 1.2, 0))


func box(kind: String, at: Vector3) -> Node3D:
	var c = load("res://scripts/container.gd").new()
	c.kind = kind
	made += 1
	c.id = "reach_%d" % made
	return add(c, at)


## One punch eastwards at a zombie `dist` m away; returns its hp afterwards.
func punch(at: Vector3, dist: float) -> int:
	p.position = at
	p.inv.equipped = {}
	var z = load("res://scripts/zombie.gd").new()
	made += 1
	z.name = "Reach%d" % made
	z.position = at + EAST * dist
	world.entities.add_child(z)
	z.set_physics_process(false)
	z.add_to_group("zombies")
	await frames(3)
	p.aiming = true
	p.aim_dir = EAST
	p._attack()
	await frames(3)
	var hp: int = z.hp
	z.free()
	return hp


## What USE would act on with the player at `at`, facing `face`.
func near(at: Vector3, face: Vector3) -> Node3D:
	p.position = at
	await frames(2)
	p.rotation.y = atan2(face.x - at.x, face.z - at.z)
	p._update_near()
	return p._near


func _run() -> void:
	await process_frame
	root.get_node("/root/SaveSystem").dir = "user://reach_test_saves"  # never touch real saves
	root.get_node("/root/GameState").map_name = "lab"
	var net = root.get_node("/root/Net")
	net.pending_load = {}
	net.host(18983, 1, true)
	change_scene_to_file("res://scenes/world.tscn")
	for i in 1200:
		await process_frame
		p = get_first_node_in_group("local_player")
		if p != null and current_scene._world_ready:
			break
	check("lab world loads", p != null)
	if p == null:
		_end()
		return
	world = current_scene
	p.create_character({"profession": "carpenter"})
	p.invulnerable = true
	world._spawn_timer = 1.0e9
	p.position = SPOT
	await frames(120)
	for z in get_nodes_in_group("zombies"):
		z.free()

	check("a punch hits a zombie in the open", await punch(SPOT, 1.2) < 100)
	var w := wall(SPOT + Vector3(0.6, 0, 0))
	await frames(2)
	check("a punch does not go through a wall", await punch(SPOT, 1.2) == 100)
	check("the attack wedge stops at the wall", p.wall_reach(EAST, 1.5) < 0.6, str(p.wall_reach(EAST, 1.5)))
	check("the wedge is full length away from it", p.wall_reach(-EAST, 1.5) == 1.5, str(p.wall_reach(-EAST, 1.5)))

	var bed := box("bed", SPOT + Vector3(1.7, 0, 0))
	check("USE does not reach a bed behind a wall", await near(SPOT, bed.position) != bed and p.near_verb != "SLEEP", p.near_verb)
	check("USE reaches the bed from its own side", await near(SPOT + Vector3(1.7, 0, 1.3), bed.position) == bed)
	w.free()
	check("USE reaches the bed once the wall is gone", await near(SPOT, bed.position) == bed)
	check("USE ignores what one has turned away from", await near(SPOT, SPOT * 2.0 - bed.position) != bed)
	bed.free()
	var shelf := box("shelf", SPOT + Vector3(1.0, 0, 0))
	check("USE reaches a tall container in the open", await near(SPOT, shelf.position) == shelf)
	check("a punch goes past furniture", await punch(SPOT, 1.4) < 100)
	shelf.free()
	var sink := box("sink", SPOT + Vector3(1.8, 0, 0))
	check("USE reaches a sink only from close by", await near(SPOT, sink.position) != sink
		and await near(SPOT + Vector3(0.5, 0, 0), sink.position) == sink)
	sink.free()

	# A door in a wall that runs north to south.
	var north := wall(SPOT + Vector3(1.0, 0, -4.0))
	var south := wall(SPOT + Vector3(1.0, 0, 4.0))
	var door = load("res://scripts/door.gd").new()
	door.id = "reach_door"
	door.rotation.y = PI * 0.5
	add(door, SPOT + Vector3(1.0, 0, 0))
	var chest := box("cupboard", SPOT + Vector3(1.7, 0, 0))
	for is_open in [false, true]:
		door.apply_state(is_open, 0, true)
		await frames(3)
		var state: String = "open" if is_open else "shut"
		check("USE works the %s door from the west" % state, await near(SPOT, door.position) == door)
		check("USE works the %s door from the east" % state, await near(SPOT + Vector3(3.0, 0, 0.6), door.position) in [door, chest])
		check("USE works the %s door from beside its wall" % state, await near(SPOT + Vector3(0.45, 0, 1.5), door.position) == door)
	door.apply_state(false, 0, true)
	await frames(3)
	door.remove_from_group("interactables")  # nearer than the cupboard behind it
	check("USE does not reach through a shut door", await near(SPOT, chest.position) != chest)
	check("a punch does not go through a shut door", await punch(SPOT + Vector3(0.4, 0, 0), 1.2) == 100)
	door.apply_state(true, 0, true)
	await frames(3)
	check("USE reaches through an open door", await near(SPOT, chest.position) == chest)
	check("a punch goes through an open door", await punch(SPOT + Vector3(0.4, 0, 0), 1.2) < 100)
	chest.free()
	door.free()
	north.free()
	south.free()

	world._apply_built(930, "wall", SPOT + Vector3(0.7, 0, 0), PI * 0.5, 10, {})
	await frames(3)
	check("a punch does not go through a built wall", await punch(SPOT, 1.3) == 100)
	world._remove_built(930)

	# A thin wall: the zombie behind it is near enough to shove or to stomp.
	w = load("res://scripts/wall.gd").new()
	w.size = Vector3(0.1, 2.4, 6.0)
	add(w, SPOT + Vector3(0.4, 1.2, 0))
	p.position = SPOT
	p.inv.equipped = {}
	var z = load("res://scripts/zombie.gd").new()
	z.name = "ReachNear"
	z.position = SPOT + EAST * 0.8
	world.entities.add_child(z)
	z.set_physics_process(false)
	z.add_to_group("zombies")
	await frames(3)
	p._attack_cd = 0.0
	p._shove_cd = 0.0
	p.aiming = true
	p.aim_dir = EAST
	p._attack()
	check("a shove does not go through a wall", z._stagger_t == 0.0 and not z.downed)
	z.knock_down()
	p._attack_cd = 0.0
	p.aiming = true
	p.aim_dir = EAST
	p._attack()
	check("a stomp does not go through a wall", z.hp == 100, str(z.hp))
	z.free()
	w.free()

	# The lab's free standing wall at x = 48.
	check("a punch does not go through a yard wall", await punch(Vector3(47.4, 0, 12), 1.2) == 100)

	# Dropping against a wall leaves the item on the player's side of it.
	w = wall(SPOT + Vector3(0.55, 0, 0))
	p.position = SPOT
	p.rotation.y = PI * 0.5
	await frames(2)
	p.inv.add("crackers", 1)
	var before: Array = world._ground_nodes.keys()
	p.drop_stack(p.inv.stacks[p.inv.stacks.size() - 1])
	await frames(3)
	var dropped: Array = world._ground_nodes.keys().filter(func(k): return not before.has(k))
	check("a drop facing a wall stays on this side",
		dropped.size() == 1 and world._ground_nodes[dropped[0]].position.x < SPOT.x + 0.4)
	w.free()
	await _check_through_walls()
	_end()


## Leftovers: a dead player's seat, the barricade kit at walls, a searched wreck trunk.
func _check_through_walls() -> void:
	world.vehicle_state["reach_car"] = {"type": "sedan", "seats": [0, 0, 0, 0], "hp": 100.0, "flipped": false,
		"keyed": false, "locked": false, "pos": SPOT, "rot": 0.0, "fuel": 1.0, "driver": 0, "touched": false}
	p.position = SPOT + Vector3(1.5, 0, 0)
	p.dead = true
	world.request_enter.rpc_id(1, "reach_car", false)
	check("a dead player gets no seat", world.vehicle_state["reach_car"]["seats"][0] == 0)
	p.dead = false
	world.request_enter.rpc_id(1, "reach_car", false)
	check("a living one does", world.vehicle_state["reach_car"]["seats"][0] == 1)
	world.vehicle_state.erase("reach_car")

	# The seed may lock or board a door: this one must be plain.
	world.door_locks["reach_kit_door"] = false
	world.door_barricade["reach_kit_door"] = 0
	var door = load("res://scripts/door.gd").new()
	door.id = "reach_kit_door"
	door.rotation.y = PI * 0.5
	add(door, SPOT + Vector3(1.5, 0, 0))
	# The wall has windows, whole in some worlds: the kit would then rightly board one. Found boarded, they are left be.
	var windows = load("res://scripts/windows.gd")
	windows.forced = windows.BOARDED
	var w := wall(SPOT + Vector3(0.7, 0, 0))
	p.position = SPOT
	p.inv.add("hammer", 1)
	p.inv.add("barricade_kit", 1)
	await frames(3)
	var kit: Dictionary = p.inv.stacks.filter(func(s): return s["id"] == "barricade_kit")[0]
	p.use_stack(kit)
	check("the barricade kit does not reach a door behind a wall",
		world.door_info("reach_kit_door")["barricade"] == 0 and p.inv.count_of("barricade_kit") == 1)
	w.free()
	await frames(3)
	p.use_stack(kit)
	p.finish_use()
	check("it boards a door in plain reach", world.door_info("reach_kit_door")["barricade"] > 0)
	door.free()
	windows.forced = -1

	p.position = SPOT
	world.open_container.rpc_id(1, "wreck_1_1", "trunk")
	var saved: Variant = JSON.parse_string(JSON.stringify(world._save_data()))
	check("a searched wreck trunk is in the save", (saved["containers"] as Dictionary).has("wreck_1_1"))
	world.opened_trunks.clear()
	world._load_save(saved)
	check("and stays pried open after a restart", world.opened_trunks.has("wreck_1_1"))


func _end() -> void:
	print("---- reach unit done: ", fails, " failure(s) ----")
	quit(1 if fails > 0 else 0)
