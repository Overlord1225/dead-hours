extends SceneTree
## Headless unit test: the Playtest map (tools/author_playtest.py) is listed last, passes the map checker, holds
## everything the owner tries changes with, and a new world on it has its stocked crate and its vehicles.
## Run: godot --headless --path <project> --script res://tests/playtest_map_unit.gd

const MapData := preload("res://scripts/map_data.gd")
const MapChecker := preload("res://scripts/map_checker.gd")
const ZONES := preload("res://scripts/zone_spawner.gd")
const ServerConfig := preload("res://scripts/server_config.gd")
const SAVE_DIR := "user://test_playtest_map"

var fails := 0


func check(name: String, cond: bool, detail: String = "") -> void:
	if cond:
		print("PASS  ", name)
	else:
		fails += 1
		print("FAIL  ", name, "  ", detail)


func _initialize() -> void:
	_run()


func _run() -> void:
	await process_frame
	_listed()
	var map = MapData.load_map("playtest")
	check("the map loads", map.ok(), str(map.errors))
	if map.ok():
		_layout(map)
		await _world()
	print("playtest map unit done: %d failure(s)" % fails)
	quit(fails)


func _listed() -> void:
	var ui = load("res://scripts/ui.gd")
	var menu = load("res://scripts/menu.gd")
	check("a server accepts map playtest, listed last", ServerConfig.MAPS.back() == "playtest"
		and ServerConfig.parse('[server]\nmap="playtest"\n')["errors"].is_empty(), str(ServerConfig.MAPS))
	check("the menu lists it last, in Solo and Host, as Playtest", menu.MAP_IDS.back() == "playtest"
		and ui.MAPS.keys().back() == "playtest" and str(ui.MAPS.get("playtest", [""])[0]) == "Playtest")
	check("it has a menu picture", ResourceLoader.exists("res://assets/ui/map-playtest.webp"))
	var export := FileAccess.get_file_as_string("res://export_presets.cfg")
	check("the export includes it", export.contains('include_filter="maps/*"') and not export.contains("maps/playtest"))


func _layout(map) -> void:
	var problems := MapChecker.check(map)
	check("the map passes the checker", problems.is_empty(), str(problems))
	var looks := {}  # look -> the building plan
	var far_homes := 0
	var vehicles: Array = []
	for c in map.data_chunks():
		vehicles.append_array(map.plan(c)["vehicles"])
	var all: Dictionary = {}  # building id -> its largest piece
	for x in range(map.chunk_min.x, map.chunk_max.x + 1):
		for z in range(map.chunk_min.y, map.chunk_max.y + 1):
			for b in map.plan(Vector2i(x, z))["buildings"]:
				all[b["id"]] = b
	var spawn: Vector3 = map.spawn_points[0]
	var at := Vector2(spawn.x, spawn.z)
	for b in all.values():
		looks[b["look"]] = b
		var full := Rect2(b["full"])
		if b["kind"] == "house" and at.distance_to(at.clamp(full.position, full.end)) >= ZONES.VIEW_DIST:
			far_homes += 1
	var rooms := func(look: String) -> Array:
		var b: Dictionary = map.templates.get(look, {})
		var found: Array = b.get("rooms", []).duplicate()
		for f in b.get("floors", []):
			found.append_array(f.get("rooms", []))
		return found.map(func(r): return r["type"])
	var types := {}
	var upstairs := false
	for id in map.templates:
		var t: Dictionary = map.templates[id]
		types[t["kind"]] = id
		upstairs = upstairs or t["kind"] == "house" and not t.get("floors", []).is_empty() and t["rooms"].size() >= 3
	check("a house with upstairs and several rooms", upstairs, str(map.templates.keys()))
	check("a granary", looks.has("granary"), str(looks.keys()))
	check("a store with shelves", types.has("store") and map.templates[types["store"]]["containers"].any(
		func(ct): return ct["kind"] in ["shelf", "gondola"]), str(types))
	check("a building with a bathroom", looks.keys().any(func(l): return "bathroom" in rooms.call(l)))
	check("a clinic", types.has("clinic"), str(types))
	check("a warehouse", types.has("warehouse"), str(types))
	check("houses far enough from the start to have zombies inside", far_homes >= 4, str(far_homes))
	var ids: Array = vehicles.map(func(v): return v["type"])
	check("a car and a motorcycle", "sedan" in ids and "motorcycle" in ids, str(ids))
	check("both need no key and have fuel", vehicles.all(func(v): return v.get("locked") == false and v["fuel"] >= 10.0),
		str(vehicles))
	var zoned: Array = map.zones.filter(func(z): return z["rects"].all(
		func(r): return at.distance_to(at.clamp(Vector2(r.position), Vector2(r.end))) > ZONES.MAX_DIST))
	check("zombies only in a far corner", map.zones.size() >= 1 and zoned.size() == map.zones.size(), str(map.zones))


## A new world, hosted as a solo game is.
func _world() -> void:
	var saves = root.get_node("/root/SaveSystem")
	saves.dir = SAVE_DIR
	var settings = root.get_node("/root/Settings")
	var last_map: String = settings.last_map
	root.get_node("/root/GameState").map_name = "playtest"
	var net = root.get_node("/root/Net")
	net.pending_load = {}
	net.host(net.GAME_PORT, 1, true)
	change_scene_to_file("res://scenes/world.tscn")
	for i in 600:
		await process_frame
		if current_scene != null and current_scene.name == "World" and get_first_node_in_group("local_player") != null:
			break
	var world = current_scene
	var player = get_first_node_in_group("local_player")
	check("a player starts on the map", player != null)
	if player != null:
		for i in 120:
			await process_frame
		_crate(world, player)
		var types: Array = world.vehicle_state.values().map(func(v): return v["type"])
		check("the vehicles are there, unlocked", "sedan" in types and "motorcycle" in types
			and world.vehicle_state.values().all(func(v): return not v["locked"] and v["fuel"] > 0.0), str(world.vehicle_state))
	settings.last_map = last_map
	settings.save_settings()


func _crate(world, player) -> void:
	var items = root.get_node("/root/ItemDB")
	var crates: Array = world.built.keys().filter(func(b): return world.built[b]["type"] == "crate")
	check("one crate", crates.size() == 1, str(world.built))
	if crates.size() != 1:
		return
	var at: Vector3 = world.built[crates[0]]["pos"]
	check("the crate is beside the start", Vector2(at.x - player.position.x, at.z - player.position.z).length() < 8.0,
		"%s %s" % [at, player.position])
	var st: Dictionary = world.container_state.get("s_%d" % crates[0], {})
	var ids: Array = st.get("items", []).map(func(s): return s["id"])
	var missing: Array = ["canned_beans", "water_bottle", "bat", "pistol", "ammo_9mm", "bandage", "antibiotics",
		"hammer", "jacket", "hiking_pack"].filter(func(i): return not i in ids)
	check("it holds food, water, weapons, ammunition, medicine, tools and clothes", missing.is_empty(), str(missing))
	check("what was taken out can be put back", items.stacks_weight(st.get("items", [])) < float(st.get("cap", 0.0)), str(st.get("cap")))
