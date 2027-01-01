extends SceneTree
## Headless unit test: the map checker finds each kind of layout mistake and passes the real map.
## Run: godot --headless --path <project> --script res://tests/map_check_unit.gd

const MapData := preload("res://scripts/map_data.gd")
const MapChecker := preload("res://scripts/map_checker.gd")
const BASE := "user://check_maps"

var fails := 0


func check(name: String, cond: bool, detail: String = "") -> void:
	if cond:
		print("PASS  ", name)
	else:
		fails += 1
		print("FAIL  ", name, "  ", detail)


func _write(path: String, data: Variant) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(data))
	f.close()


## One 32 m chunk with a road along its north edge. `chunk` overrides keys of the chunk file.
func _problems(name: String, chunk: Dictionary, spawns: Array = [[2, 2]], templates: Dictionary = {}) -> Array:
	var tpls := {"hut": {"kind": "house", "size": [8, 6], "door_x": 4, "partition": null,
		"rooms": [{"rect": [0, 0, 8, 6], "type": "living"}],
		"containers": [{"pos": [6.5, 2.5], "kind": "cupboard", "table": "living"}]}}
	tpls.merge(templates, true)
	var c := {"roads": [[0, 0, 32, 4]], "buildings": [{"template": "hut", "x": 10, "z": 10}], "trees": [], "vehicles": []}
	c.merge(chunk, true)
	var dir := "%s/%s" % [BASE, name]
	_write(dir + "/map.json", {"name": name, "format": 1, "chunk_min": [0, 0], "chunk_max": [0, 0], "spawn_points": spawns})
	_write(dir + "/buildings.json", tpls)
	_write(dir + "/chunks/0_0.json", c)
	return _both(name, BASE)


## The report on a map, after checking that sections of 1 chunk and of 32 chunks say the same.
func _both(name: String, base: String = MapData.DEFAULT_BASE) -> Array:
	var coarse := MapChecker.check(MapData.load_map(name, base), 32)
	var fine := MapChecker.check(MapData.load_map(name, base), 1)
	var a := coarse.duplicate()
	var b := fine.duplicate()
	a.sort()
	b.sort()
	check(name + ": same report with sections of 1 and 32 chunks", a == b, "32: %s  1: %s" % [a, b])
	return fine


## A map of `wide` x 1 chunks, holding only what `chunks` ({"<cx>_0": chunk dict}) say.
func _wide(name: String, wide: int, chunks: Dictionary, large: Array = []) -> Array:
	var dir := "%s/%s" % [BASE, name]
	_write(dir + "/map.json", {"name": name, "format": 1, "chunk_min": [0, 0], "chunk_max": [wide - 1, 0],
		"spawn_points": [[2, 2]], "large": large})
	_write(dir + "/buildings.json", {} if large.is_empty() else {"long": {"kind": "house", "size": [20, 8], "door_x": 4, "partition": null,
		"walls": [[10, 0, 10, 8]], "rooms": [{"rect": [0, 0, 10, 8], "type": "living"}, {"rect": [10, 0, 10, 8], "type": "bedroom"}],
		"containers": [{"pos": [6.5, 2.5], "kind": "cupboard", "table": "living"}]}})
	for x in wide:
		var path := "%s/chunks/%d_0.json" % [dir, x]
		if chunks.has("%d_0" % x):
			_write(path, chunks["%d_0" % x])
		elif FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	return _both(name, BASE)


## The least share of a room's free floor that must be reached: two cupboards shut off 30% of the hut.
func _share() -> void:
	var cupboards: Array = [{"pos": [5.5, 1.0], "kind": "cupboard"}, {"pos": [5.5, 2.2], "kind": "cupboard"},
		{"pos": [5.5, 3.4], "kind": "cupboard"}, {"pos": [5.5, 4.6], "kind": "cupboard"}, {"pos": [5.5, 5.5], "kind": "cupboard"}]
	_problems("share", {}, [[2, 2]], {"hut": {"kind": "house", "size": [8, 6], "door_x": 3, "partition": null,
		"rooms": [{"rect": [0, 0, 8, 6], "type": "living"}], "containers": cupboards}})
	var at_half := MapChecker.check(MapData.load_map("share", BASE), 32, 0.5).filter(func(l): return l.contains("walked into"))
	var at_most := MapChecker.check(MapData.load_map("share", BASE), 32, 0.9).filter(func(l): return l.contains("walked into"))
	check("a room 70% reachable passes at 0.5", at_half.is_empty(), str(at_half))
	check("and is reported at 0.9", at_most.size() == 1 and at_most[0].contains("cannot be walked into"), str(at_most))


func _sections() -> void:
	# A wall on the border of chunks 0 and 1 with its only gap further east: the way from the spawn point to the
	# vehicle behind it leaves the first section and comes back.
	var p := _wide("detour", 2, {"0_0": {"walls": [[0, 16, 32, 16]], "vehicles": [{"x": 4.5, "z": 24.5}]},
		"1_0": {"walls": [[32, 16, 40, 16], [42, 16, 64, 16]]}})
	check("a path that leaves a section and comes back is reachable", p.is_empty(), str(p))
	p = _wide("nodetour", 2, {"0_0": {"walls": [[0, 16, 32, 16]], "vehicles": [{"x": 4.5, "z": 24.5}]},
		"1_0": {"walls": [[32, 16, 64, 16]]}})
	check("the same without the gap is not", p.size() == 1 and _has(p, "cannot be reached"), str(p))
	# The building's second room lies in chunks 0 and 1 and has no way in.
	p = _wide("closed", 2, {}, [{"template": "long", "x": 16, "z": 10}])
	check("a room closed across a section border is reported once, and once for its template",
		p.size() == 2 and _has(p, "bedroom of b_L0") and _has(p, "bedroom of template long"), str(p))


## Every cupboard opens: each storable container of the big maps, ground floor and upstairs, has a loot table and
## can be searched once it is in the world.
func _cupboards() -> void:
	var c: GDScript = load("res://scripts/container.gd")
	var loot: Dictionary = load("res://scripts/loot_tables.gd").LOOT
	var no_table: Array = []
	var found := {}  # [kind, upstairs] -> table
	for map_name in ["suburb", "city", "ulap"]:
		var all: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://maps/%s/buildings.json" % map_name))
		for id in all:
			var floors: Array = [all[id]] + all[id].get("floors", [])
			for f in floors.size():
				for ct in floors[f].get("containers", []):
					if not ct["kind"] in c.STORABLE:
						continue
					if not loot.has(str(ct.get("table", ""))):
						no_table.append("%s %s floor %d %s" % [map_name, id, f, ct["kind"]])
					found[[ct["kind"], f > 0]] = str(ct.get("table", ""))
	check("every cupboard of the maps has a loot table", no_table.is_empty(), str(no_table.slice(0, 10)))
	var shut: Array = []
	for key in found:
		var node = c.new()
		node.kind = key[0]
		node.table = found[key]
		root.add_child(node)
		if not node.is_in_group("interactables"):
			shut.append(key)
		node.free()
	var upstairs: int = found.keys().filter(func(k): return k[1]).size()
	check("every kind of cupboard opens, ground floor and upstairs", upstairs > 0 and found.size() > upstairs and shut.is_empty(),
		"%s of %s" % [shut, found.keys()])


## The granaries of Hagdang Ulap hold a cupboard and no rice sacks.
func _granaries() -> void:
	var all: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://maps/ulap/buildings.json"))
	var found: Array = all.keys().filter(func(k): return str(k).begins_with("granary@"))
	var sacks: Array = found.filter(func(k): return all[k]["containers"].any(func(c): return c["kind"] == "sack"))
	check("no granary holds a sack", not found.is_empty() and sacks.is_empty(), str(sacks))


func _has(list: Array, text: String) -> bool:
	for e in list:
		if str(e).contains(text):
			return true
	return false


func _process(_delta: float) -> bool:
	var real := _both("town")
	check("town passes the checker", real.is_empty(), str(real))
	var p := _problems("clean", {})
	check("clean test map passes", p.is_empty(), str(p))

	p = _problems("overlap", {"buildings": [{"template": "hut", "x": 10, "z": 10}, {"template": "hut", "x": 14, "z": 12}]})
	check("overlapping buildings found", _has(p, "overlap"), str(p))
	p = _problems("onroad", {"buildings": [{"template": "hut", "x": 10, "z": 2}]})
	check("building on a road found", _has(p, "lies on a road"), str(p))
	p = _problems("edgedoor", {"buildings": [{"template": "hut", "x": 10, "z": 26}]})
	check("door facing the map edge found", _has(p, "faces the map edge"), str(p))
	p = _problems("spawnwall", {}, [[2, 2], [10, 10]])
	check("spawn point on a wall found", _has(p, "spawn point (10, 10)"), str(p))
	p = _problems("spawninside", {}, [[2, 2], [13, 13]])
	check("spawn point inside a building found", _has(p, "spawn point (13, 13)"), str(p))
	p = _problems("spawnout", {}, [[2, 2], [99, 99]])
	check("spawn point outside the map found", _has(p, "outside the map"), str(p))

	p = _problems("doorblocked", {"trees": [[14.5, 17.5], [13.5, 17.5], [15.5, 17.5], [12.5, 17.5], [16.5, 17.5]]})
	check("door blocked from outside found", _has(p, "cannot be reached from the spawn points"), str(p))
	var split := {"kind": "house", "size": [8, 6], "door_x": 4, "partition": {"x": 4, "gap_z": 1},
		"rooms": [{"rect": [0, 0, 4, 6], "type": "living"}, {"rect": [4, 0, 4, 6], "type": "bedroom"}],
		"containers": [{"pos": [6.5, 3.5], "kind": "cupboard", "table": "living"}]}
	p = _problems("partdoor", {"buildings": [{"template": "split", "x": 10, "z": 10}]}, [[2, 2]], {"split": split})
	check("partition blocking the door found", _has(p, "narrow"), str(p))  # it halves the doorway: the loader says so
	var plug := {"kind": "house", "size": [8, 6], "door_x": 4, "partition": null,
		"rooms": [{"rect": [0, 0, 8, 6], "type": "living"}],
		"containers": [{"pos": [4.5, 5.5], "kind": "cupboard", "table": "living"}]}
	p = _problems("plugdoor", {"buildings": [{"template": "plug", "x": 10, "z": 10}]}, [[2, 2]], {"plug": plug})
	check("container blocking the door found", _has(p, "through the door"), str(p))

	var shelf := {"kind": "house", "size": [8, 6], "door_x": 4, "partition": null,
		"rooms": [{"rect": [0, 0, 8, 6], "type": "store"}],
		"containers": [{"pos": [2.5, 2.5], "kind": "shelf", "table": "store"}, {"pos": [2.5, 2.5], "kind": "shelf", "table": "store"}]}
	p = _problems("twocont", {"buildings": [{"template": "shelf", "x": 10, "z": 10}]}, [[2, 2]], {"shelf": shelf})
	check("two containers on one cell found", _has(p, "share the cell"), str(p))
	var wallc := shelf.duplicate(true)
	wallc["containers"] = [{"pos": [0.5, 2.5], "kind": "shelf", "table": "store"}]
	p = _problems("wallcont", {"buildings": [{"template": "shelf", "x": 10, "z": 10}]}, [[2, 2]], {"shelf": wallc})
	check("container on a wall found", _has(p, "sits on a wall"), str(p))
	var boxed := shelf.duplicate(true)
	boxed["containers"] = [{"pos": [3.5, 5.5], "kind": "shelf", "table": "store"}, {"pos": [4.5, 5.5], "kind": "shelf", "table": "store"},
		{"pos": [3.5, 4.5], "kind": "shelf", "table": "store"}, {"pos": [4.5, 4.5], "kind": "shelf", "table": "store"}]
	p = _problems("boxed", {"buildings": [{"template": "shelf", "x": 10, "z": 10}]}, [[2, 2]], {"shelf": boxed})
	check("walled-in doorway found", _has(p, "through the door"), str(p))

	# A 5 x 4 m room behind a doorway, with a bed. Along x the bed closes the way in; turned, it stands aside.
	var bedroom := {"kind": "house", "size": [5, 8], "door_x": 2, "partition": null, "walls": [[0, 4, 1, 4], [3, 4, 5, 4]],
		"rooms": [{"rect": [0, 0, 5, 4], "type": "bedroom"}, {"rect": [0, 4, 5, 4], "type": "living"}],
		"containers": [{"pos": [2.0, 3.0], "kind": "bed", "table": "bed"}]}
	p = _problems("bedacross", {"buildings": [{"template": "bedroom", "x": 10, "z": 10}]}, [[2, 2]], {"bedroom": bedroom})
	check("a bed across the way into a room is found", p.size() == 1 and _has(p, "bedroom of template bedroom"), str(p))
	var aside := bedroom.duplicate(true)
	aside["containers"] = [{"pos": [4.5, 2.0], "kind": "bed", "table": "bed", "turn": 1}]
	p = _problems("bedaside", {"buildings": [{"template": "bedroom", "x": 10, "z": 10}]}, [[2, 2]], {"bedroom": aside})
	check("a turned bed along the side wall passes", p.is_empty(), str(p))

	p = _problems("veh", {"vehicles": [{"x": 13.5, "z": 13.5, "rot": 0, "fuel": 10}]})
	check("vehicle inside a building found", _has(p, "vehicle"), str(p))
	p = _problems("tree", {"trees": [[12.5, 12.5]]})
	check("tree inside a building found", _has(p, "inside a building"), str(p))
	p = _problems("island", {}, [[2, 2], [25, 25]])
	check("plain open ground is reachable", p.is_empty(), str(p))
	p = _problems("ring", {"trees": [[24.5, 25.5], [26.5, 25.5], [25.5, 24.5], [25.5, 26.5]]}, [[2, 2], [25, 25]])
	check("spawn point walled in by trees found", _has(p, "cannot reach the first spawn point"), str(p))

	_share()
	_sections()
	_granaries()
	_cupboards()

	var bad := MapChecker.check(MapData.load_map("nope"))
	check("missing map is a problem", not bad.is_empty())

	print("map check unit done: %d failure(s)" % fails)
	quit(fails)
	return true
