extends SceneTree
## Headless unit test: maps stored as region files (map.json "region": 16).
## Run: godot --headless --path <project> --script res://tests/region_unit.gd

const MapData := preload("res://scripts/map_data.gd")
const MapChecker := preload("res://scripts/map_checker.gd")
const BASE := "user://region_maps"
## data_hash of the City before region files existed: maps without "region" must keep loading as they did.
const CITY_HASH := "3a3c28cf4e6dcaabbbf91ba7eab956b0c8ff1e1b73b9b25c44f3f2682236f229"

var fails := 0
var _maps_done := false
var _boot := -1  # which of _saves() the Town world is being hosted with
var _old_world := 0  # instance id of the world of the previous boot
var _frames := 0


func check(name: String, cond: bool, detail: String = "") -> void:
	if cond:
		print("PASS  ", name)
	else:
		fails += 1
		print("FAIL  ", name, "  ", detail)


func _write(path: String, data: Variant) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(data if data is String else JSON.stringify(data))
	f.close()


func _templates() -> Dictionary:
	var hut := {"kind": "house", "size": [8, 6], "door_x": 4, "partition": null,
		"rooms": [{"rect": [0, 0, 8, 6], "type": "living"}],
		"containers": [{"pos": [6.5, 2.5], "kind": "cupboard", "table": "living"}]}
	var wide := {"kind": "house", "size": [10, 6], "door_x": 5, "partition": null,
		"rooms": [{"rect": [0, 0, 10, 6], "type": "living"}],
		"containers": [{"pos": [1.5, 1.5], "kind": "cupboard", "table": "living"},
			{"pos": [8.5, 1.5], "kind": "cupboard", "table": "living"}]}
	return {"hut": hut, "wide": wide}


## A map of region files. `regions`: "rx_rz" -> region data (or raw text). Old files of the same name are removed.
func _map(name: String, chunk_max: Array, regions: Dictionary, extra: Dictionary = {}) -> RefCounted:
	var dir := "%s/%s" % [BASE, name]
	if DirAccess.dir_exists_absolute(dir + "/regions"):
		for old in DirAccess.get_files_at(dir + "/regions"):
			DirAccess.remove_absolute(dir + "/regions/" + old)
	var meta := {"name": name, "format": 1, "region": 16, "chunk_min": [0, 0], "chunk_max": chunk_max,
		"spawn_points": [[2, 2]]}
	meta.merge(extra, true)
	_write(dir + "/map.json", meta)
	_write(dir + "/buildings.json", _templates())
	for key in regions:
		_write("%s/regions/%s.json" % [dir, key], regions[key])
	return MapData.load_map(name, BASE)


## Two regions along x: a hut in chunk (0, 0), one in chunk (16, 0) and a wide building across the border at x 512.
func _two_regions() -> Dictionary:
	var big := {"id": 7, "template": "wide", "x": 508, "z": 18}
	return {
		"0_0": {"chunks": {"0_0": {"buildings": [{"template": "hut", "x": 10, "z": 10}]}}, "large": [big]},
		"1_0": {"chunks": {"16_0": {"buildings": [{"template": "hut", "x": 524, "z": 10}]}}, "large": [big]},
	}


func _has(list: Array, text: String) -> bool:
	return list.any(func(e): return str(e).contains(text))


func _process(_delta: float) -> bool:
	if not _maps_done:
		_maps_done = true
		_two_region_files()
		_negative()
		_hash()
		_zones()
		_cache()
		_bad()
		_rev()
		check("city hash unchanged", MapData.load_map("city").data_hash == CITY_HASH, MapData.load_map("city").data_hash)
		var net = root.get_node("/root/Net")
		net.pending_load = {}
		root.get_node("/root/GameState").map_name = "town"
		net.host()
		_host_next()
		return false
	_frames += 1
	var world = current_scene
	if world == null or world.name != "World" or world.get_instance_id() == _old_world or not world._world_ready:
		if _frames < 600:
			return false
		check("the Town world loads", false, "timeout")
	else:
		_check_hosted(world)
		_old_world = world.get_instance_id()
		if _boot < _saves().size() - 1:
			_host_next()
			return false
	print("region unit done: %d failure(s)" % fails)
	quit(fails)
	return true


func _rev() -> void:
	check("a map without rev is revision 0", _map("norev", [16, 0], _two_regions()).rev == 0)
	check("rev is read from map.json", _map("rev", [16, 0], _two_regions(), {"rev": 2}).rev == 2)


## Saves of the Town (which has no rev, so is revision 0) and whether hosting with each one loads it.
func _saves() -> Array:
	var save := {"seed": 4242, "map": "town", "doors": {"d_0_0_0": true}, "containers": {"c_0_0_0": {"items": []}}}
	return [
		{"name": "another revision", "save": save.merged({"map_rev": 2}), "loads": false},
		{"name": "the same revision", "save": save.merged({"map_rev": 0}), "loads": true},
		{"name": "no revision (before 0.10)", "save": save, "loads": true},
	]


func _host_next() -> void:
	_boot += 1
	_frames = 0
	root.get_node("/root/Net").pending_load = _saves()[_boot]["save"].duplicate(true)
	change_scene_to_file("res://scenes/world.tscn")


func _check_hosted(world: Node) -> void:
	var c: Dictionary = _saves()[_boot]
	var doors: bool = world.door_state.has("d_0_0_0")
	var containers: bool = world.container_state.has("c_0_0_0")
	var seed_kept: bool = root.get_node("/root/GameState").world_seed == 4242
	var got := str([doors, containers, seed_kept])
	if c["loads"]:
		check("a save with %s is loaded" % c["name"], doors and containers and seed_kept, got)
	else:
		check("a save with %s starts a new world" % c["name"],
			world.door_state.is_empty() and world.container_state.is_empty() and not seed_kept, got)
	check("the save records the map revision", world._save_data().get("map_rev") == 0)


func _two_region_files() -> void:
	var m = _map("two", [16, 0], _two_regions())
	check("two region files load", m.ok(), str(m.errors))
	var first: Array = m.plan(Vector2i(0, 0))["buildings"]
	var second: Array = m.plan(Vector2i(16, 0))["buildings"].filter(func(b): return not b.has("large"))
	check("hut from region 0_0", first.size() == 1 and first[0]["id"] == "b_0_0_0", str(first))
	check("hut from region 1_0", second.size() == 1 and second[0]["id"] == "b_16_0_0", str(second))

	var large: Array = m.large_buildings()
	check("large building listed twice is one", large.size() == 1 and large[0]["id"] == "b_L7"
		and large[0]["door_id"] == "d_L7", str(large.map(func(b): return b["id"])))
	for c in [Vector2i(15, 0), Vector2i(16, 0)]:
		check("piece of it in chunk " + str(c), m.plan(c)["buildings"].any(func(b): return b["id"] == "b_L7"))

	var chunks: Array = m.data_chunks()
	chunks.sort()
	check("each covered chunk once", chunks == [Vector2i(0, 0), Vector2i(15, 0), Vector2i(16, 0)], str(chunks))
	var ids: Array = []
	for c in chunks:
		ids.append_array(m.plan(c)["containers"].map(func(ct): return ct["id"]))
	ids.sort()
	check("each container id once", ids == ["c_0_0_0", "c_16_0_0", "c_L7_0", "c_L7_1"], str(ids))
	var p := MapChecker.check(m)
	check("region map passes the checker", p.is_empty(), str(p))


func _negative() -> void:
	var m = _map("negative", [93, 93], {
		"-6_-6": {"chunks": {"-94_-94": {"trees": [[-3000.5, -3000.5]]}}, "large": []},
		"-1_0": {"chunks": {"-1_0": {"trees": [[-1.5, 1.5]]}}, "large": []}}, {"chunk_min": [-94, -94]})
	var chunks: Array = m.data_chunks()
	chunks.sort()
	check("negative region files load", m.ok() and chunks == [Vector2i(-94, -94), Vector2i(-1, 0)], str(m.errors))
	check("negative chunk data is read", m.plan(Vector2i(-94, -94))["trees"] == [Vector2(-3000.5, -3000.5)]
		and m.plan(Vector2i(-1, 0))["trees"] == [Vector2(-1.5, 1.5)])


func _hash() -> void:
	var regions := _two_regions()
	var before: String = _map("hash", [16, 0], regions).data_hash
	check("region map hash is stable", before != "" and MapData.load_map("hash", BASE).data_hash == before)
	regions["1_0"]["chunks"]["16_0"]["buildings"][0]["z"] = 11  # one byte of the file
	var after: String = _map("hash", [16, 0], regions).data_hash
	check("changing a region file changes the hash", after != before)


func _zones() -> void:
	var m = _map("zones", [16, 0], _two_regions(), {"zones": [
		{"id": "west", "rects": [[0, 0, 40, 32], [40, 0, 8, 32]]},
		{"id": "east", "rects": [[500, 0, 40, 16]]}]})
	check("zone map loads", m.ok(), str(m.errors))
	check("zone_at in the first zone", m.zone_at(5.5, 5.5).get("id") == "west")
	check("zone_at in the zone's next chunk", m.zone_at(47.9, 31.9).get("id") == "west")
	check("zone_at in the second zone", m.zone_at(530.0, 8.0).get("id") == "east")
	check("zone_at beside a zone, same chunk", m.zone_at(48.0, 5.0).is_empty())
	check("zone_at in a chunk without zones", m.zone_at(200.0, 5.0).is_empty())
	check("zone_at outside the map", m.zone_at(-1.0, 5.0).is_empty())


func _cache() -> void:
	var regions := {}
	for r in 40:
		regions["%d_0" % r] = {"chunks": {"%d_0" % (r * 16): {"trees": [[r * 512 + 1.5, 1.5]]}}, "large": []}
	var m = _map("many", [39 * 16, 0], regions)
	check("forty regions load", m.ok() and m.data_chunks().size() == 40, str(m.errors))
	var right := true
	for r in 40:
		right = right and m.plan(Vector2i(r * 16, 0))["trees"] == [Vector2(r * 512 + 1.5, 1.5)]
	check("each region's data is read", right)
	check("at most 32 parsed regions are kept", m._regions.size() == 32, str(m._regions.size()))
	m.drop_plan(Vector2i(0, 0))
	check("a dropped region is read again", m.plan(Vector2i(0, 0))["trees"].size() == 1)


func _bad() -> void:
	var m = _map("garbage", [16, 0], {"0_0": "not json {"})
	check("region file that is not JSON", _has(m.errors, "region"), str(m.errors))
	m = _map("list", [16, 0], {"0_0": []})
	check("region file that is not an object", _has(m.errors, "region"), str(m.errors))
	m = _map("misplaced", [16, 0], {"0_0": {"chunks": {"16_0": {}}}})
	check("chunk in the wrong region file", _has(m.errors, "region 0_0") and m.data_chunks().is_empty(), str(m.errors))
	m = _map("outside", [3, 0], {"0_0": {"chunks": {"4_0": {}}}})
	check("chunk outside the map", _has(m.errors, "region 0_0"), str(m.errors))
	var regions := _two_regions()
	regions["1_0"]["large"] = [{"id": 7, "template": "wide", "x": 509, "z": 18}]
	m = _map("differ", [16, 0], regions)
	check("one large id with two places", _has(m.errors, "large 7"), str(m.errors))
	m = _map("size", [16, 0], {}, {"region": 8})
	check("other region sizes rejected", _has(m.errors, "region"), str(m.errors))
	m = _map("both", [16, 0], _two_regions(), {"large": [{"template": "wide", "x": 100, "z": 10}]})
	check("map.json large in a region map rejected", _has(m.errors, "large"), str(m.errors))
