extends SceneTree
## Headless unit test: maps stored as region files (map.json "region": 16).
## Run: godot --headless --path <project> --script res://tests/region_unit.gd

const MapData := preload("res://scripts/map_data.gd")
const MapChecker := preload("res://scripts/map_checker.gd")
const BASE := "user://region_maps"
## data_hash of the City: maps without "region" must keep loading as they did. Update when the map is changed on purpose.
const CITY_HASH := "9120d1fbd713673c1cce70af90359153e3f43dc5ee60695b2ad4bf8bebe49ac5"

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
		_lazy_broken()
		_lazy_borders()
		_lazy_zones()
		_lazy_check()
		check("city hash unchanged", MapData.load_map("city").data_hash == CITY_HASH, MapData.load_map("city").data_hash)
		var net = root.get_node("/root/Net")
		net.pending_load = {}
		root.get_node("/root/GameState").map_name = "town"
		root.get_node("/root/SaveSystem").dir = "user://region_test_saves"  # never touch real saves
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


## Saves of the Town and whether hosting with each one loads it. A map revision does not matter, the format does.
func _saves() -> Array:
	var save := {"seed": 4242, "map": "town", "game": "0.28.0", "version": 7, "doors": {"d_0_0": true},
		"containers": {"probe": {"items": []}}}
	return [
		{"name": "an old format", "save": save.merged({"version": 6}, true), "loads": false},
		{"name": "another revision", "save": save.merged({"map_rev": 2}), "loads": true},
		{"name": "no revision", "save": save, "loads": true},
	]


func _host_next() -> void:
	_boot += 1
	_frames = 0
	root.get_node("/root/Net").pending_load = _saves()[_boot]["save"].duplicate(true)
	change_scene_to_file("res://scenes/world.tscn")


func _check_hosted(world: Node) -> void:
	var c: Dictionary = _saves()[_boot]
	var doors: bool = world.door_state.has("d_0_0")
	var containers: bool = world.container_state.has("probe")
	var seed_kept: bool = root.get_node("/root/GameState").world_seed == 4242
	var got := str([doors, containers, seed_kept])
	if c["loads"]:
		check("a save with %s is loaded" % c["name"], doors and containers and seed_kept, got)
	else:
		check("a save with %s starts a new world" % c["name"],
			world.door_state.is_empty() and world.container_state.is_empty() and not seed_kept, got)
	check("the save records the map revision", world._save_data().get("map_rev") == 0)


func _grid(marks: Dictionary = {}) -> Array:
	var rows: Array = []
	for z in 16:
		var row := ""
		for x in 16:
			row += str(marks.get(Vector2i(x, z), "."))
		rows.append(row)
	return rows


## The hash a lazy map.json carries: buildings.json and the region files by name, then map.json without it.
func _lazy_hash(dir: String, meta_text: String) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	var files: Array = Array(DirAccess.get_files_at(dir + "/regions"))
	files.sort()
	for file in ["buildings.json"] + files:
		var path: String = dir + "/" + file if file == "buildings.json" else dir + "/regions/" + file
		ctx.update(file.to_utf8_buffer())
		ctx.update(FileAccess.get_file_as_bytes(path))
	ctx.update(meta_text.to_utf8_buffer())
	return ctx.finish().hex_encode()


## A region map read on demand (map.json has a hash). Region data without "zones" gets an empty grid.
func _lazy(name: String, chunk_max: Array, regions: Dictionary, extra: Dictionary = {}) -> RefCounted:
	var data := {}
	for key in regions:
		data[key] = regions[key]
		if regions[key] is Dictionary:
			data[key] = regions[key].duplicate()
			data[key].merge({"zones": _grid()})
	_map(name, chunk_max, data, extra)  # writes the files
	var dir := "%s/%s" % [BASE, name]
	var text := FileAccess.get_file_as_string(dir + "/map.json")
	_write(dir + "/map.json", '{"hash":"%s",%s' % [_lazy_hash(dir, text), text.substr(1)])
	return MapData.load_map(name, BASE)


func _lazy_broken() -> void:
	var regions := _two_regions()
	regions["1_0"] = "not json {"
	var m = _lazy("lazybad", [16, 0], regions)
	check("a lazy map with a broken region loads", m.ok(), str(m.errors))
	check("loading reads no region", m._regions.is_empty())
	var stored: String = JSON.parse_string(FileAccess.get_file_as_string(BASE + "/lazybad/map.json"))["hash"]
	check("data_hash is the stored hash", m.data_hash == stored and stored.length() == 64, m.data_hash)
	check("the good region is read", m.plan(Vector2i(0, 0))["containers"].size() > 0 and m.ok(), str(m.errors))
	var plan: Dictionary = m.plan(Vector2i(16, 0))
	check("a broken region is empty", plan["buildings"].is_empty() and plan["containers"].is_empty())
	check("and is reported", _has(m.errors, "region 1_0"), str(m.errors))
	check("no zone there", m.zone_at(530.0, 8.0).is_empty())

	m = _lazy("lazybad", [16, 0], regions)
	m.request_plan(Vector2i(16, 0))
	m.request_plan(Vector2i(17, 0))
	while not (m.plan_ready(Vector2i(16, 0)) and m.plan_ready(Vector2i(17, 0))):
		OS.delay_msec(5)
	check("a broken region is reported from a worker thread", _has(m.errors, "region 1_0"), str(m.errors))

	m = _lazy("lazygone", [16, 0], {"0_0": _two_regions()["0_0"]})
	check("a missing region file is empty land", m.plan(Vector2i(16, 0))["buildings"].is_empty()
		and m.zone_at(530.0, 8.0).is_empty() and m.ok(), str(m.errors))

	var bad := {"0_0": {"chunks": {"16_0": {}}, "large": [], "zones": _grid({Vector2i(0, 0): "4"})}}
	m = _lazy("lazywrong", [16, 0], bad)
	m.plan(Vector2i(0, 0))
	check("a chunk in the wrong lazy region is reported", _has(m.errors, "does not belong"), str(m.errors))
	check("a zone grid with an unknown zone is reported", _has(m.errors, "zones"), str(m.errors))


## A wide building over the corner of four regions.
func _four_regions() -> Dictionary:
	var big := {"id": 3, "template": "wide", "x": 508, "z": 508}
	var out := {}
	for r in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
		var c: Vector2i = r * 16
		out["%d_%d" % [r.x, r.y]] = {"chunks": {"%d_%d" % [c.x, c.y]:
			{"buildings": [{"template": "hut", "x": c.x * 32 + 10, "z": c.y * 32 + 10}]}}, "large": [big]}
	return out


func _lazy_borders() -> void:
	var eager = _map("eager4", [31, 31], _four_regions())
	var listed: Array = eager.data_chunks()
	for c in [Vector2i(15, 15), Vector2i(16, 15), Vector2i(15, 16), Vector2i(16, 16)]:
		var m = _lazy("lazy4", [31, 31], _four_regions())  # loaded from this side first
		var got: Dictionary = m.plan(c)
		var want: Dictionary = eager.plan(c)
		check("chunk %s holds a piece of the large building" % str(c),
			got["buildings"].any(func(b): return b["id"] == "b_508_508" and b["door_id"] == "d_508_508"), str(got["buildings"]))
		check("chunk %s is as in the eager load" % str(c), str(got) == str(want), "%s\n%s" % [got, want])
	var m = _lazy("lazy4", [31, 31], _four_regions())
	var large: Array = m.large_buildings()
	check("a large building in four regions is listed once", large.size() == 1 and large[0]["id"] == "b_508_508",
		str(large.map(func(b): return b["id"])))
	check("data_chunks as in the eager load", m.data_chunks() == listed, str(m.data_chunks()))
	check("lazy containers as in the eager load", str(m.scan_world()) == str(eager.scan_world()) and m.ok(),
		str(m.errors))
	var differ := _four_regions()
	differ["1_1"]["large"] = [{"id": 3, "template": "wide", "x": 509, "z": 508}]
	m = _lazy("lazydiffer", [31, 31], differ)
	m.large_buildings()
	check("one lazy large id with two places", _has(m.errors, "large 3"), str(m.errors))


func _lazy_zones() -> void:
	var regions := _two_regions()
	regions["0_0"]["zones"] = _grid({Vector2i(0, 0): 0, Vector2i(1, 0): 0, Vector2i(2, 3): 1})
	regions["1_0"]["zones"] = _grid({Vector2i(0, 0): 1})
	var m = _lazy("lazyzones", [16, 3], regions, {"zones": [
		{"id": "west", "density": 0.5, "day": 0.7, "night": 1.4}, {"id": "east"}]})
	check("lazy zone map loads", m.ok(), str(m.errors))
	var west: Dictionary = m.zone_at(5.5, 5.5)
	check("zone_at reads the grid", west.get("id") == "west" and west.get("density") == 0.5 and west.get("night") == 1.4,
		str(west))
	check("zone_at in the next chunk", m.zone_at(63.9, 31.9).get("id") == "west")
	check("zone_at: column is chunk x, row is chunk z", m.zone_at(70.0, 100.0).get("id") == "east"
		and m.zone_at(100.0, 70.0).is_empty())
	check("zone_at in the second region", m.zone_at(513.0, 8.0).get("id") == "east")
	check("zone_at is empty for a dot", m.zone_at(200.0, 5.0).is_empty())
	check("zone_at outside the map", m.zone_at(-1.0, 5.0).is_empty() and m.zone_at(600.0, 5.0).is_empty())


func _lazy_check() -> void:
	var m = _lazy("lazycheck", [16, 0], _two_regions())
	var p := MapChecker.check(m)
	check("a lazy map passes the checker", p.is_empty(), str(p))
	var path := BASE + "/lazycheck/regions/1_0.json"
	_write(path, FileAccess.get_file_as_string(path).replace("524", "525"))  # one byte
	p = MapChecker.check(MapData.load_map("lazycheck", BASE))
	check("an edited region file breaks the hash", p.has("map.json: hash does not match the files"), str(p))


func _two_region_files() -> void:
	var m = _map("two", [16, 0], _two_regions())
	check("two region files load", m.ok(), str(m.errors))
	var first: Array = m.plan(Vector2i(0, 0))["buildings"]
	var second: Array = m.plan(Vector2i(16, 0))["buildings"].filter(func(b): return not b.has("large"))
	check("hut from region 0_0", first.size() == 1 and first[0]["id"] == "b_10_10", str(first))
	check("hut from region 1_0", second.size() == 1 and second[0]["id"] == "b_524_10", str(second))

	var large: Array = m.large_buildings()
	check("large building listed twice is one", large.size() == 1 and large[0]["id"] == "b_508_18"
		and large[0]["door_id"] == "d_508_18", str(large.map(func(b): return b["id"])))
	for c in [Vector2i(15, 0), Vector2i(16, 0)]:
		check("piece of it in chunk " + str(c), m.plan(c)["buildings"].any(func(b): return b["id"] == "b_508_18"))

	var chunks: Array = m.data_chunks()
	chunks.sort()
	check("each covered chunk once", chunks == [Vector2i(0, 0), Vector2i(15, 0), Vector2i(16, 0)], str(chunks))
	var ids: Array = []
	for c in chunks:
		ids.append_array(m.plan(c)["containers"].map(func(ct): return ct["id"]))
	ids.sort()
	check("each container id once", ids == ["c_165_125_0", "c_5095_195_0", "c_5165_195_0", "c_5305_125_0"], str(ids))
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
