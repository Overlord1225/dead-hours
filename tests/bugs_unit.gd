extends SceneTree
## Regressions from the 2027-01-01 bug hunt, on the lab map as a solo host.
## Run: godot --headless --fixed-fps 60 --path <project> --script res://tests/bugs_unit.gd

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


func zombie(at: Vector3) -> Node3D:
	var z = load("res://scripts/zombie.gd").new()
	made += 1
	z.name = "Bug%d" % made
	z.position = at
	world.entities.add_child(z)
	z.set_physics_process(false)
	z.add_to_group("zombies")
	return z


func clear_zombies() -> void:
	for z in get_nodes_in_group("zombies"):
		z.free()


func held(id: String) -> Dictionary:
	p.inv.clear()
	p.inv.add(id, 1)
	return p.inv.stacks[0]


func saved_count(id: String) -> int:
	var n := 0
	for s in world.saved_players.get(world._uid_of(1), {}).get("inv", {}).get("stacks", []):
		if str(s["id"]) == id:
			n += int(s["count"])
	return n


func rot_of(stacks: Array, id: String) -> String:
	var db = root.get_node("/root/ItemDB")
	for s in stacks:
		if str(s["id"]) == id:
			return db.freshness(s)
	return "none"


func newest_ground() -> int:
	return world.ground.keys().max()


func _run() -> void:
	await process_frame
	root.get_node("/root/SaveSystem").dir = "user://bugs_test_saves"  # never touch real saves
	root.size = Vector2i(1600, 720)
	root.get_node("/root/GameState").map_name = "lab"
	var net = root.get_node("/root/Net")
	net.pending_load = {}
	net.host(18991, 1, true)
	change_scene_to_file("res://scenes/world.tscn")
	for i in 1200:
		await process_frame
		p = get_first_node_in_group("local_player")
		if p != null and current_scene._world_ready:
			break
	check("lab world loads", p != null)
	if p == null:
		quit(1)
		return
	world = current_scene
	p.create_character({"profession": "carpenter"})
	p.invulnerable = true
	world._spawn_timer = 1.0e9
	p.position = SPOT
	await frames(120)
	clear_zombies()

	await _check_transfers()
	await _check_rot()
	await _check_storage_objects()
	await _check_vehicles()
	await _check_screens()
	await _check_stomp()
	await _check_fall_save()
	_check_saves()
	await _check_reach()
	_check_drinks()
	await _check_placing()
	await _check_boxed_exit()
	_check_dropped()

	print("ALL PASS" if fails == 0 else "%d FAILED" % fails)
	quit(fails)


## The host's copy of the bag loses the item before the item appears anywhere else.
func _check_transfers() -> void:
	var s := held("axe")
	p.report_state()
	p.drop_stack(s)
	check("a dropped item leaves the host's copy of the bag at once", saved_count("axe") == 0, str(saved_count("axe")))

	var bid: int = world._next_id
	world.request_place("crate", SPOT + EAST * 2.0, 0.0, 0, {})
	s = held("axe")
	p.report_state()
	p.hud._cont_id = "s_%d" % bid
	p.hud._store(s)
	check("a stored item leaves the host's copy of the bag at once", saved_count("axe") == 0, str(saved_count("axe")))
	world._remove_built(bid)

	check("a second player with the same id is refused", world._uid_taken(root.get_node("/root/Net").player_uid, 77))
	check("a new id is let in", not world._uid_taken("someone-else", 77))


func _check_rot() -> void:
	var gs = root.get_node("/root/GameState")
	gs.day = 60
	p.inv.clear()
	p.inv.add("bread", 1)
	p.inv.stacks[0]["t"] = gs.abs_hours() - 1000.0
	p.drop_stack(p.inv.stacks[0])
	world.request_pickup(newest_ground())
	check("rotten food is still rotten off the ground", rot_of(p.inv.stacks, "bread") == "rotten", rot_of(p.inv.stacks, "bread"))

	var bid: int = world._next_id
	world.request_place("crate", SPOT + EAST * 2.0, 0.0, 0, {})
	var cid := "s_%d" % bid
	p.hud._cont_id = cid
	p.hud._store(p.inv.stacks[0])
	var inside: Array = world.container_state[cid]["items"]
	check("rotten food is still rotten in a crate", rot_of(inside, "bread") == "rotten", rot_of(inside, "bread"))
	p.inv.add("bread", 1)
	check("fresh bread is not added to a rotten stack", p.inv.stacks.size() == 1 and rot_of(p.inv.stacks, "bread") == "fresh")
	p.hud._store(p.inv.stacks[0])
	check("fresh and rotten bread stay apart in a crate", inside.size() == 2, str(inside))
	world.take_from_container(cid, 0)
	check("rotten food is still rotten out of a crate", rot_of(p.inv.stacks, "bread") == "rotten", rot_of(p.inv.stacks, "bread"))
	p.inv.clear()
	world._remove_built(bid)
	gs.day = 1


func _check_storage_objects() -> void:
	for type in ["crate", "locker", "workbench", "campfire"]:
		var bid: int = world._next_id
		world.request_place(type, SPOT + EAST * 3.0, 0.0, 0, {})
		check("zombies can bash a " + type, world._built_nodes[bid].has_meta("bash_id"))
		check("a %s takes more than one hit" % type, int(world.built[bid]["hp"]) > 1, str(world.built[bid]["hp"]))
		world._remove_built(bid)
	var cr: int = world._next_id
	world.request_place("crate", SPOT + EAST * 3.0, 0.0, 0, {})
	world.store_in_container("s_%d" % cr, "axe", 1, 5)
	var before: int = world.ground.size()
	world.bash("b:%d" % cr, 999)
	check("a smashed crate spills what was in it", not world.built.has(cr) and world.ground.size() == before + 1)
	await frames(2)


func _car(type: String) -> String:
	var vid := "bug_" + type
	world.vehicle_state[vid] = {"type": type, "pos": SPOT, "rot": 0.0, "fuel": 10.0, "hp": 100.0,
		"keyed": false, "locked": false, "flipped": false, "seats": world._new_seats(type)}
	world._make_vehicle(vid)
	return vid


func _check_vehicles() -> void:
	var vid := _car("sedan")
	await frames(5)
	world._apply_seat(vid, 0, 1)
	var car = world._vehicle_nodes[vid]
	car.position = SPOT + EAST * 8.0
	car.fuel = 7.0
	var saved: Dictionary = world._save_data()["vehicles"][vid]
	check("saving while driving keeps the car where it is", absf(float(saved["pos"][0]) - car.position.x) < 0.1 and absf(float(saved["fuel"]) - 7.0) < 0.01, str(saved))
	var at: Array = p.to_save()["pos"]
	check("a driver is saved standing beside the car", Vector2(float(at[0]) - car.position.x, float(at[2]) - car.position.z).length() > 1.0, str(at))
	check("a closed car takes the bite for its rider", world.bite_car(1, 1.0) and car.hp < 100.0, str(car.hp))
	car.hp = 0.0
	check("a wrecked car protects nobody", not world.bite_car(1, 1.0))
	p.eject_from_vehicle()
	world._apply_seat(vid, 0, 0)
	world._stream_vehicle(vid, false)
	world.vehicle_state.erase(vid)
	await frames(2)

	vid = _car("tricycle")
	await frames(5)
	world._apply_seat(vid, 0, 1)
	await frames(5)
	check("an open tricycle does not protect", not world.bite_car(1, 1.0))
	var z := zombie(world._vehicle_nodes[vid].position + Vector3(1.18, 0, 0.4))
	check("a zombie beside a tricycle can reach its driver", z.reach_to(p) >= Vector2(z.position.x - p.position.x, z.position.z - p.position.z).length(), str(z.reach_to(p)))
	p.eject_from_vehicle()
	world._apply_seat(vid, 0, 0)
	world._stream_vehicle(vid, false)
	world.vehicle_state.erase(vid)
	clear_zombies()
	p.position = SPOT
	await frames(10)


func _check_screens() -> void:
	var back := func(): world._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	p.hud.toggle_panel(true)
	back.call()
	check("back closes the bag", not p.hud._panel.visible and not p.hud.is_pause_open())
	p.hud.show_sleep()
	back.call()
	check("back closes the sleep question", not p.hud._sleep_ask.visible and not p.hud.is_pause_open())
	p.hud.show_sleep()
	p.hud.toggle_pause(true)
	check("the pause menu closes the sleep question", not p.hud._sleep_ask.visible)
	p.hud.show_death()
	check("the death screen closes the pause menu", not p.hud.is_pause_open())
	p.dead = true
	back.call()
	check("back opens nothing over a death", not p.hud.is_pause_open())
	p.dead = false
	p.hud.hide_death()
	world.loading = true
	back.call()
	check("back does nothing while loading", not p.hud.is_pause_open())
	world.loading = false
	await frames(2)


func _check_stomp() -> void:
	p.inv.clear()
	for side in [Vector3(0, 0, 1), Vector3(-1, 0, 0), Vector3(-0.7, 0, -0.7)]:
		p.position = SPOT
		p.rotation.y = PI / 2.0  # facing east
		p.aiming = false
		p._attack_cd = 0.0
		p.stamina = 100.0
		var z := zombie(SPOT + side.normalized() * 1.0)
		z.knock_down()
		await frames(2)
		p._attack()
		check("a downed zombie at %s is stomped" % side, z.hp < 100, str(z.hp))
		var to: Vector3 = z.position - p.position
		check("the stomp turns towards it", absf(angle_difference(p.rotation.y, atan2(to.x, to.z))) < 0.1)
		clear_zombies()
		await frames(60)


func _check_fall_save() -> void:
	p.invulnerable = false
	p._fall_immune = 0.0
	p.fall()
	var d: Dictionary = p.to_save()
	p._fall_t = 0.0
	p.load_save(d)
	check("leaving does not skip a fall", p._fall_t > 0.0, str(p._fall_t))
	p._fall_t = 0.0
	p.invulnerable = true
	await frames(2)


func _check_saves() -> void:
	var settings = load("res://scripts/settings.gd")
	check("a sharp phone starts below full resolution", settings.safe_scale(Vector2i(2400, 1080)) < 0.9 and settings.safe_scale(Vector2i(3200, 1440)) <= 0.65)
	check("a plain one at full", settings.safe_scale(Vector2i(1600, 720)) == 1.0 and settings.safe_scale(Vector2i.ZERO) == 1.0)
	var slots = load("res://scripts/save_slots.gd")
	check("a 0.26.0 save still continues", not slots.old({"game": "0.26.0"}) and not slots.old({"game": "0.27.0"}) and not slots.old({"game": "1.0.0"}))
	check("an older or unmarked save does not", slots.old({"game": "0.25.9"}) and slots.old({}))
	var saves = root.get_node("/root/SaveSystem")
	check("a save is written over the last one", saves.save_world({"seed": 5, "a": 1}) and saves.save_world({"seed": 5, "a": 2})
		and int(saves.latest().get("a", 0)) == 2, str(saves.latest()))
	saves.delete_world(5)


## The host hands nothing to someone who has walked (or driven) away from it.
func _check_reach() -> void:
	var bid: int = world._next_id
	world.request_place("crate", SPOT + EAST * 2.0, 0.0, 0, {})
	var cid := "s_%d" % bid
	world.store_in_container(cid, "axe", 1, 5)
	p.inv.clear()
	world.request_drop("pipe", 1, 5, SPOT)
	var gid := newest_ground()
	p.position = SPOT + EAST * 40.0
	world.take_from_container(cid, 0)
	world.take_all(cid, 50.0, "")
	world.request_pickup(gid)
	check("nothing is taken from far off", p.inv.count_of("axe") == 0 and p.inv.count_of("pipe") == 0, str(p.inv.stacks))
	p.position = SPOT
	world.take_all(cid, 50.0, "")
	world.request_pickup(gid)
	check("and both are taken from beside them", p.inv.count_of("axe") == 1 and p.inv.count_of("pipe") == 1, str(p.inv.stacks))
	p.inv.clear()
	world._remove_built(bid)
	await frames(2)


func _check_drinks() -> void:
	var db = root.get_node("/root/ItemDB")
	for id in ["soda", "juice_box", "energy_drink"]:
		var s := held(id)
		p._eat(s, db.info(id))
		check("drinking %s leaves an empty bottle" % id, p.inv.count_of("water_bottle_empty") == 1, str(p.inv.stacks))
	p.inv.clear()


## A kit lands 2 m ahead: not through a wall, not on something that already stands there.
func _check_placing() -> void:
	var db = root.get_node("/root/ItemDB")
	p.position = SPOT
	p.rotation.y = PI / 2.0  # facing east
	var at: Vector3 = p._facing_spot()
	var wid: int = world._next_id
	world.request_place("wall", Vector3(SPOT.x + 1.0, 0, at.z), PI / 2.0, 0, {})
	await frames(3)
	var s := held("crate_kit")
	var before: int = world.built.size()
	p._use_kit(s, db.info("crate_kit"))
	check("a kit is not placed through a wall", world.built.size() == before and p.inv.count_of("crate_kit") == 1, "%d %s" % [world.built.size() - before, p.inv.stacks])
	world._remove_built(wid)
	await frames(3)

	s = held("crate_kit")
	p._use_kit(s, db.info("crate_kit"))
	await frames(3)
	check("a kit is placed on open ground", world.built.size() == before and p.inv.count_of("crate_kit") == 0, str(world.built.size() - before + 1))
	var crate: int = world._next_id - 1
	s = held("locker_kit")
	var n: int = world.built.size()
	p._use_kit(s, db.info("locker_kit"))
	check("nothing is placed on top of a crate", world.built.size() == n and p.inv.count_of("locker_kit") == 1, str(p.inv.stacks))
	p.inv.clear()
	world.request_place("locker", world.built[crate]["pos"], 0.0, 0, {})
	check("the host refuses it too and hands the kit back", world.built.size() == n and p.inv.count_of("locker_kit") == 1, str(p.inv.stacks))
	p.inv.clear()
	world._remove_built(crate)
	await frames(2)


## Every place around the car is walled off: getting out must not put them past a wall.
func _check_boxed_exit() -> void:
	p.position = SPOT + Vector3(0, 0, 8)
	var vid := _car("sedan")
	await frames(5)
	var car = world._vehicle_nodes[vid]
	var size: Vector3 = car.stats["size"]
	var walls: Array = []
	var hx := size.x * 0.5 + 0.25
	var hz := size.z * 0.5 + 0.25
	for w in [[Vector3(hx, 0, 0), Vector3(0.2, 3, hz * 2)], [Vector3(-hx, 0, 0), Vector3(0.2, 3, hz * 2)],
			[Vector3(0, 0, hz), Vector3(hx * 2, 3, 0.2)], [Vector3(0, 0, -hz), Vector3(hx * 2, 3, 0.2)]]:
		var body := StaticBody3D.new()
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = w[1]
		col.shape = box
		body.add_child(col)
		body.position = car.position + car.global_transform.basis * (w[0] as Vector3) + Vector3(0, 1.5, 0)
		body.rotation.y = car.rotation.y
		world.add_child(body)
		walls.append(body)
	await frames(3)
	var at: Vector3 = p._exit_spot(car, 1.0)
	check("a boxed in driver steps out inside the box", Vector2(at.x - car.position.x, at.z - car.position.z).length() < 0.1, str(at - car.position))
	for body in walls:
		body.free()
	world._stream_vehicle(vid, false)
	world.vehicle_state.erase(vid)
	p.position = SPOT
	await frames(2)


## A connection that just drops keeps where the player really stood, not the last report.
func _check_dropped() -> void:
	p.position = SPOT
	p.report_state()
	p.position = SPOT + EAST * 30.0
	world._keep_place(1)
	var kept: Array = world.saved_players[world._uid_of(1)]["pos"]
	check("a dropped player is kept where they stood", absf(float(kept[0]) - p.position.x) < 0.1, str(kept))
	p.position = SPOT
