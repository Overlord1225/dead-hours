extends SceneTree
## Headless unit test: every City building template (maps/templates showroom) loads, passes the map checker,
## and is walkable inside: all rooms and containers can be reached from the door.
## Run: godot --headless --path <project> --script res://tests/templates_unit.gd

const MapData := preload("res://scripts/map_data.gd")
const MapChecker := preload("res://scripts/map_checker.gd")
const GEOM := preload("res://scripts/building_geometry.gd")
const REQUIRED := ["shack_a", "house_concrete", "rowhouse", "sari_sari", "apartment_block", "market_stalls",
	"grocery", "church", "school", "hospital", "police_station", "port_warehouse", "barangay_hall", "gas_station",
	"shop_generic", "pharmacy", "hardware_store", "supermarket", "restaurant", "house_bungalow", "house_duplex",
	"house_garage", "gas_station_b"]
const ITEM_DB := preload("res://scripts/loot_tables.gd")

var fails := 0


func check(name: String, cond: bool, detail: String = "") -> void:
	if cond:
		print("PASS  ", name)
	else:
		fails += 1
		print("FAIL  ", name, "  ", detail)


func _process(_delta: float) -> bool:
	var m = MapData.load_map("templates")
	check("showroom loads", m.ok(), str(m.errors))
	check("showroom chunks valid", m.validate_all().is_empty(), str(m.errors))
	for id in REQUIRED:
		check("template " + id + " exists", m.templates.has(id))
	var tag_of := {"pharmacy": "medical", "hospital": "medical", "hardware_store": "hardware", "supermarket": "food",
		"restaurant": "food", "grocery": "food", "police_station": "police", "port_warehouse": "hardware"}
	for id in tag_of:
		check(id + " carries the " + tag_of[id] + " tag", tag_of[id] in m.templates[id].get("tags", []))
	var houses := 0
	for id in m.templates:
		if m.templates[id]["kind"] in ["house", "shack", "rowhouse"]:
			houses += 1
	check("at least 7 house and shack templates", houses >= 7, str(houses))
	var problems: Array = MapChecker.check(m)
	check("map checker passes", problems.is_empty(), "\n".join(problems))

	var kinds := {}
	for c in m.data_chunks():
		var plan: Dictionary = m.plan(c)
		for b in plan["buildings"]:
			kinds[b["kind"]] = true
			var cts: Array = []
			for ct in plan["containers"]:
				if b["rect"].has_point(Vector2i(floori(ct["pos"].x), floori(ct["pos"].y))):
					cts.append(ct)
			_check_inside(b, cts)
	check("covers the planned kinds", kinds.size() >= 10, str(kinds.keys()))
	_walls_validation()
	print("templates unit done: %d failure(s)" % fails)
	quit(fails)
	return true


func _check_inside(b: Dictionary, cts: Array) -> void:
	var id: String = b["id"]
	var blocked := {}
	for cell in GEOM.wall_cells(b):
		blocked[cell] = true
	var boxed := {}
	for ct in cts:
		boxed[Vector2i(floori(ct["pos"].x), floori(ct["pos"].y))] = true
		check(id + " loot table '" + ct["table"] + "' exists", ct["table"] in ["", "bed"] or ITEM_DB.LOOT.has(ct["table"]))
	var r: Rect2i = b["rect"]
	var seen := {}
	var queue: Array = [GEOM.door_inside(b["doors"][0])]
	seen[queue[0]] = true
	while not queue.is_empty():
		var p: Vector2i = queue.pop_back()
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var q: Vector2i = p + d
			if r.has_point(q) and not seen.has(q) and not blocked.has(q) and not boxed.has(q):
				seen[q] = true
				queue.append(q)
	for room in b["rooms"]:
		var ok := false
		for x in range(room["rect"].position.x, room["rect"].end.x):
			for z in range(room["rect"].position.y, room["rect"].end.y):
				if seen.has(Vector2i(x, z)):
					ok = true
		check(id + " room " + room["type"] + " reachable", ok)
	for cell in boxed:
		var reach := false
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			if seen.has(cell + d):
				reach = true
		check(id + " container at " + str(cell) + " reachable", reach)
		check(id + " container " + str(cell) + " not inside a wall", not blocked.has(cell))


func _walls_validation() -> void:
	var bad := MapData.new()
	bad._check_template("t", {"kind": "house", "size": [8, 6], "door_x": 4, "partition": null,
		"rooms": [{"rect": [0, 0, 8, 6], "type": "living"}], "walls": [[2, 1, 5, 3]]})
	check("diagonal interior wall rejected", not bad.errors.is_empty())
	var out := MapData.new()
	out._check_template("t", {"kind": "house", "size": [8, 6], "door_x": 4, "partition": null,
		"rooms": [{"rect": [0, 0, 8, 6], "type": "living"}], "walls": [[0, 3, 9, 3]]})
	check("interior wall outside building rejected", not out.errors.is_empty())
	var notable := MapData.new()
	notable._check_template("t", {"kind": "store", "size": [8, 6], "door_x": 4, "partition": null, "tags": ["nope"],
		"rooms": [{"rect": [0, 0, 8, 6], "type": "store"}], "containers": [{"pos": [2.5, 2.5], "kind": "shelf", "table": "store"}]})
	check("unknown loot tag rejected", not notable.errors.is_empty())
	var notbl := MapData.new()
	notbl._check_template("t", {"kind": "store", "size": [8, 6], "door_x": 4, "partition": null,
		"rooms": [{"rect": [0, 0, 8, 6], "type": "store"}], "containers": [{"pos": [2.5, 2.5], "kind": "shelf", "table": "nope"}]})
	check("unknown loot table rejected", not notbl.errors.is_empty())
	var nocont := MapData.new()
	nocont._check_template("t", {"kind": "store", "size": [8, 6], "door_x": 4, "partition": null,
		"rooms": [{"rect": [0, 0, 8, 6], "type": "store"}], "containers": []})
	check("template without containers rejected", not nocont.errors.is_empty())
	var good := MapData.new()
	good._check_template("t", {"kind": "house", "size": [8, 6], "door_x": 4, "partition": null,
		"rooms": [{"rect": [0, 0, 8, 6], "type": "living"}], "walls": [[0, 3, 3, 3], [5, 3, 8, 3]],
		"containers": [{"pos": [2.5, 2.5], "kind": "cupboard", "table": "living"}]})
	check("valid interior walls accepted", good.errors.is_empty(), str(good.errors))
