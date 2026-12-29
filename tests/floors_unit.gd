extends SceneTree
## Headless unit test: buildings with several storeys (stairs, upper walls, rooms, room doors and containers),
## as read from the templates by map_data.gd.
## Run: godot --headless --path <project> --script res://tests/floors_unit.gd

const MapData := preload("res://scripts/map_data.gd")
const GEOM := preload("res://scripts/building_geometry.gd")
const BASE := "user://floor_maps"

var fails := 0


## Counts script errors: a bad map must be reported, never crash the loader halfway.
class ScriptErrors:
	extends Logger
	var seen: Array[String] = []

	func _log_error(_function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool,
			error_type: int, _backtraces: Array[ScriptBacktrace]) -> void:
		if error_type == Logger.ERROR_TYPE_SCRIPT:
			seen.append("%s:%d %s %s" % [file, line, code, rationale])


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


func _upper(extra: Dictionary = {}) -> Dictionary:
	var out := {"rooms": [{"rect": [0, 0, 12, 10], "type": "bedroom"}], "walls": [], "containers": [
		{"pos": [10, 2], "kind": "cupboard", "table": "living"}, {"pos": [10, 8], "kind": "cupboard", "table": "living"}]}
	out.merge(extra, true)
	return out


func _template(extra: Dictionary = {}) -> Dictionary:
	var out := {"kind": "house", "size": [12, 10], "door_x": 6, "partition": null,
		"rooms": [{"rect": [0, 0, 12, 10], "type": "living"}],
		"containers": [{"pos": [10, 8], "kind": "cupboard", "table": "living"}],
		"stairs": [{"at": [1, 2], "dir": "n", "floor": 0}], "floors": [_upper()]}
	out.merge(extra, true)
	return out


## One chunk with the template at (6, 10).
func _map(name: String, extra: Dictionary = {}) -> RefCounted:
	var dir := "%s/%s" % [BASE, name]
	_write(dir + "/map.json", {"name": name, "format": 1, "chunk_min": [0, 0], "chunk_max": [0, 0], "spawn_points": [[2, 2]]})
	_write(dir + "/buildings.json", {"two": _template(extra)})
	_write(dir + "/chunks/0_0.json", {"buildings": [{"template": "two", "x": 6, "z": 10}]})
	return MapData.load_map(name, BASE)


## The template as a large building at (-6, 10), so it crosses the x = 0 chunk border.
func _large_map(name: String, extra: Dictionary = {}) -> RefCounted:
	var dir := "%s/%s" % [BASE, name]
	_write(dir + "/map.json", {"name": name, "format": 1, "chunk_min": [-1, 0], "chunk_max": [0, 0],
		"spawn_points": [[-20, 2]], "large": [{"template": "two", "x": -6, "z": 10}]})
	_write(dir + "/buildings.json", {"two": _template(extra)})
	return MapData.load_map(name, BASE)


func _has(list: Array, text: String) -> bool:
	for e in list:
		if str(e).contains(text):
			return true
	return false


func _sorted(a: Array) -> Array:
	var out := a.duplicate()
	out.sort()
	return out


func _cells(segments: Array) -> Array:
	var out: Array = []
	for s in segments:
		out.append_array(GEOM.segment_cells(s[0], s[1]))
	return out


func _process(_delta: float) -> bool:
	_geometry()
	_house()
	_three_storeys()
	_across_chunks()
	_room_doors()
	_bad_input()
	print("floors unit done: %d failure(s)" % fails)
	quit(fails)
	return true


func _geometry() -> void:
	check("floor_of", [-1.0, 0.0, 1.3, 1.5, 2.8, 5.6, 20.0].map(func(y): return GEOM.floor_of(y)) == [0, 0, 0, 1, 1, 2, 2])
	check("same_level", GEOM.same_level(0.0, 1.3) and not GEOM.same_level(0.0, 1.4) and GEOM.same_level(2.8, 2.0))
	var ends := {
		"n": [Vector2(2.5, 8.5), Vector2(2.5, 2.5)], "s": [Vector2(2.5, 2.5), Vector2(2.5, 8.5)]}
	for dir in ends:
		var e: Dictionary = GEOM.stair_ends({"rect": Rect2i(1, 3, 3, 5), "dir": dir, "floor": 0})
		check("stair ends " + dir, e == {"bottom": ends[dir][0], "top": ends[dir][1]}, str(e))
	for spec in [["e", Vector2(0.5, 4.5), Vector2(6.5, 4.5)], ["w", Vector2(6.5, 4.5), Vector2(0.5, 4.5)]]:
		var s := {"rect": Rect2i(1, 3, 5, 3), "dir": spec[0], "floor": 0}
		var e: Dictionary = GEOM.stair_ends(s)
		check("stair ends " + spec[0], e == {"bottom": spec[1], "top": spec[2]}, str(e))
		var w: Dictionary = GEOM.stair_walls(s)
		var high := Vector2i(6 if spec[0] == "e" else 1, 4)
		var low := Vector2i(1 if spec[0] == "e" else 6, 4)
		check("stair walls " + spec[0], high in _cells(w[0]) and not low in _cells(w[0])
			and low in _cells(w[1]) and not high in _cells(w[1])
			and Vector2i(3, 3) in _cells(w[0]) and Vector2i(3, 6) in _cells(w[1]), str(w))
	var slabs: Array = GEOM.slab_rects(Rect2i(0, 0, 10, 10), [Rect2i(2, 2, 3, 3), Rect2i(8, 8, 5, 5)])
	var area := 0
	for r in slabs:
		area += r.get_area()
	check("slab with two holes, one over the edge", area == 100 - 9 - 4, str(slabs))


func _house() -> void:
	var m = _map("house")
	check("two-storey house loads", m.ok(), str(m.errors))
	var plan: Dictionary = m.plan(Vector2i.ZERO)
	var b: Dictionary = plan["buildings"][0]
	check("storeys is 2", b.get("storeys") == 2, str(b.get("storeys")))
	var stairs: Array = b.get("stairs", [])
	check("flight rect", stairs == [{"rect": Rect2i(7, 12, 3, 5), "dir": "n", "floor": 0}], str(stairs))
	if stairs.size() != 1:
		return
	var ends: Dictionary = GEOM.stair_ends(stairs[0])
	check("flight ends", ends == {"bottom": Vector2(8.5, 17.5), "top": Vector2(8.5, 11.5)}, str(ends))
	for spec in [[Vector3(8.5, 1.4, 14.5), 1.4], [Vector3(8.5, 0.0, 17.5), 0.0], [Vector3(8.5, 2.8, 11.5), 2.8],
			[Vector3(12.0, 2.8, 14.0), 2.8], [Vector3(8.5, 0.0, 11.0), 0.0]]:
		var h: float = GEOM.height_at(stairs, spec[0])
		check("height at " + str(spec[0]), is_equal_approx(h, spec[1]), str(h))

	var ground: Array = GEOM.wall_cells(b)
	check("ground flight walls", Vector2i(7, 14) in ground and Vector2i(10, 14) in ground and Vector2i(8, 12) in ground
		and not Vector2i(8, 17) in ground)
	var upper: Array = b.get("upper", [])
	check("one upper floor with its room", upper.size() == 1 and upper[0]["floor"] == 1
		and upper[0]["rooms"] == [{"rect": Rect2i(6, 10, 12, 10), "type": "bedroom"}], str(upper))
	if upper.size() != 1:
		return
	var up: Array = _cells(upper[0]["segments"])
	check("upper flight walls", Vector2i(7, 14) in up and Vector2i(10, 14) in up and Vector2i(8, 17) in up
		and not Vector2i(8, 12) in up)
	check("upper outer walls have no door gap", Vector2i(11, 20) in up and Vector2i(12, 20) in up
		and Vector2i(6, 10) in up and Vector2i(18, 19) in up)
	var cts: Array = plan["containers"].map(func(ct): return [ct["id"], ct["floor"]])
	check("container ids and floors", cts == [["c_0_0_0", 0], ["c_0_0_1", 1], ["c_0_0_2", 1]], str(cts))
	check("no room doors", b.get("room_doors") == [])

	var slabs: Array = GEOM.slab_rects(b["rect"], [stairs[0]["rect"]])
	var area := 0
	var clear := true
	for i in slabs.size():
		area += slabs[i].get_area()
		clear = clear and b["rect"].encloses(slabs[i]) and not slabs[i].intersects(stairs[0]["rect"])
		for j in range(i + 1, slabs.size()):
			clear = clear and not slabs[i].intersects(slabs[j])
	check("slab covers the floor minus the flight", area == 120 - 15 and clear, str(slabs))

	# Ordinary one-storey buildings have the new keys too.
	var flat = _map("flat", {"floors": [], "stairs": []})
	var f: Dictionary = flat.plan(Vector2i.ZERO)["buildings"][0]
	check("one storey", flat.ok() and f["storeys"] == 1 and f["stairs"] == [] and f["upper"] == [], str(flat.errors))


func _three_storeys() -> void:
	var m = _map("tower", {"stairs": [{"at": [1, 2], "dir": "n", "floor": 0}, {"at": [5, 2], "dir": "n", "floor": 1}],
		"floors": [_upper(), _upper()]})
	check("three-storey house loads", m.ok(), str(m.errors))
	var plan: Dictionary = m.plan(Vector2i.ZERO)
	var b: Dictionary = plan["buildings"][0]
	check("storeys is 3", b["storeys"] == 3, str(b["storeys"]))
	check("flight from floor 1", b["stairs"].size() == 2
		and b["stairs"][1] == {"rect": Rect2i(11, 12, 3, 5), "dir": "n", "floor": 1}, str(b["stairs"]))
	if b["upper"].size() != 2:
		check("two upper floors", false, str(b["upper"]))
		return
	var one: Array = _cells(b["upper"][0]["segments"])
	var two: Array = _cells(b["upper"][1]["segments"])
	# The second flight: high end (north) walled on floor 1, low end (south) on floor 2, sides on both.
	check("floor 1 walls of the second flight", Vector2i(12, 12) in one and not Vector2i(12, 17) in one
		and Vector2i(11, 14) in one and Vector2i(14, 14) in one)
	check("floor 2 walls of the second flight", Vector2i(12, 17) in two and not Vector2i(12, 12) in two
		and Vector2i(11, 14) in two and Vector2i(14, 14) in two and not Vector2i(7, 14) in two)
	check("no floor 1 flight walls on the ground", not Vector2i(11, 14) in GEOM.wall_cells(b))
	var cts: Array = plan["containers"].map(func(ct): return [ct["id"], ct["floor"]])
	check("floor 2 containers", cts == [["c_0_0_0", 0], ["c_0_0_1", 1], ["c_0_0_2", 1], ["c_0_0_3", 2],
		["c_0_0_4", 2]], str(cts))


func _across_chunks() -> void:
	var extra := {"floors": [_upper({"walls": [[7, 0, 7, 1], [7, 3, 7, 6], [7, 8, 7, 10], [7, 5, 12, 5]],
		"room_doors": [{"at": [7, 2], "axis": "v"}, {"at": [7, 7], "axis": "v"}]})]}
	var m = _large_map("large", extra)
	check("large two-storey map loads", m.ok(), str(m.errors))
	var whole: Dictionary = m.large_buildings()[0]
	var cells: Array = []
	var rooms := 0
	var home := true
	var flights := {}
	var doors: Array = []
	for c in m.data_chunks():
		var area := Rect2i(c * MapData.CHUNK, Vector2i(MapData.CHUNK, MapData.CHUNK))
		for b in m.plan(c)["buildings"]:
			for u in b["upper"]:
				for cell in _cells(u["segments"]):
					cells.append(cell)
					home = home and area.has_point(cell)
				for room in u["rooms"]:
					rooms += room["rect"].get_area()
					home = home and area.encloses(room["rect"])
			flights[c] = b["stairs"]
			for d in b["room_doors"]:
				doors.append([d["id"], MapData.chunk_of(Vector3(d["pos"].x, 0, d["pos"].y)) == c])
	check("pieces have the whole upper walls, none twice", _sorted(cells) == _sorted(_cells(whole["upper"][0]["segments"])),
		"%d piece cells, %d whole" % [cells.size(), _cells(whole["upper"][0]["segments"]).size()])
	check("upper walls and rooms are in their chunk", home)
	check("upper rooms cover the floor", rooms == 120, str(rooms))
	# The flight is x -5..-2: only the west chunk touches it.
	check("only the chunk with the flight has it", flights == {Vector2i(-1, 0): whole["stairs"], Vector2i(0, 0): []}, str(flights))
	check("each room door in its own chunk", _sorted(doors) == [["d_L0_r1_0", true], ["d_L0_r1_1", true]], str(doors))
	var ids: Array = []
	for c in m.data_chunks():
		ids.append_array(m.plan(c)["containers"].map(func(ct): return "%s/%d" % [ct["id"], ct["floor"]]))
	check("large container ids and floors", _sorted(ids) == ["c_L0_0/0", "c_L0_1/1", "c_L0_2/1"], str(ids))

	# A flight across the border is in both pieces.
	m = _large_map("across", {"stairs": [{"at": [5, 2], "dir": "n", "floor": 0}]})
	check("flight across the border loads", m.ok(), str(m.errors))
	for c in m.data_chunks():
		check("flight across the border in " + str(c), m.plan(c)["buildings"][0]["stairs"].size() == 1)


func _room_doors() -> void:
	var m = _map("room_doors", {"floors": [_upper({"walls": [[7, 0, 7, 1], [7, 3, 7, 6], [7, 8, 7, 10], [7, 5, 12, 5]],
		"room_doors": [{"at": [7, 2], "axis": "v"}, {"at": [7, 7], "axis": "v"}]})]})
	check("room doors load", m.ok(), str(m.errors))
	var b: Dictionary = m.plan(Vector2i.ZERO)["buildings"][0]
	var doors: Array = b.get("room_doors", [])
	check("two room doors", doors == [{"id": "d_0_0_0_r1_0", "pos": Vector2i(13, 12), "axis": "v", "floor": 1},
		{"id": "d_0_0_0_r1_1", "pos": Vector2i(13, 17), "axis": "v", "floor": 1}], str(doors))
	check("outer doors only in doors", b["doors"].size() == 1)
	var up: Array = _cells(b["upper"][0]["segments"])
	for c in [Vector2i(13, 11), Vector2i(13, 12), Vector2i(13, 16), Vector2i(13, 17)]:
		check("room door gap open at " + str(c), not c in up)

	m = _map("ground_door", {"walls": [[1, 8, 3, 8], [5, 8, 7, 8]], "room_doors": [{"at": [4, 8], "axis": "h"}]})
	check("ground room door loads", m.ok(), str(m.errors))
	doors = m.plan(Vector2i.ZERO)["buildings"][0]["room_doors"]
	check("ground room door", doors == [{"id": "d_0_0_0_r0_0", "pos": Vector2i(10, 18), "axis": "h", "floor": 0}], str(doors))


## Loads a template with `extra`, which must be reported with one of `words` and cause no script error.
func _rejected(label: String, extra: Dictionary, words: Array) -> void:
	for large in [false, true]:
		var full := label + (" (large)" if large else "")
		var log := ScriptErrors.new()
		OS.add_logger(log)
		var m = _large_map("bad_large", extra) if large else _map("bad", extra)
		for c in m.data_chunks():
			m.plan(c)
		OS.remove_logger(log)
		check(full + ": no script error", log.seen.is_empty(), str(log.seen))
		check(full + " rejected", words.any(func(w): return _has(m.errors, w)), str(m.errors))


func _bad_input() -> void:
	var walls := [[7, 0, 7, 1], [7, 3, 7, 8]]
	for spec in [["room door on a wall", {"at": [7, 5], "axis": "v"}], ["room door with no wall beside", {"at": [9, 5], "axis": "v"}],
			["room door with one wall end missing", {"at": [7, 9], "axis": "v"}], ["room door bad axis", {"at": [7, 2], "axis": "x"}],
			["room door without at", {"axis": "v"}],
			["room door with a bad at", {"at": [7, []], "axis": "v"}]]:
		_rejected(spec[0], {"floors": [_upper({"walls": walls, "room_doors": [spec[1]]})]}, ["door"])
	# The front door's gap has wall on both sides, but it is not an interior wall.
	_rejected("room door in the outer wall", {"room_doors": [{"at": [6, 10], "axis": "h"}]}, ["door"])
	_rejected("two room doors in one gap", {"floors": [_upper({"walls": walls,
		"room_doors": [{"at": [7, 2], "axis": "v"}, {"at": [7, 2], "axis": "v"}]})]}, ["door"])
	_rejected("room doors not a list", {"room_doors": 5}, ["door"])

	# Bad ground walls and rooms next to a room door are reported too.
	for bad in [{"walls": [5]}, {"rooms": [5]}]:
		var extra := {"room_doors": [{"at": [4, 8], "axis": "h"}]}
		extra.merge(bad)
		_rejected("ground %s with a room door" % str(bad), extra, ["template two"])
	for bad in [5, [5], [{"kind": "cupboard"}]]:
		_rejected("ground containers %s" % str(bad), {"containers": bad}, ["container"])
	for bad in [5, [5], [[1]]]:
		_rejected("pumps %s" % str(bad), {"pumps": bad}, ["pump"])
	_rejected("floor checks still run after bad containers", {"containers": 5, "stairs": []}, ["has no stairs"])

	var flight := {"at": [1, 2], "dir": "n", "floor": 0}
	var words := ["stair", "floor"]
	_rejected("three upper floors", {"floors": [_upper(), _upper(), _upper()],
		"stairs": [flight, {"at": [5, 2], "dir": "n", "floor": 1}]}, words)
	_rejected("floor with no flight", {"floors": [_upper(), _upper()]}, words)
	_rejected("flight above the top floor", {"stairs": [flight, {"at": [5, 2], "dir": "n", "floor": 1}]}, words)
	_rejected("bad dir", {"stairs": [{"at": [1, 2], "dir": "up", "floor": 0}]}, words)
	for at in [[0, 2], [9, 2], [1, 1], [1, 4]]:
		_rejected("flight too near a wall at " + str(at), {"stairs": [{"at": at, "dir": "n", "floor": 0}]}, words)
	for at in [[1, 2], [2, 0], [2, 7], [6, 2]]:  # dir e: across is z, along is x
		_rejected("east flight too near a wall at " + str(at), {"stairs": [{"at": at, "dir": "e", "floor": 0}]}, words)
	_rejected("flights share cells", {"stairs": [flight, {"at": [3, 2], "dir": "s", "floor": 0}]}, words)
	for bad in [5, [5], [{"dir": "n", "floor": 0}], [{"at": [1], "dir": "n", "floor": 0}], [{"at": [1, 2], "dir": "n"}],
			[{"at": [1, 2], "dir": "n", "floor": 2}], [{"at": [1.5, 2], "dir": "n", "floor": 0}]]:
		_rejected("stairs %s" % str(bad), {"stairs": bad}, words)
	for bad in [5, [5], null]:
		_rejected("floors %s" % str(bad), {"floors": bad}, words)
	for bad in [{"rooms": 5}, {"rooms": [5]}, {"rooms": [{"rect": [0, 0], "type": "bedroom"}]},
			{"rooms": [{"rect": [0, 0, 13, 10], "type": "bedroom"}]}, {"walls": [5]}, {"walls": [[1, 2, 3]]},
			{"walls": [[1, 2, 3, 4]]}, {"walls": [[0, 0, 0, 10]]}, {"containers": [5]}, {"containers": [{"kind": "cupboard"}]},
			{"containers": [{"pos": [20, 2], "kind": "cupboard"}]},
			{"containers": [{"pos": [2, 2], "kind": "cupboard", "table": "nope"}]}]:
		_rejected("upper floor %s" % str(bad), {"floors": [_upper(bad)]}, words)

	# The smallest clearances are allowed.
	for spec in [[[1, 2], "n"], [[8, 3], "s"], [[2, 1], "e"], [[5, 6], "w"]]:
		var m = _map("edge", {"stairs": [{"at": spec[0], "dir": spec[1], "floor": 0}]})
		check("flight %s %s allowed" % [spec[1], str(spec[0])], m.ok(), str(m.errors))
