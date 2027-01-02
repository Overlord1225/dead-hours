extends SceneTree
## Headless breaking in test: locked and boarded doors, prying, pulling planks, bashing, and saving.
## Run: godot --headless --fixed-fps 60 --path <project> --script res://tests/break_in_unit.gd

const BreakIn := preload("res://scripts/break_in.gd")
const MapData := preload("res://scripts/map_data.gd")

var fails := 0
var world
var p
var door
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


## The door as the seed gives it when every outer door starts in `state`, with the bag holding `items`.
func reset(state: int, items: Array = []) -> void:
	BreakIn.forced = state
	world.door_state.erase(door.id)
	world.door_barricade.erase(door.id)
	world.door_hp.erase(door.id)
	world.door_locks.erase(door.id)
	var info: Dictionary = world.door_info(door.id)
	door.apply_state(info["open"], info["barricade"], true, info["locked"])
	p._stop_break()
	p.inv.clear()
	p.inv.equipped = {}
	for id in items:
		p.inv.add(id, 1)
	p.position = outside
	p.stamina = 100.0
	p.exhausted = false


func _check_pure() -> void:
	check("the building of a door", BreakIn.building_of("d_5_6_w1") == "d_5_6" and BreakIn.building_of("d_5_6") == "d_5_6"
		and BreakIn.building_of("d_3_4_r0_5_6") == "d_3_4" and BreakIn.building_of("d_-3_-4_n2") == "d_-3_-4")
	var same := true
	var shared := true
	var locked := 0
	var boarded := 0
	for i in 3000:
		var id := "d_%d_%d" % [i % 60 - 30, i / 60]
		var s := BreakIn.initial(1234, id)
		same = same and s == BreakIn.initial(1234, id)
		shared = shared and s == BreakIn.initial(1234, id + "_1")
		locked += int(s == BreakIn.LOCKED)
		boarded += int(s == BreakIn.BOARDED)
	check("same seed and id give the same state", same)
	check("all outer doors of a building share it", shared)
	check("about 1 in 3 buildings are locked", locked > 840 and locked < 1140, str(locked))
	check("about 1 in 10 are boarded", boarded > 210 and boarded < 390, str(boarded))
	BreakIn.forced = BreakIn.LOCKED
	check("a room door is never locked", BreakIn.initial(1234, "d_1_2_r0_3_4") == BreakIn.OPEN)
	BreakIn.forced = -1


func _check_spawns() -> void:
	for name in ["town", "city", "suburb"]:
		var m = MapData.load_map(name)
		var bad := ""
		for sp in m.spawn_points:
			for dx in [-1, 0, 1]:
				for dz in [-1, 0, 1]:
					var c: Vector2i = MapData.chunk_of(sp) + Vector2i(dx, dz)
					if not m.in_bounds(c):
						continue
					for b in m.plan(c)["buildings"]:
						if Rect2(b["full"]).has_point(Vector2(sp.x, sp.z)):
							bad += str(sp) + " "
		check("%s: no spawn point is inside a building" % name, not m.spawn_points.is_empty() and bad == "", bad)


## Every locked or barricaded home keeps one way in, and no other building gets one.
func _check_way_in() -> void:
	var HouseState = load("res://scripts/house_state.gd")
	var m = MapData.load_map("town")
	var homes := 0
	var bad := ""
	var seen := {}
	for sp in m.spawn_points:
		for dx in range(-2, 3):
			for dz in range(-2, 3):
				var c: Vector2i = MapData.chunk_of(sp) + Vector2i(dx, dz)
				if m.in_bounds(c):
					seen[c] = true
	for c in seen:
		for b in m.plan(c)["buildings"]:
			var way: String = HouseState.way_in(1234, b, MapData.CHUNK, 0.2, 2.8)
			var shut: bool = HouseState.is_home(b) and not b["doors"].is_empty() and BreakIn.initial(1234, b["door_id"]) != BreakIn.OPEN
			if (way != "") != shut or way != HouseState.way_in(1234, b, MapData.CHUNK, 0.2, 2.8):
				bad += str(b["id"]) + " "
			if way == "":
				continue
			homes += 1
			BreakIn.spared[way] = true
			if way.begins_with("d_"):
				var info: Dictionary = BreakIn.door({}, {}, 1234, way)
				if info["locked"] or info["barricade"] > 0:
					bad += way + " "
			elif load("res://scripts/windows.gd").info({}, {}, 1234, way)["barricade"] > 0:
				bad += way + " "
	BreakIn.spared.clear()
	check("each locked or barricaded home has one way in", homes > 0 and bad == "", "%d %s" % [homes, bad])


func _run() -> void:
	await process_frame
	preload("res://scripts/break_in.gd").destroy_chance = 0.0  # destroyed_unit.gd covers it
	root.get_node("/root/SaveSystem").dir = "user://break_in_test_saves"  # never touch real saves
	root.get_node("/root/GameState").map_name = "lab"
	_check_pure()
	_check_spawns()
	_check_way_in()
	BreakIn.forced = BreakIn.LOCKED
	var net = root.get_node("/root/Net")
	net.pending_load = {}
	net.host(18992, 1, true)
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
	p.sure_wear = true  # a point is otherwise lost only 1 time in N
	p.invulnerable = true
	world._spawn_timer = 1.0e9
	await frames(120)
	for z in get_nodes_in_group("zombies"):
		z.free()

	# A ground floor outer door, and a spot on each side of it.
	for d in get_nodes_in_group("doors"):
		if d.id.contains("_r") or d.global_position.y > 0.5:
			continue
		var n: Vector3 = d.global_transform.basis.z
		var a: Vector3 = d.global_position + n * 1.5
		var b: Vector3 = d.global_position - n * 1.5
		if world.is_indoors(a) != world.is_indoors(b):
			door = d
			inside = a if world.is_indoors(a) else b
			outside = b if world.is_indoors(a) else a
			break
	check("there is an outer door", door != null)
	if door == null:
		_end()
		return

	await _check_locked()
	await _check_boarded()
	await _check_stopping()
	await _check_save()
	_end()


func _check_locked() -> void:
	reset(BreakIn.LOCKED)
	await frames(3)
	check("a locked door says so", door.locked and door.prompt() == "Locked" and door.verb(p) == "BASH")
	world.request_door(door.id)
	check("it does not open from outside", not door.open)
	check("bare hands can still bash", door._how(p) == "bash")
	door.interact(p)
	await frames(60)
	check("the first blow does not open it", not door.open and p._break_door != null)
	check("and bashing says how far it is", p.hud._vehicle.text.begins_with("Bashing... ")
		and int(p.hud._vehicle.text.get_slice(" ", 1)) > 0, p.hud._vehicle.text)
	for i in 3600:
		await physics_frame
		p.stamina = 100.0
		if door.open:
			break
	check("a shoulder gets through, slower than a bat", door.open)
	reset(BreakIn.LOCKED)
	await frames(3)
	p.position = inside
	check("from inside it says open", door.verb(p) == "OPEN")
	world.request_door(door.id)
	check("from inside it opens by hand", door.open and not door.locked)

	BreakIn.pick_break = 1.0
	reset(BreakIn.LOCKED, ["lockpick", "crowbar"])
	check("a lock pick comes before a crowbar", door.verb(p) == "PICK", door.verb(p))
	door.interact(p)
	await frames(390)
	check("a pick can snap and the lock holds", door.locked and p.inv.count_of("lockpick") == 0 and p._break_door == null)
	BreakIn.pick_break = 0.0
	reset(BreakIn.LOCKED, ["lockpick"])
	door.interact(p)
	await frames(390)
	check("a pick unlocks and leaves the door shut",
		not door.locked and not door.open and p.inv.count_of("lockpick") == 1 and not world.door_info(door.id)["locked"])
	door.interact(p)
	await frames(3)
	check("then it opens by hand from outside", door.open)
	BreakIn.pick_break = BreakIn.PICK_BREAK

	reset(BreakIn.OPEN)
	p.position = outside
	world.request_lock(door.id, true)
	check("it cannot be locked from outside", not door.locked and not door.can_lock(p))
	p.position = inside
	await frames(3)
	check("from inside it can", door.can_lock(p) and p._near == door and p.near_prompt.contains("hold: lock"), p.near_prompt)
	p._tick_door_use(0.1, true, true)
	p._tick_door_use(1.0, false, true)
	await frames(3)
	check("holding USE locks it", door.locked and not door.open)
	p.position = outside
	check("and it is locked from outside", door.verb(p) == "BASH")
	world.request_door(door.id)
	check("and does not open", not door.open)
	world.bash("d:" + door.id, 1)
	p.position = inside
	await frames(3)
	world._load_save(JSON.parse_string(JSON.stringify(world._save_data())))
	check("the lock is saved", world.door_info(door.id)["locked"])
	world.request_barricade(door.id, 20)
	check("it can be boarded from inside and stays locked", door.barricade > 0 and door.locked)
	world.request_break(door.id, "planks_bare")
	p.position = outside
	world.request_break(door.id, "planks_bare")
	check("the lock outlives the boards", door.barricade == 0 and door.locked)
	p.position = inside
	await frames(3)
	p._tick_door_use(0.1, true, true)
	p._tick_door_use(1.0, false, true)
	await frames(3)
	check("holding USE unlocks it", not door.locked and not world.door_info(door.id)["locked"])
	p._tick_door_use(0.1, true, true)
	p._tick_door_use(0.1, false, false)
	await frames(3)
	check("a tap still opens it", door.open)

	reset(BreakIn.LOCKED, ["crowbar"])
	check("a crowbar pries", door.verb(p) == "PRY")
	door.interact(p)
	await frames(192)
	check("a crowbar opens it within 3.2 s", door.open and not door.locked)
	world.request_door(door.id)
	p.position = inside
	world.request_lock(door.id, true)
	check("a pried lock is broken for good", not door.open and not door.locked and not door.can_lock(p))
	p.position = outside

	reset(BreakIn.LOCKED, ["bat"])
	p.inv.equipped = p.inv.stacks[0]
	var z = load("res://scripts/zombie.gd").new()
	z.name = "Listener"
	z.position = door.global_position + (outside - door.global_position).normalized() * 25.0
	world.entities.add_child(z)
	z.set_physics_process(false)
	z.add_to_group("zombies")
	var db = root.get_node("/root/ItemDB")
	var dur: int = db.dur_now(int(p.inv.equipped["dur"]))
	check("a melee weapon bashes", door.verb(p) == "BASH")
	door.interact(p)
	for i in 1800:
		await physics_frame
		if door.open:
			break
	var lost: int = dur - db.dur_now(int(p.inv.equipped["dur"]))
	check("a bat gets through and the kicks do not wear it", door.open and lost == 0, "open=%s lost=%d" % [door.open, lost])
	check("a zombie 25 m away hears it", z._investigate_t > 0.0)
	z.free()

	reset(BreakIn.LOCKED, ["barricade_kit", "hammer"])
	p.use_stack(p.inv.stacks.filter(func(s): return s["id"] == "barricade_kit")[0])
	world.request_barricade(door.id, 40)
	check("a locked door takes no barricade and the kit is kept",
		door.barricade == 0 and door.locked and p.inv.count_of("barricade_kit") == 1)


func _check_boarded() -> void:
	reset(BreakIn.BOARDED)
	check("a boarded door without a tool offers hands", door.barricade == BreakIn.BOARD_HP and door.verb(p) == "PLANKS")
	reset(BreakIn.BOARDED, ["hammer"])
	check("a hammer pulls planks", door.verb(p) == "PLANKS")
	p.inv.add("crowbar", 1)  # without one the planks may split
	door.interact(p)
	await frames(240)
	check("the boards come off and give 1 plank", door.barricade == 0 and not door.open and p.inv.count_of("plank") == 1,
		"bar=%d planks=%d" % [door.barricade, p.inv.count_of("plank")])
	world.request_break(door.id, "planks")
	check("a second pull gives nothing", p.inv.count_of("plank") == 1)
	door.interact(p)
	await frames(3)
	check("then the door opens by hand", door.open)


func _check_stopping() -> void:
	reset(BreakIn.LOCKED, ["crowbar"])
	door.interact(p)
	await frames(62)  # half of a 2.07 s pry
	var said: String = p.hud._vehicle.text
	check("prying says how far it is", p.hud._vehicle_card.visible and said.begins_with("Prying... ") and absi(int(said.get_slice(" ", 1)) - 50) < 8, said)
	p.controls.move_vector = Vector2(0, -1)
	await frames(3)
	p.controls.move_vector = Vector2.ZERO
	p.position = outside
	await frames(200)
	check("moving stops a pry and the door stays locked", p._break_door == null and not door.open and door.locked)
	check("and takes the words away", p.hud._vehicle.text == "")
	p.position = door.global_position + (outside - door.global_position).normalized() * 10.0
	world.request_break(door.id, "pry")
	check("nothing happens from 10 m", not door.open and door.locked)


func _check_save() -> void:
	reset(BreakIn.LOCKED, ["crowbar"])
	var other := "d_9_9"
	door.interact(p)
	await frames(192)
	var saved: Dictionary = JSON.parse_string(JSON.stringify(world._save_data()))
	world._load_save(saved)
	check("a pried door is still open after a load", world.door_info(door.id)["open"] and not world.door_info(door.id)["locked"])
	check("an untouched one is still locked", world.door_info(other)["locked"])
	saved["doors"] = {other: false}
	saved["barricades"] = {}
	BreakIn.forced = BreakIn.BOARDED
	world._load_save(saved)
	check("a door used in an old save is neither locked nor boarded",
		not world.door_info(other)["locked"] and world.door_info(other)["barricade"] == 0)
	BreakIn.forced = -1


func _end() -> void:
	print("---- break in done: ", fails, " failure(s) ----")
	quit(1 if fails > 0 else 0)
