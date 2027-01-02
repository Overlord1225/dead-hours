extends SceneTree
## Headless unit test: buildings with several storeys (stairs, upper walls, rooms, room doors and containers),
## as read from the templates by map_data.gd, built by chunk_builder.gd and checked by map_checker.gd.
## Run: godot --headless --path <project> --script res://tests/floors_unit.gd

const MapData := preload("res://scripts/map_data.gd")
const GEOM := preload("res://scripts/building_geometry.gd")
const CHECKER := preload("res://scripts/map_checker.gd")
const LARGE := preload("res://tests/large_building_unit.gd")  # for its stub world
const BASE := "user://floor_maps"

var fails := 0
var _ran := false
var _frames := 0
var _leaf  # a room door, checked after a few frames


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
		"stairs": [{"at": [2, 2], "dir": "n", "floor": 0}], "floors": [_upper()]}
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
	if not _ran:
		_ran = true
		_geometry()
		_house()
		_three_storeys()
		_across_chunks()
		_room_doors()
		_bad_input()
		_narrow()
		_checked()
		_built_house()
		_built_flat_and_tower()
		_built_across_chunks()
		# The looping ambience of the Sfx autoload leaks at exit unless the audio thread gets time to drop it.
		for p in root.get_node("Sfx").get_children():
			p.stop()
		return false
	_frames += 1
	if _frames < 10:
		OS.delay_msec(10)
		return false
	var end: Vector3 = _leaf._pivot.transform * Vector3(-_leaf.LEAF_W, 0, 0)
	check("an open leaf stands out from its hinge", _leaf._pivot.position.x > 0.5 and end.z > 1.4 and absf(end.x - _leaf._pivot.position.x) < 0.1,
		"%s %s" % [_leaf._pivot.position, end])
	check("an open door shows no outline", not _leaf._outline.visible)
	_leaf.free()
	print("floors unit done: %d failure(s)" % fails)
	quit(fails)
	return true


func _geometry() -> void:
	var at := Vector2(10, 10)
	check("in_view: a wall 2 m east", GEOM.in_view(Rect2(11.85, 8, 0.3, 6), at, 3.0))
	check("in_view: a wall 2 m south", GEOM.in_view(Rect2(8, 11.85, 6, 0.3), at, 3.0))
	check("in_view: not one to the west", not GEOM.in_view(Rect2(7.85, 8, 0.3, 6), at, 3.0))
	check("in_view: not one to the north", not GEOM.in_view(Rect2(8, 7.85, 6, 0.3), at, 3.0))
	check("in_view: not one 4 m away", not GEOM.in_view(Rect2(13.85, 8, 0.3, 6), at, 3.0))
	var back := GEOM.toward(PI * 1.25)  # the view turned half round
	check("toward: (1, 1) at 45 degrees", GEOM.toward(PI / 4.0).is_equal_approx(Vector2.ONE))
	check("in_view turned: a wall 2 m west", GEOM.in_view(Rect2(7.85, 8, 0.3, 6), at, 3.0, back))
	check("in_view turned: not one to the east", not GEOM.in_view(Rect2(11.85, 8, 0.3, 6), at, 3.0, back))
	var lit := Rect2(10, 10, 4, 4)
	check("covers: a building towards +x +z", GEOM.covers(Rect2(15, 15, 4, 4), lit, 3.0))
	check("covers: not one behind", not GEOM.covers(Rect2(5, 5, 4, 4), lit, 3.0))
	check("covers turned: the one behind", GEOM.covers(Rect2(5, 5, 4, 4), lit, 3.0, back))
	check("covers: square on, only what lines up", GEOM.covers(Rect2(10, 15, 4, 4), lit, 3.0, GEOM.toward(0.0))
		and not GEOM.covers(Rect2(15, 10, 4, 4), lit, 3.0, GEOM.toward(0.0)))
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
	check("flight rect", stairs == [{"rect": Rect2i(8, 12, 3, 5), "dir": "n", "floor": 0}], str(stairs))
	if stairs.size() != 1:
		return
	var ends: Dictionary = GEOM.stair_ends(stairs[0])
	check("flight ends", ends == {"bottom": Vector2(9.5, 17.5), "top": Vector2(9.5, 11.5)}, str(ends))
	for spec in [[Vector3(9.5, 1.4, 14.5), 1.4], [Vector3(9.5, 0.0, 17.5), 0.0], [Vector3(9.5, 2.8, 11.5), 2.8],
			[Vector3(12.0, 2.8, 14.0), 2.8], [Vector3(9.5, 0.0, 11.0), 0.0]]:
		var h: float = GEOM.height_at(stairs, spec[0])
		check("height at " + str(spec[0]), is_equal_approx(h, spec[1]), str(h))

	var ground: Array = GEOM.wall_cells(b)
	check("ground flight walls", Vector2i(8, 14) in ground and Vector2i(11, 14) in ground and Vector2i(9, 12) in ground
		and not Vector2i(9, 17) in ground)
	var upper: Array = b.get("upper", [])
	check("one upper floor with its room", upper.size() == 1 and upper[0]["floor"] == 1
		and upper[0]["rooms"] == [{"rect": Rect2i(6, 10, 12, 10), "type": "bedroom"}], str(upper))
	if upper.size() != 1:
		return
	var up: Array = _cells(upper[0]["segments"])
	check("upper flight walls", Vector2i(8, 14) in up and Vector2i(11, 14) in up and Vector2i(9, 17) in up
		and not Vector2i(9, 12) in up)
	check("upper outer walls have no door gap", Vector2i(11, 20) in up and Vector2i(12, 20) in up
		and Vector2i(6, 10) in up and Vector2i(18, 19) in up)
	var cts: Array = plan["containers"].map(func(ct): return [ct["id"], ct["floor"]])
	check("container ids and floors", cts == [["c_160_180_0", 0], ["c_160_120_1", 1], ["c_160_180_1", 1]], str(cts))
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
	var m = _map("tower", {"stairs": [{"at": [2, 2], "dir": "n", "floor": 0}, {"at": [5, 2], "dir": "n", "floor": 1}],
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
		and Vector2i(11, 14) in two and Vector2i(14, 14) in two and not Vector2i(8, 14) in two)
	check("no floor 1 flight walls on the ground", not Vector2i(14, 14) in GEOM.wall_cells(b))
	var cts: Array = plan["containers"].map(func(ct): return [ct["id"], ct["floor"]])
	check("floor 2 containers", cts == [["c_160_180_0", 0], ["c_160_120_1", 1], ["c_160_180_1", 1], ["c_160_120_2", 2],
		["c_160_180_2", 2]], str(cts))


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
	# The flight is x -4..-1: only the west chunk touches it.
	check("only the chunk with the flight has it", flights == {Vector2i(-1, 0): whole["stairs"], Vector2i(0, 0): []}, str(flights))
	check("each room door in its own chunk", _sorted(doors) == [["d_-6_10_r1_1_12", true], ["d_-6_10_r1_1_17", true]], str(doors))
	var ids: Array = []
	for c in m.data_chunks():
		ids.append_array(m.plan(c)["containers"].map(func(ct): return "%s/%d" % [ct["id"], ct["floor"]]))
	check("large container ids and floors", _sorted(ids) == ["c_40_120_1/1", "c_40_180_0/0", "c_40_180_1/1"], str(ids))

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
	check("two room doors", doors == [{"id": "d_6_10_r1_13_12", "pos": Vector2i(13, 12), "axis": "v", "floor": 1, "swing": "", "hinge": ""},
		{"id": "d_6_10_r1_13_17", "pos": Vector2i(13, 17), "axis": "v", "floor": 1, "swing": "", "hinge": ""}], str(doors))
	check("outer doors only in doors", b["doors"].size() == 1)
	var up: Array = _cells(b["upper"][0]["segments"])
	for c in [Vector2i(13, 11), Vector2i(13, 12), Vector2i(13, 16), Vector2i(13, 17)]:
		check("room door gap open at " + str(c), not c in up)

	m = _map("ground_door", {"walls": [[0, 8, 3, 8], [5, 8, 7, 8]], "room_doors": [{"at": [4, 8], "axis": "h"}],
		"floors": [], "stairs": []})
	check("ground room door loads", m.ok(), str(m.errors))
	doors = m.plan(Vector2i.ZERO)["buildings"][0]["room_doors"]
	check("ground room door", doors == [{"id": "d_6_10_r0_10_18", "pos": Vector2i(10, 18), "axis": "h", "floor": 0, "swing": "", "hinge": ""}], str(doors))

	# A doorway at the end of a wall: the wall across it is its other side.
	m = _map("corner_door", {"walls": [[0, 8, 5, 8], [7, 5, 7, 10]], "room_doors": [{"at": [6, 8], "axis": "h",
		"swing": "n", "hinge": "e"}], "floors": [], "stairs": []})
	check("room door beside a wall across it loads", m.ok(), str(m.errors))
	check("its swing and hinge are kept", m.plan(Vector2i.ZERO)["buildings"][0]["room_doors"][0]["swing"] == "n"
		and m.plan(Vector2i.ZERO)["buildings"][0]["room_doors"][0]["hinge"] == "e")

	# The leaf of a door hung on the right, swinging to its +z.
	_leaf = load("res://scripts/door.gd").new()
	_leaf.id = "d_6_10_r0_10_18"
	_leaf.inner = true
	_leaf.hinge = 1.0
	_leaf.outward = 1.0
	root.add_child(_leaf)
	_leaf.apply_state(true, 0, true)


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
	# Wall before the gap, but it opens into the room after it.
	_rejected("room door with one wall end missing", {"floors": [_upper({"walls": [[7, 0, 7, 6]],
		"room_doors": [{"at": [7, 7], "axis": "v"}]})]}, ["door"])
	var walls := [[7, 0, 7, 1], [7, 3, 7, 8]]
	for spec in [["room door on a wall", {"at": [7, 5], "axis": "v"}], ["room door with no wall beside", {"at": [9, 5], "axis": "v"}],
			["room door bad axis", {"at": [7, 2], "axis": "x"}],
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

	for bad in [5, {}, [], "x", {"x": 7}, {"x": "7", "gap_z": 3}]:
		_rejected("partition %s" % str(bad), {"partition": bad}, ["partition"])

	var flight := {"at": [2, 2], "dir": "n", "floor": 0}
	var words := ["stair", "floor"]
	_rejected("three upper floors", {"floors": [_upper(), _upper(), _upper()],
		"stairs": [flight, {"at": [5, 2], "dir": "n", "floor": 1}]}, words)
	_rejected("floor with no flight", {"floors": [_upper(), _upper()]}, words)
	_rejected("flight above the top floor", {"stairs": [flight, {"at": [5, 2], "dir": "n", "floor": 1}]}, words)
	_rejected("bad dir", {"stairs": [{"at": [1, 2], "dir": "up", "floor": 0}]}, words)
	for at in [[1, 1], [1, 4], [1, 2], [8, 2], [2, 1], [2, 4]]:
		_rejected("flight too near a wall at " + str(at), {"stairs": [{"at": at, "dir": "n", "floor": 0}]}, words)
	for at in [[1, 2], [6, 2], [2, 1], [2, 6]]:  # dir e: across is z, along is x
		_rejected("east flight too near a wall at " + str(at), {"stairs": [{"at": at, "dir": "e", "floor": 0}]}, words)
	_rejected("flights share cells", {"stairs": [flight, {"at": [4, 2], "dir": "s", "floor": 0}]}, words)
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

	# The smallest clearances are allowed, and so is a long side lying on an outer wall.
	for spec in [[[2, 2], "n"], [[7, 3], "s"], [[2, 2], "e"], [[5, 5], "w"], [[0, 2], "n"], [[9, 2], "n"], [[2, 0], "e"], [[2, 7], "e"]]:
		var m = _map("edge", {"stairs": [{"at": spec[0], "dir": spec[1], "floor": 0}]})
		check("flight %s %s allowed" % [spec[1], str(spec[0])], m.ok(), str(m.errors))


## Two parallel walls 1 m apart leave 0.7 m, the width of the player, who jams there.
func _narrow() -> void:
	var tight := {
		"wall beside an outer wall": {"walls": [[1, 0, 1, 5]]},
		"two walls": {"walls": [[7, 0, 7, 4], [8, 2, 8, 6]]},
		"two walls along x": {"walls": [[0, 8, 4, 8], [2, 9, 6, 9]]},
		"partition beside an outer wall": {"partition": {"x": 11, "gap_z": 3}},
		"upper walls": {"floors": [_upper({"walls": [[10, 0, 10, 5], [11, 0, 11, 5]]})]},
		"wall beside the flight": {"walls": [[6, 3, 6, 6]]},
		"upper wall beside the flight": {"floors": [_upper({"walls": [[6, 3, 6, 6]]})]},
		"two flights": {"floors": [_upper(), _upper()],
			"stairs": [{"at": [2, 2], "dir": "n", "floor": 0}, {"at": [6, 2], "dir": "n", "floor": 1}]},
		# City's house_concrete: a stub in the middle of a doorway leaves 1 m on each side.
		"stub in a doorway": {"floors": [], "stairs": [], "walls": [[0, 8, 4, 8], [6, 8, 12, 8], [5, 4, 5, 5], [5, 7, 5, 8]]},
		"1 m doorway": {"walls": [[7, 0, 7, 4], [7, 5, 7, 10]]},
		"wall end 1 m short of a wall": {"walls": [[7, 0, 7, 4], [6, 5, 10, 5]]},
		"wall end 1 m short of the outer wall": {"walls": [[1, 8, 4, 8]]},
		"upper wall end 1 m short of the flight": {"floors": [_upper({"walls": [[6, 4, 10, 4]]})]},
	}
	for label in tight:
		_rejected("narrow: " + label, tight[label], ["narrow"])
	var roomy := {
		"2 m doorway": {"walls": [[7, 0, 7, 3], [7, 5, 7, 10]]},
		"walls that meet": {"walls": [[7, 0, 7, 5], [7, 5, 12, 5]]},
		"walls 2 m apart": {"walls": [[7, 0, 7, 4], [9, 0, 9, 4]]},
		"walls 1 m apart that do not overlap": {"walls": [[7, 0, 7, 3], [8, 3, 8, 6]]},
		"flights that share a wall line": {"floors": [_upper(), _upper()],
			"stairs": [{"at": [2, 2], "dir": "n", "floor": 0}, {"at": [5, 2], "dir": "n", "floor": 1}]},
	}
	for label in roomy:
		var m = _map("roomy", roomy[label])
		check("not narrow: " + label, m.ok(), str(m.errors))
	for name in ["city", "town", "lab"]:
		var m = MapData.load_map(name)
		var errs: Array = m.validate_all() if m.ok() else m.errors
		check("%s templates load without errors" % name, errs.is_empty(), str(errs))


## The map checker finds what cannot be reached upstairs, and containers and walls in the way of a flight.
func _checked() -> void:
	var clean := {
		"house2": _map("check_house", _house2()),
		"three storeys": _map("check_tower", {"stairs": [{"at": [2, 2], "dir": "n", "floor": 0},
			{"at": [5, 2], "dir": "n", "floor": 1}], "floors": [_upper(), _upper()]}),
		"a large house2": _large_map("check_large", _house2()),
		"the lab map": MapData.load_map("lab"),
		"a wall along the closed end of a flight": _map("check_end", {"walls": [[0, 2, 7, 2]]}),
	}
	for label in clean:
		var found: Array = CHECKER.check(clean[label])
		check("checker passes " + label, found.is_empty(), str(found))

	var box := func(at: Array) -> Dictionary: return {"pos": at, "kind": "cupboard", "table": "living"}
	var rooms := [{"rect": [0, 0, 7, 10], "type": "hall"}, {"rect": [7, 0, 5, 5], "type": "bedroom"},
		{"rect": [7, 5, 5, 5], "type": "bathroom"}]
	# Each has exactly one thing wrong with it: {label: [template keys, words the one problem has]}.
	var cases := {
		"upper container walled in": [{"floors": [_upper({"walls": [[9, 0, 9, 4], [9, 4, 12, 4]]})]},
			["cannot be reached", "floor 1"]],
		"upper container on a wall": [{"floors": [_upper({"walls": [[7, 0, 7, 4]], "containers": [box.call([7, 2])]})]},
			["sits on a wall", "floor 1"]],
		"container at the foot of a flight": [{"containers": [box.call([3, 7])]}, ["foot of the stairs"]],
		"container at the top of a flight": [{"floors": [_upper({"containers": [box.call([3, 1])]})]}, ["top of the stairs"]],
		"container inside a flight": [{"containers": [box.call([3, 4])]}, ["inside the stairs"]],
		"upper container inside a flight": [{"floors": [_upper({"containers": [box.call([3, 4])]})]}, ["inside the stairs"]],
		"upper wall across the top of a flight": [{"floors": [_upper({"walls": [[3, 0, 3, 2]]})]},
			["top of the stairs", "floor 1"]],
		"ground wall across a flight": [{"walls": [[0, 5, 7, 5]]}, ["across the stairs", "floor 0"]],
		"upper wall across a flight": [{"floors": [_upper({"walls": [[0, 5, 7, 5]]})]}, ["across the stairs", "floor 1"]],
		"upper wall across the exit of a flight": [{"floors": [_upper({"walls": [[0, 2, 7, 2]]})]},
			["across the stairs", "floor 1"]],
		"upper room with no way in": [{"floors": [_upper({"rooms": rooms, "containers": [],
			"walls": [[7, 0, 7, 6], [7, 8, 7, 10], [7, 5, 12, 5]], "room_doors": [{"at": [7, 7], "axis": "v"}]})]},
			["bedroom", "floor 1"]],
		"two upper containers on one cell": [{"floors": [_upper({"containers": [box.call([10, 2]), box.call([10, 2])]})]},
			["share the cell", "floor 1"]],
	}
	for label in cases:
		var found: Array = CHECKER.check(_map("check_bad", cases[label][0]))
		# The same mistake also leaves a room that cannot be walked into (tests/map_check_unit.gd covers that rule).
		found = found.filter(func(l): return not l.contains("cannot be walked into"))
		check("checker: " + label, found.size() == 1 and cases[label][1].all(func(w): return found[0].contains(w))
			and (found[0].contains("floor") or found[0].contains("stair")), str(found))

	# The bedroom's only door has both cells on the bedroom side taken.
	var blocked: Array = CHECKER.check(_map("check_door", {"floors": [_upper({"rooms": rooms,
		"walls": [[7, 0, 7, 1], [7, 3, 7, 6], [7, 8, 7, 10], [7, 5, 12, 5]],
		"room_doors": [{"at": [7, 2], "axis": "v"}, {"at": [7, 7], "axis": "v"}],
		"containers": [box.call([8, 1]), box.call([8, 2])]})]}))
	check("checker: room door blocked on one side", _has(blocked, "room door d_6_10_r1_13_12 on floor 1"), str(blocked))


## house2: the two-storey house with its upper floor split into a hall, a bedroom and a bathroom.
func _house2() -> Dictionary:
	return {"floors": [_upper({"walls": [[7, 0, 7, 1], [7, 3, 7, 6], [7, 8, 7, 10], [7, 5, 12, 5]],
		"room_doors": [{"at": [7, 2], "axis": "v"}, {"at": [7, 7], "axis": "v"}]})]}


## Builds chunk `c` of `m` with the chunk builder: {node, world, solid, weighted, rects, stairs, upper}.
func _build(m, c: Vector2i = Vector2i.ZERO) -> Dictionary:
	var world = LARGE.StubWorld.new()
	var out := {"world": world, "solid": [], "weighted": [], "rects": [], "stairs": [], "upper": {}}
	out["node"] = load("res://scripts/chunk_builder.gd").new(world).build(c, m.plan(c), out["solid"], out["weighted"],
		out["rects"], out["stairs"], out["upper"])
	return out


func _free(built: Dictionary) -> void:
	built["node"].free()
	built["world"].free()


func _all(node: Node) -> Array:
	var out: Array = []
	for n in node.get_children():
		out.append(n)
		out.append_array(_all(n))
	return out


func _scripted(nodes: Array, script: String) -> Array:
	return nodes.filter(func(n): return n.get_script() == load("res://scripts/%s.gd" % script))


## The ground area of a box mesh.
func _area_of(m: MeshInstance3D) -> Rect2:
	var size: Vector3 = m.mesh.size
	return Rect2(m.position.x - size.x * 0.5, m.position.z - size.z * 0.5, size.x, size.z)


func _boxes(nodes: Array) -> Array:
	return nodes.filter(func(n): return n is MeshInstance3D and n.mesh is BoxMesh)


func _built_house() -> void:
	var built := _build(_map("built_house", _house2()))
	var chunk: Node3D = built["node"]
	var nodes := _all(chunk)
	var storeys := nodes.filter(func(n): return n.is_in_group("storeys"))
	check("one storey node", storeys.size() == 1 and storeys[0].get_meta("floor") == 1
		and storeys[0].get_meta("rect").is_equal_approx(Rect2(6, 10, 12, 10).grow(0.3)))
	if storeys.size() != 1:
		_free(built)
		return
	var upper := _all(storeys[0])
	var walls := _scripted(upper, "wall")
	check("upper walls are a storey up", not walls.is_empty()
		and walls.all(func(w): return is_equal_approx(w.position.y, 2.8 + 1.2)), str(walls.map(func(w): return w.position.y)))
	var ground_walls := _scripted(chunk.get_children(), "wall")
	check("ground walls stay outside the storey", not ground_walls.is_empty()
		and ground_walls.all(func(w): return is_equal_approx(w.position.y, 1.2)))
	var cts := _scripted(upper, "container")
	check("upper containers are under the storey", cts.map(func(n): return [n.id, n.position]) == [
		["c_160_120_1", Vector3(16, 2.8, 12)], ["c_160_180_1", Vector3(16, 2.8, 18)]], str(cts.map(func(n): return [n.id, n.position])))
	check("the ground container is not", _scripted(chunk.get_children(), "container").map(func(n): return n.id) == ["c_160_180_0"])
	check("chunk lists every container", chunk.get_meta("container_ids") == ["c_160_180_0", "c_160_120_1", "c_160_180_1"])
	var doors := _scripted(upper, "door")
	check("room doors are under the storey, turned", doors.map(func(d): return [d.id, d.position, snappedf(d.rotation.y, 0.01)]) == [
		["d_6_10_r1_13_12", Vector3(13, 2.8, 12), 1.57], ["d_6_10_r1_13_17", Vector3(13, 2.8, 17), 1.57]],
		str(doors.map(func(d): return [d.id, d.position, d.rotation.y])))

	var flight := Rect2(8, 12, 3, 5)
	var floors := _boxes(storeys[0].get_children())
	var slabs := floors.filter(func(m): return is_equal_approx(m.mesh.size.y, 0.4))
	var area := 0.0
	for m in slabs:
		area += _area_of(m).get_area()
	# The outer walls are 0.3 thick on the edge lines: the slab reaches their outer face.
	var bounds := _area_of(slabs[0])
	for m in slabs:
		bounds = bounds.merge(_area_of(m))
	check("slab reaches half a wall past the edges", bounds.is_equal_approx(Rect2(6, 10, 12, 10).grow(0.15)), str(bounds))
	check("slab is 0.4 thick with its top at 2.8", is_equal_approx(area, 12.3 * 10.3 - 15.0)
		and slabs.all(func(m): return is_equal_approx(m.position.y, 2.6)), str(area))
	check("no floor covers the flight", floors.all(func(m): return not _area_of(m).intersects(flight)))
	var steps := _boxes(chunk.get_children()).filter(func(m): return flight.encloses(_area_of(m)))
	var tops: Array = steps.map(func(m): return m.position.y + m.mesh.size.y * 0.5)
	check("steps outside the storey, climbing to within half a riser of 2.8", steps.size() == 10
		and is_equal_approx(tops.max(), 9.5 * 0.28) and tops.min() < 0.4, str(tops))
	# The walker's height is linear along the flight: each step top is that height at the step's middle.
	check("step tops follow the walk line", steps.all(func(m): return absf(m.position.y + m.mesh.size.y * 0.5
		- GEOM.height_at(built["stairs"], Vector3(m.position.x, m.position.y, m.position.z))) < 0.001), str(tops))
	var low: MeshInstance3D = steps.reduce(func(a, m): return m if m.position.y < a.position.y else a)
	check("the lowest step is at the bottom end", low.position.z > flight.get_center().y)

	var roofs := nodes.filter(func(n): return n.is_in_group("roofs"))
	check("roof above the top storey", roofs.size() == 1 and is_equal_approx(roofs[0].position.y, 2.8 + 2.4 + 0.1))
	var lights := nodes.filter(func(n): return n is OmniLight3D)
	check("a light per storey", lights.size() == 2 and lights.all(func(l): return l.is_in_group("bldg_lights"))
		and _all(storeys[0]).filter(func(n): return n is OmniLight3D).size() == 1
		and lights.map(func(l): return snappedf(l.position.y, 0.01)).max() == 4.8)

	check("chunk stairs", built["stairs"] == [{"rect": Rect2i(8, 12, 3, 5), "dir": "n", "floor": 0, "full": Rect2i(6, 10, 12, 10)}], str(built["stairs"]))
	var up: Dictionary = built["upper"].get(1, {})
	check("upper floor area", built["upper"].keys() == [1] and up["open"] == [Rect2i(6, 10, 12, 10)], str(built["upper"]))
	if not up.is_empty():
		check("upper blocked cells", Vector2i(13, 10) in up["solid"] and Vector2i(16, 12) in up["solid"]
			and Vector2i(16, 18) in up["solid"] and not Vector2i(13, 11) in up["solid"] and not Vector2i(13, 12) in up["solid"])
		check("upper door cells are weighted", _sorted(up["weighted"]) == _sorted(
			[Vector2i(13, 11), Vector2i(13, 12), Vector2i(13, 16), Vector2i(13, 17)]), str(up["weighted"]))
	check("the ground grid has nothing from upstairs", not Vector2i(16, 12) in built["solid"]
		and not Vector2i(13, 15) in built["solid"] and built["weighted"].size() == 2, str(built["weighted"]))
	check("indoor area once", built["rects"] == [Rect2(6, 10, 12, 10)])
	_free(built)

	# A ground room door is a ground door, and room doors start in their saved state.
	var m = _map("built_ground_door", {"walls": [[0, 8, 3, 8], [5, 8, 7, 8]], "room_doors": [{"at": [4, 8], "axis": "h"}],
		"floors": [], "stairs": []})
	var world = LARGE.StubWorld.new()
	world.door_state = {"d_6_10_r0_10_18": true}
	world.door_barricade = {"d_6_10_r0_10_18": 7}
	var weighted: Array = []
	var node: Node3D = load("res://scripts/chunk_builder.gd").new(world).build(Vector2i.ZERO, m.plan(Vector2i.ZERO), [],
		weighted, [], [], {})
	var inner := _scripted(node.get_children(), "door").filter(func(d): return d.id == "d_6_10_r0_10_18")
	check("ground room door with its saved state", inner.size() == 1 and inner[0].position == Vector3(10, 0, 18)
		and is_zero_approx(inner[0].rotation.y) and inner[0].open and inner[0].barricade == 7)
	check("ground room door cells are weighted", weighted.size() == 4 and Vector2i(9, 18) in weighted
		and Vector2i(10, 18) in weighted, str(weighted))
	node.free()
	world.free()


func _built_flat_and_tower() -> void:
	var built := _build(_map("built_flat", {"floors": [], "stairs": []}))
	var nodes := _all(built["node"])
	var roofs := nodes.filter(func(n): return n.is_in_group("roofs"))
	check("one storey: roof at 2.5, no storey node", roofs.size() == 1 and is_equal_approx(roofs[0].position.y, 2.5)
		and not nodes.any(func(n): return n.is_in_group("storeys")) and built["stairs"] == [] and built["upper"] == {})
	_free(built)

	built = _build(_map("built_tower", {"stairs": [{"at": [2, 2], "dir": "n", "floor": 0}, {"at": [5, 2], "dir": "n", "floor": 1}],
		"floors": [_upper(), _upper()]}))
	var storeys := _all(built["node"]).filter(func(n): return n.is_in_group("storeys"))
	check("two storey nodes", storeys.map(func(n): return n.get_meta("floor")) == [1, 2])
	if storeys.size() == 2:
		var second := Rect2(11, 12, 3, 5)  # the flight from floor 1 to 2
		var on_one := _boxes(storeys[0].get_children()).filter(func(m): return second.encloses(_area_of(m)) and m.position.y > 2.8 and m.mesh.size.y != 0.4)
		check("the second flight's steps are on floor 1", on_one.size() >= 8, str(on_one.size()))
		check("no floor 2 over the second flight", _boxes(storeys[1].get_children()).all(
			func(m): return not _area_of(m).intersects(second)))
		var roof: Array = _all(built["node"]).filter(func(n): return n.is_in_group("roofs"))
		check("three-storey roof", is_equal_approx(roof[0].position.y, 5.6 + 2.5))
		check("floor 2 area and containers", built["upper"].keys() == [1, 2] and Vector2i(16, 18) in built["upper"][2]["solid"])
	_free(built)


## A flight across a chunk border is in both pieces, but each piece draws only its own part of the steps.
func _built_across_chunks() -> void:
	var m = _large_map("built_across", {"stairs": [{"at": [5, 2], "dir": "n", "floor": 0}]})
	var flight := Rect2(-1, 12, 3, 5)
	var covered: Array = []
	var slabs: Array = []
	for c in m.data_chunks():
		var built := _build(m, c)
		var area := Rect2(Vector2(c * MapData.CHUNK), Vector2(MapData.CHUNK, MapData.CHUNK))
		var steps := _boxes(built["node"].get_children()).filter(func(n): return flight.encloses(_area_of(n)))
		check("steps stay in chunk " + str(c), not steps.is_empty()
			and steps.all(func(n): return area.encloses(_area_of(n))))
		for n in steps:
			covered.append(_area_of(n))
		check("flight listed in chunk " + str(c), built["stairs"].size() == 1)
		slabs.append_array(_boxes(_all(built["node"])).filter(func(n): return is_equal_approx(n.mesh.size.y, 0.4))
			.map(func(n): return _area_of(n)))
		_free(built)
	var slab_area := 0.0
	for i in slabs.size():
		slab_area += slabs[i].get_area()
		for j in range(i + 1, slabs.size()):
			slab_area -= slabs[i].intersection(slabs[j]).get_area()
	check("slab pieces overhang the outer walls only", is_equal_approx(slab_area, 12.3 * 10.3 - 15.0)
		and slabs.all(func(r): return Rect2(-6, 10, 12, 10).grow(0.151).encloses(r)), str(slabs))
	check("steps are not drawn twice", range(covered.size()).all(func(i): return range(i + 1, covered.size()).all(
		func(j): return covered[i].intersection(covered[j]).get_area() < 0.01)))
