extends SceneTree
## Headless unit test: the playtest world (tools/author_playtest.py) is listed last, passes the map checker, is laid out
## as the owner asked (one house, no zombies or debris, dummies, every weapon, every vehicle), and a new world on it
## has its stocked crates, shut house, dummies that take hits, and vehicles.
## Run: godot --headless --path <project> --script res://tests/playtest_map_unit.gd

const MapData := preload("res://scripts/map_data.gd")
const MapChecker := preload("res://scripts/map_checker.gd")
const Exterior := preload("res://scripts/exterior.gd")
const VehicleDB := preload("res://scripts/vehicle_db.gd")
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
	check("the menu knows it as Playtest and does not offer it", menu.MAP_IDS.back() == "playtest"
		and menu.HIDDEN_MAPS.has("playtest") and ui.MAPS.keys().back() == "playtest" and str(ui.MAPS.get("playtest", [""])[0]) == "Playtest")
	check("it has a menu picture", ResourceLoader.exists("res://assets/ui/map-playtest.webp"))
	var export := FileAccess.get_file_as_string("res://export_presets.cfg")
	check("the export includes it", export.contains('include_filter="maps/*"') and not export.contains("maps/playtest"))


func _layout(map) -> void:
	var problems := MapChecker.check(map)
	check("the map passes the checker", problems.is_empty(), str(problems))
	var houses: Array = map.large_buildings()
	var others := 0
	var vehicles: Array = []
	var debris: Array = []
	for c in map.data_chunks():
		var plan: Dictionary = map.plan(c)
		vehicles.append_array(plan["vehicles"])
		others += plan["buildings"].filter(func(b): return not b.get("large", false)).size()
		var area := Rect2(Vector2(c * 32), Vector2(32, 32))
		debris.append_array(Exterior.ruin(Exterior.Shape.new(), plan, area))
		debris.append_array(Exterior.yards(Exterior.Shape.new(), plan, area))
	check("exactly one building, a house with doors", houses.size() == 1 and others == 0 and houses[0]["kind"] == "house"
		and houses[0]["doors"].size() >= 2, str(houses.size()))
	check("no zombie zones", map.zones.is_empty(), str(map.zones))
	check("no wrecks, rubbish or yard things", debris.is_empty(), str(debris.size()))
	var ids: Array = vehicles.map(func(v): return v["type"])
	check("every vehicle type", VehicleDB.TYPES.keys().all(func(t): return t in ids), str(ids))
	check("none needs a key, all have fuel", vehicles.all(func(v): return v.get("locked") == false and v["fuel"] >= 10.0),
		str(vehicles))
	var texts: Array = map.playground.get("signs", []).map(func(s): return s["text"])
	check("the sections are labelled", ["WEAPONS", "ITEMS", "SHOOTING RANGE", "MELEE", "VEHICLES"].all(
		func(t): return t in texts) and texts.any(func(t): return t.begins_with("HOUSE")), str(texts))


## A new world, hosted as a solo game is.
func _world() -> void:
	var saves = root.get_node("/root/SaveSystem")
	saves.dir = SAVE_DIR
	var settings = root.get_node("/root/Settings")
	var last_map: String = settings.last_map
	root.get_node("/root/GameState").map_name = "playtest"
	var net = root.get_node("/root/Net")
	net.pending_load = {}
	net.host(8953, 1, true)
	change_scene_to_file("res://scenes/world.tscn")
	for i in 600:
		await process_frame
		if current_scene != null and current_scene.name == "World" and get_first_node_in_group("local_player") != null:
			break
	var world = current_scene
	var player = get_first_node_in_group("local_player")
	check("a player starts on the map", player != null)
	if player != null:
		for i in 180:
			await process_frame
		_crates(world, player)
		await _dummies(world)
		await _swing(world, player)
		var doors: Array = world.map.large_buildings()[0]["doors"]
		check("the house is shut: locked in front, boarded behind", world.door_locks.get(doors[0]["id"]) == true
			and world.door_barricade.get(doors[1]["id"], 0) > 0, str([world.door_locks, world.door_barricade]))
		check("only dummies in the zombie group", get_nodes_in_group("zombies").all(
			func(z): return String(z.name).begins_with("Dummy")), str(get_nodes_in_group("zombies")))
		check("no stones or anything else lying about", world.ground.is_empty(), str(world.ground))
		var types: Array = world.vehicle_state.values().map(func(v): return v["type"])
		check("the vehicles are there, unlocked", types.size() == VehicleDB.TYPES.size()
			and world.vehicle_state.values().all(func(v): return not v["locked"] and v["fuel"] > 0.0), str(types))
	settings.last_map = last_map
	settings.save_settings()


func _crates(world, player) -> void:
	var items = root.get_node("/root/ItemDB")
	var crates: Array = world.built.keys().filter(func(b): return world.built[b]["type"] == "crate")
	check("the weapon and item crates", crates.size() == world.map.crates.size(), str(crates.size()))
	var ids := {}
	var near := true
	var room := true
	for bid in crates:
		var at: Vector3 = world.built[bid]["pos"]
		near = near and Vector2(at.x - player.position.x, at.z - player.position.z).length() < 14.0
		var st: Dictionary = world.container_state.get("s_%d" % bid, {})
		room = room and items.stacks_weight(st.get("items", [])) < float(st.get("cap", 0.0))
		for s in st.get("items", []):
			ids[s["id"]] = true
	check("the crates are near the start", near)
	var missing: Array = items.ITEMS.keys().filter(func(i): return not ids.has(i))
	check("they hold every weapon, ammunition and other item", missing.is_empty(), str(missing))
	check("what was taken out can be put back", room)


func _dummies(world) -> void:
	var dummies: Array = world.entities.get_children().filter(func(n): return String(n.name).begins_with("Dummy"))
	check("the dummies stand", dummies.size() == world.map.playground["dummies"].size() and dummies.size() >= 8, str(dummies.size()))
	if dummies.is_empty():
		return
	var d: Node = dummies[0]
	var at: Vector3 = d.position
	d.strike.rpc_id(1, 500, 0.0)
	d.strike.rpc_id(1, 40, 1.0)
	for i in 5:
		await physics_frame
	check("a dummy shows the damage and does not die", is_instance_valid(d) and d.total == 540 and d.hits == 2
		and d._tally.text == "540 dmg, 2 hits", "%s" % d.total)
	check("it can be knocked down, to stomp", d.downed)
	for i in 400:
		await physics_frame
	check("it gets up again and has not moved", not d.downed and d.position.distance_to(at) < 0.01, str(d.position))


## The player's own attack finds a dummy and hurts it.
func _swing(world, player) -> void:
	player.create_character({"profession": "carpenter"})
	for i in 30:
		await physics_frame
	var d: Node = world.entities.get_node("Dummy1")
	player.position = d.position + Vector3(-1.2, 0, 0)
	player.headshots = false
	player._attack_cd = 0.0
	player._shove_cd = 10.0
	player.rotation.y = PI * 0.5
	for i in 10:
		await physics_frame
	player._use_weapon(Vector3(1, 0, 0))
	for i in 5:
		await physics_frame
	check("a punch from the player lands on a dummy", d.hits == 1 and d.total > 0, "%d %d" % [d.hits, d.total])
