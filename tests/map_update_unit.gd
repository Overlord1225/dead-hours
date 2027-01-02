extends SceneTree
## Headless test: a world goes on after its map changed (docs/save-compat-design.md). Run with its own user folder:
##   APPDATA=<empty folder> godot --headless --fixed-fps 60 --path <project> --script res://tests/map_update_unit.gd
## It writes two versions of a small map, saves a world on the first and loads it on both.

const BASE := "user://update_maps"
const NAME := "upd"

var fails := 0
var w
var p
var gs
var net
var Settle


func check(name: String, cond: bool, detail: String = "") -> void:
	if cond:
		print("PASS  ", name)
	else:
		fails += 1
		print("FAIL  ", name, "  ", detail)


func _initialize() -> void:
	_run()


func _write(path: String, data: Variant) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(data))
	f.close()


func _house(cupboard: Array, bed: bool) -> Dictionary:
	var containers: Array = [{"pos": cupboard, "kind": "cupboard", "table": "living"}]
	if bed:
		containers.append({"pos": [1.5, 1.5], "kind": "bed", "table": "bed"})
	return {"kind": "house", "size": [8, 6], "door_x": 4, "partition": null,
		"rooms": [{"rect": [0, 0, 8, 6], "type": "living"}], "containers": containers}


## Version 2: a house listed first, one removed, a cupboard moved, a wall added, an upper floor gone, a locked car.
func _make_map(version: int) -> void:
	var dir := "%s/v%d/%s" % [BASE, version, NAME]
	var flat := {"kind": "house", "size": [12, 10], "door_x": 6, "partition": null,
		"rooms": [{"rect": [0, 0, 12, 10], "type": "living"}],
		"containers": [{"pos": [1.5, 8.5], "kind": "cupboard", "table": "living"}]}
	var tall := flat.merged({"stairs": [{"at": [2, 2], "dir": "n", "floor": 0}],
		"floors": [{"rooms": [{"rect": [0, 0, 12, 10], "type": "bedroom"}],
			"containers": [{"pos": [9.5, 2.5], "kind": "cupboard", "table": "bedroom"}]}]})
	_write(dir + "/map.json", {"name": NAME, "format": 1, "chunk_min": [0, 0], "chunk_max": [1, 1],
		"spawn_points": [[30, 30]]})
	_write(dir + "/buildings.json", {"home": _house([6.5, 2.5], true), "moved": _house([2.5, 4.5], false),
		"cup": _house([6.5, 2.5], false), "tall": tall, "flat": flat})
	var cars_a: Array = [{"x": 20, "z": 29, "locked": true, "type": "sedan"}]
	var cars_b: Array = [{"x": 40, "z": 29, "locked": true, "type": "sedan"}]
	var houses: Array = [{"template": "home", "x": 4, "z": 4}]
	var walls: Array = []
	if version == 1:
		houses.append({"template": "home", "x": 16, "z": 4})
		houses.append({"template": "tall", "x": 4, "z": 16})
	else:
		houses.push_front({"template": "cup", "x": 24, "z": 16})
		houses.append({"template": "flat", "x": 4, "z": 16})
		walls = [[36, 26, 46, 26]]
		cars_a.append({"x": 12, "z": 29, "locked": true, "type": "sedan"})
	_write(dir + "/chunks/0_0.json", {"buildings": houses, "vehicles": cars_a})
	_write(dir + "/chunks/1_0.json", {"walls": walls, "vehicles": cars_b})
	_write(dir + "/chunks/0_1.json", {"buildings": [{"template": "cup" if version == 1 else "moved", "x": 4, "z": 36}]})


## Hosts version `version` with `save` and waits until the chunks round the start are settled.
func _boot(version: int, save: Dictionary) -> void:
	var old := current_scene.get_instance_id() if current_scene != null else 0
	gs.map_base = "%s/v%d" % [BASE, version]
	net.pending_load = save.duplicate(true)
	change_scene_to_file("res://scenes/world.tscn")
	for i in 3000:
		await process_frame
		if current_scene != null and current_scene.get_instance_id() != old and current_scene.name == "World" \
				and current_scene._world_ready and not current_scene.loading:
			break
	w = current_scene
	p = get_first_node_in_group("local_player")
	for i in 120:
		await physics_frame


func _json(data: Dictionary) -> Dictionary:
	return JSON.parse_string(JSON.stringify(data))


func _vec(v: Vector3) -> Array:
	return [v.x, v.y, v.z]


func _in_open(pos: Vector3) -> bool:
	return Settle.has_floor(w, pos) and not Settle.blocked(w, pos + Vector3(0, 0.9, 0), Vector3(0.3, 1.0, 0.3))


## Every place that settling may move, by name.
func _places() -> Dictionary:
	var out := {}
	for k in w.ground:
		out["ground %d" % k] = w.ground[k]["pos"]
	for k in w.built:
		out["built %d" % k] = w.built[k]["pos"]
	for k in w.corpses:
		out["corpse %d" % k] = w.corpses[k]["pos"]
	for k in w.vehicle_state:
		if w.vehicle_state[k]["touched"]:
			out["car " + k] = w.vehicle_state[k]["pos"]
	out["player"] = p.position
	return out


func _same(was: Dictionary, now: Dictionary) -> String:
	var out: Array = []
	for k in was:
		if not now.has(k) or (was[k] as Vector3).distance_to(now[k]) > 0.2:
			out.append("%s %s -> %s" % [k, was[k], now.get(k)])
	if was.size() != now.size():
		out.append("%d things, now %d" % [was.size(), now.size()])
	return "; ".join(out)


func _count(id: String) -> int:
	var n := 0
	for cid in w.key_slots:
		n += w.key_slots[cid].count(id)
	for cid in w.container_state:
		for s in w.container_state[cid]["items"]:
			if s["id"] == id:
				n += 1
	return n


## Items of all crates that hold `id`, [] if none.
func _crate_with(id: String) -> Array:
	for bid in w.built:
		var items: Array = w.container_state.get("s_%d" % bid, {}).get("items", [])
		if items.any(func(s): return s["id"] == id):
			return [bid, items]
	return []


func _run() -> void:
	await process_frame
	gs = root.get_node("/root/GameState")
	net = root.get_node("/root/Net")
	Settle = load("res://scripts/settle.gd")
	var saves = root.get_node("/root/SaveSystem")
	saves.dir = "user://map_update_saves"  # never touch real saves
	_make_map(1)
	_make_map(2)
	gs.map_name = NAME
	gs.map_base = BASE + "/v1"
	var items_db = root.get_node("/root/ItemDB")
	net.host(8961, 2, false)

	# ---- a new world on version 1, filled by hand
	await _boot(1, {})
	p.create_character({"profession": "carpenter"})
	p.invulnerable = true
	for i in 30:
		await physics_frame
	w.save_now()
	var uid: String = net.player_uid
	var a: Dictionary = _json(w._save_data())
	var car_a := "v_200_290"
	var car_b := "v_400_290"
	check("ids come from map positions", w.vehicle_state.has(car_a) and w.vehicle_state.has(car_b),
		str(w.vehicle_state.keys()))
	var stack := func(id: String) -> Dictionary: return items_db.make_stack(id, 1)
	a["day"] = 7
	a["doors"] = {"d_4_4": true}
	a["containers"] = {"c_105_65_0": {"items": [stack.call("canned_beans")]},  # untouched house
		"c_225_65_0": {"items": [stack.call("plank")]},  # removed house
		"c_135_185_1": {"items": [stack.call("nails")]},  # removed upper floor
		"c_105_385_0": {"items": [stack.call("hammer")]},  # moved cupboard
		"s_102": {"items": [stack.call("matches")]},
		"body_101": {"items": [stack.call("bandage")]}}
	a["key_slots"]["c_225_65_0"] = ["key:sedan:v_1_1"]
	a["ground"] = {"100": {"id": "plank", "count": 2, "dur": 0, "pos": _vec(Vector3(37, 0, 26))},
		"103": {"id": "nails", "count": 3, "dur": 0, "pos": _vec(Vector3(13, 2.8, 22))}}
	a["built"] = {"102": {"type": "crate", "pos": _vec(Vector3(43.5, 0, 26)), "rot": 0.0, "hp": 30, "extra": {}},
		"104": {"type": "wall", "pos": _vec(Vector3(45.5, 0, 26.5)), "rot": PI / 2.0, "hp": 30, "extra": {}}}
	a["corpses"] = {"101": {"name": "Z1", "pos": _vec(Vector3(38, 0, 26)), "rot": 0.0, "born": gs.abs_hours() + 144.0}}
	var car: Dictionary = {"type": "sedan", "hp": 80.0, "flipped": false, "keyed": true, "locked": true,
		"pos": _vec(Vector3(40, 0, 26)), "rot": PI / 2.0, "fuel": 9.0}
	a["vehicles"] = {car_b: car}
	a["beds"] = {uid: {"id": "c_175_55_0", "x": 17.5, "z": 5.5, "floor": 0}}
	a["players"][uid]["pos"] = _vec(Vector3(42.65, 0, 26))
	a["players"]["joiner"] = a["players"][uid].duplicate(true)
	a["names"]["joiner"] = "Ana"
	a["next_id"] = 200

	# ---- the same map moves nothing
	await _boot(1, a)
	var expected := {"ground 100": Vector3(37, 0, 26), "ground 103": Vector3(13, 2.8, 22), "built 102": Vector3(43.5, 0, 26),
		"built 104": Vector3(45.5, 0, 26.5), "corpse 101": Vector3(38, 0, 26), "car " + car_b: Vector3(40, 0, 26),
		"player": Vector3(42.65, 0, 26)}
	check("an unchanged map moves nothing", _same(expected, _places()) == "", _same(expected, _places()))
	check("and keeps every container", a["containers"].keys().all(func(k): return w.container_state.has(k))
		and w.key_slots.has("c_225_65_0"), str(w.container_state.keys()))
	check("a bed that is there keeps its claim", w.respawn_point(uid)["bed"])

	# ---- version 2
	await _boot(2, a)
	check("same seed and day", gs.world_seed == int(a["seed"]) and gs.day == 7, "%d %d" % [gs.world_seed, gs.day])
	check("same characters", w.saved_players.has(uid) and w.saved_players.has("joiner") and w.seen_names.get("joiner") == "Ana"
		and p.profession == "carpenter")
	check("the untouched house keeps its state", w.door_state.get("d_4_4", false)
		and w.container_state.get("c_105_65_0", {}).get("items", []).any(func(s): return s["id"] == "canned_beans"))
	var house := _crate_with("plank")
	check("the removed house's things and key are in a crate on the spot", not house.is_empty()
		and house[1].any(func(s): return s["id"] == "key:sedan:v_1_1") and not w.container_state.has("c_225_65_0")
		and not w.key_slots.has("c_225_65_0") and w.built[house[0]]["pos"].distance_to(Vector3(22.5, 0, 6.5)) < 0.1, str(house))
	var upper := _crate_with("nails")
	check("the removed upper floor's things are in a crate on the ground", not upper.is_empty()
		and w.built[upper[0]]["pos"].y == 0.0, str(upper))
	var moved := _crate_with("hammer")
	check("the moved cupboard's things are in a crate", not moved.is_empty()
		and w.built[moved[0]]["pos"].distance_to(Vector3(10.5, 0, 38.5)) < 0.1, str(moved))
	check("a player saved in the new wall stands in the open", _in_open(p.position) and p.position.y == 0.0
		and p.position.distance_to(Vector3(42.65, 0, 26)) < 4.5 and p.position.distance_to(Vector3(42.65, 0, 26)) > 0.1, str(p.position))
	check("the built crate and wall are out of the new wall", w.built.has(102) and w.built.has(104)
		and absf(w.built[102]["pos"].z - 26.0) > 0.3 and w.built[104]["pos"].distance_to(Vector3(45.5, 0, 26.5)) > 0.3
		and w.container_state.get("s_102", {}).get("items", []).size() == 1, str(w.built))
	check("the item is out of the wall", w.ground.has(100) and w.ground[100]["count"] == 2 and _in_open(w.ground[100]["pos"])
		and w.ground[100]["pos"].distance_to(Vector3(37, 0, 26)) > 0.1, str(w.ground.get(100)))
	check("the item upstairs came down", w.ground.has(103) and w.ground[103]["pos"].y == 0.0, str(w.ground.get(103)))
	check("the body moved with its pockets", w.corpses.has(101) and _in_open(w.corpses[101]["pos"])
		and w.container_state.get("body_101", {}).get("items", []).size() == 1, str(w.corpses))
	var at: Vector3 = w.vehicle_state[car_b]["pos"]
	check("the used car is clear of the wall", not Settle.blocked(w, at + Vector3(0, 0.9, 0), Vector3(1.4, 1.0, 4.0),
		w.vehicle_state[car_b]["rot"], true) and at.distance_to(Vector3(40, 0, 26)) > 0.5
		and is_equal_approx(w.vehicle_state[car_b]["fuel"], 9.0), str(at))
	var new_car := "v_120_290"
	check("the new locked car has its key", w.vehicle_state.has(new_car) and w.vehicle_state[new_car]["keyed"]
		and _count("key:sedan:" + new_car) == 1, str(w.vehicle_state.keys()))
	check("and no old key is hidden twice", _count("key:sedan:" + car_a) <= 1)
	check("a missing bed falls back", not w.respawn_point(uid)["bed"] and not w.beds.has(uid))

	# ---- the second load
	w.save_now()
	var b: Dictionary = _json(w._save_data())
	var were := _places()
	var held: Array = w.container_state.keys()
	await _boot(2, b)
	check("a second load moves nothing", _same(were, _places()) == "", _same(were, _places()))
	held.sort()
	var holds: Array = w.container_state.keys()
	holds.sort()
	check("and makes no more crates", holds == held, "%s / %s" % [held, holds])

	# ---- a player saved on the floor that is gone
	var c: Dictionary = a.duplicate(true)
	c["players"][uid]["pos"] = _vec(Vector3(13, 2.8, 20))
	await _boot(2, c)
	check("a player saved on the lost floor stands in the open below", _in_open(p.position) and p.position.y == 0.0
		and p.position.distance_to(Vector3(13, 0, 20)) < 4.5, str(p.position))

	# ---- the gate and the backup
	var Slots = load("res://scripts/save_slots.gd")
	check("a world from before the new ids is an old version", Slots.old({"game": "0.28.0", "version": 6})
		and not Slots.old({"game": "0.28.0", "version": 7}))
	var path: String = "user://map_update_saves/world_5.json"
	_write(path, {"seed": 5, "game": "0.28.0", "map_hash": "one"})
	saves.save_world({"seed": 5, "game": "0.28.0", "map_hash": "two"})
	saves.save_world({"seed": 5, "game": "0.28.0", "map_hash": "three"})
	var kept: Variant = JSON.parse_string(FileAccess.get_file_as_string(path + ".bak"))
	check("the world of the old map is copied once", kept is Dictionary and kept.get("map_hash") == "one", str(kept))
	saves.delete_world(5)
	check("and goes with the world", not FileAccess.file_exists(path) and not FileAccess.file_exists(path + ".bak"))
	check("unknown items are dropped", w._norm_stacks([{"id": "gone_item", "count": 1, "dur": 0}]).is_empty())

	for s in root.get_node("/root/Sfx").get_children():
		s.stop()
	await create_timer(0.3).timeout
	print("---- map update done: %d failure(s) ----" % fails)
	quit(fails)
