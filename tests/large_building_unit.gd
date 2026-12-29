extends SceneTree
## Headless unit test: buildings with several entrances (walls, door nodes, checker, renderer) and large
## buildings that cross chunk borders (map.json "large", cut into per-chunk pieces).
## Run: godot --headless --path <project> --script res://tests/large_building_unit.gd

const MapData := preload("res://scripts/map_data.gd")
const MapChecker := preload("res://scripts/map_checker.gd")
const MapRenderer := preload("res://scripts/map_renderer.gd")
const GEOM := preload("res://scripts/building_geometry.gd")
const BASE := "user://large_maps"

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


## One 32 m chunk with a 20 x 10 hall at (6, 10): the door_x door in the south wall, one more on each other wall.
func _map(name: String, doors: Array = [{"side": "n", "at": 5}, {"side": "w", "at": 5}, {"side": "e", "at": 5}],
		containers: Array = [{"pos": [10.5, 5.5], "kind": "cupboard", "table": "living"}]) -> RefCounted:
	var tpls := {"hall": {"kind": "house", "size": [20, 10], "door_x": 10, "doors": doors, "partition": null,
		"rooms": [{"rect": [0, 0, 20, 10], "type": "living"}], "containers": containers}}
	var dir := "%s/%s" % [BASE, name]
	_write(dir + "/map.json", {"name": name, "format": 1, "chunk_min": [0, 0], "chunk_max": [0, 0], "spawn_points": [[2, 2]]})
	_write(dir + "/buildings.json", tpls)
	_write(dir + "/chunks/0_0.json", {"buildings": [{"template": "hall", "x": 6, "z": 10}]})
	return MapData.load_map(name, BASE)


func _has(list: Array, text: String) -> bool:
	for e in list:
		if str(e).contains(text):
			return true
	return false


func _process(_delta: float) -> bool:
	_several_entrances()
	_across_chunks()
	_borders_on_walls()
	_bad_large()
	print("large building unit done: %d failure(s)" % fails)
	quit(fails)
	return true


func _several_entrances() -> void:
	var m = _map("doors")
	var plan: Dictionary = m.plan(Vector2i.ZERO)
	var b: Dictionary = plan["buildings"][0]
	var doors: Array = b.get("doors", [])
	check("hall has 4 doors", doors.size() == 4, str(doors))
	if doors.size() != 4:
		return
	var pos := doors.map(func(d): return d["pos"])
	check("door positions", pos == [Vector2i(16, 20), Vector2i(11, 10), Vector2i(6, 15), Vector2i(26, 15)], str(pos))
	var ids := {}
	for d in doors:
		ids[d["id"]] = true
	check("door ids are different", ids.size() == 4, str(ids.keys()))
	check("first door keeps the door_id", doors[0]["id"] == b["door_id"] and doors[1]["id"] == b["door_id"] + "_1")

	var cells: Array = GEOM.wall_cells(b)
	for c in [Vector2i(10, 10), Vector2i(11, 10), Vector2i(6, 14), Vector2i(6, 15), Vector2i(26, 14), Vector2i(26, 15)]:
		check("door gap open at " + str(c), not c in cells)
	check("wall beside the north door", Vector2i(9, 10) in cells)
	check("wall beside the west door", Vector2i(6, 13) in cells)
	var out := doors.map(func(d): return GEOM.door_outside(d))
	check("cells outside the doors", out == [Vector2i(16, 21), Vector2i(11, 9), Vector2i(5, 15), Vector2i(27, 15)], str(out))
	var inside := doors.map(func(d): return GEOM.door_inside(d))
	check("cells inside the doors", inside == [Vector2i(16, 19), Vector2i(11, 11), Vector2i(7, 15), Vector2i(25, 15)], str(inside))

	var p: Array = MapChecker.check(m)
	check("hall passes the checker", p.is_empty(), str(p))
	p = MapChecker.check(_map("blocked", [{"side": "n", "at": 5}], [{"pos": [5.5, 1.5], "kind": "cupboard", "table": "living"}]))
	check("blocked north door found", _has(p, "door"), str(p))
	for bad in [{"side": "x", "at": 5}, {"side": "n", "at": 0}, {"side": "w", "at": 9}]:
		var e: Array = _map("bad", [bad]).errors
		check("bad door %s rejected" % str(bad), _has(e, "door"), str(e))

	var img: Image = MapRenderer.render(m, Rect2i(0, 0, 32, 32), 1)
	for c in [Vector2i(15, 20), Vector2i(10, 10), Vector2i(6, 14), Vector2i(6, 15), Vector2i(26, 14), Vector2i(26, 15)]:
		var px := img.get_pixel(c.x, c.y)
		check("door drawn at " + str(c), absf(px.r - MapRenderer.DOOR.r) < 0.01 and absf(px.g - MapRenderer.DOOR.g) < 0.01, str(px))

	var world: Node = load("res://scripts/world.gd").new()
	var builder = load("res://scripts/chunk_builder.gd").new(world)
	var solid: Array = []
	var weighted: Array = []
	var chunk: Node3D = builder.build(Vector2i.ZERO, plan, solid, weighted, [])
	var door_nodes: Array = chunk.get_children().filter(func(n): return n.get_script() == world.DOOR_SCRIPT)
	var turns := door_nodes.map(func(n): return snappedf(n.rotation.y, 0.01))
	check("one door node per door", door_nodes.map(func(n): return n.id) == doors.map(func(d): return d["id"]))
	check("west and east doors are turned", turns == [0.0, 0.0, 1.57, 1.57], str(turns))
	check("door cells are weighted", weighted.size() == 8 and Vector2i(6, 14) in weighted and Vector2i(26, 15) in weighted, str(weighted))
	chunk.free()
	world.free()


## A 4 x 4 chunk map (-64..64) with one large 72 x 40 mall. Its south door_x door is 32 m in, so at x = -32 the
## door straddles the x = 0 chunk border.
func _large_map(name: String, large: Variant = [{"template": "mall", "x": -32, "z": -16}], chunks: Dictionary = {},
		extra: Dictionary = {}) -> RefCounted:
	var mall := {"kind": "market", "size": [72, 40], "door_x": 32, "doors": [{"side": "n", "at": 36}, {"side": "w", "at": 20}],
		"partition": null, "rooms": [{"rect": [0, 0, 72, 40], "type": "living"}], "containers": [
			{"pos": [2, 2], "kind": "cupboard", "table": "living"}, {"pos": [70, 38], "kind": "cupboard", "table": "living"}]}
	mall.merge(extra, true)
	var hut := {"kind": "house", "size": [6, 6], "door_x": 3, "partition": null,
		"rooms": [{"rect": [0, 0, 6, 6], "type": "living"}], "containers": [{"pos": [1.5, 1.5], "kind": "cupboard", "table": "living"}]}
	var dir := "%s/%s" % [BASE, name]
	_write(dir + "/map.json", {"name": name, "format": 1, "chunk_min": [-2, -2], "chunk_max": [1, 1],
		"spawn_points": [[-50, -50]], "large": large})
	_write(dir + "/buildings.json", {"mall": mall, "hut": hut})
	var all := {"0_1": {"roads": [[0, 40, 20, 6]]}}
	all.merge(chunks, true)
	for key in all:
		_write("%s/chunks/%s.json" % [dir, key], all[key])
	return MapData.load_map(name, BASE)


## Every large-building piece of the map, as [chunk, piece].
func _pieces(m) -> Array:
	var out: Array = []
	for c in m.data_chunks():
		for b in m.plan(c)["buildings"]:
			if b.get("large", false):
				out.append([c, b])
	return out


func _sorted(a: Array) -> Array:
	var out := a.duplicate()
	out.sort()
	return out


## The pieces' walls are exactly the whole building's walls: nothing missing, nothing drawn twice, and every
## cell is in the chunk of the piece that blocks it.
func _check_walls(label: String, m) -> void:
	var cells: Array = []
	var home := true
	for p in _pieces(m):
		for cell in GEOM.wall_cells(p[1]):
			cells.append(cell)
			home = home and MapData.chunk_of(Vector3(cell.x, 0, cell.y)) == p[0]
	var whole: Array = GEOM.wall_cells(m.large_buildings()[0])
	check(label + ": pieces have the whole building's walls", _sorted(cells) == _sorted(whole),
		"%d piece cells, %d whole" % [cells.size(), whole.size()])
	check(label + ": every wall cell is in its own chunk", home)


func _across_chunks() -> void:
	var m = _large_map("mall")
	check("large map loads", m.ok(), str(m.errors))
	var whole: Array = m.large_buildings()
	check("one large building, unclipped", whole.size() == 1 and whole[0]["rect"] == Rect2i(-32, -16, 72, 40)
		and whole[0]["full"] == whole[0]["rect"], str(whole))
	if whole.size() != 1:
		return
	_check_walls("mall", m)

	var pieces := _pieces(m)
	var area := 0
	var clipped := true
	var doors := {}
	for p in pieces:
		var r: Rect2i = p[1]["rect"]
		area += r.get_area()
		var chunk_rect := Rect2i(p[0] * MapData.CHUNK, Vector2i(MapData.CHUNK, MapData.CHUNK))
		clipped = clipped and (not r.has_area() or chunk_rect.encloses(r))
		for room in p[1]["rooms"]:
			clipped = clipped and chunk_rect.encloses(room["rect"])
		check("piece keeps id and full rect " + str(p[0]), p[1]["id"] == "b_L0" and p[1]["full"] == whole[0]["rect"])
		for d in p[1]["doors"]:
			doors[d["id"]] = doors.get(d["id"], []) + [p[0]]
	check("piece rects cover 72 x 40", area == 72 * 40, str(area))
	check("piece rects and rooms stay in their chunk", clipped)
	check("each door is in exactly one piece", _sorted(doors.keys()) == ["d_L0", "d_L0_1", "d_L0_2"]
		and doors.values().all(func(v): return v.size() == 1), str(doors))

	var cells: Array = []
	for p in pieces:
		cells.append_array(GEOM.wall_cells(p[1]))
	for c in [Vector2i(3, -16), Vector2i(4, -16), Vector2i(-1, 24), Vector2i(0, 24), Vector2i(-32, 3), Vector2i(-32, 4)]:
		check("no wall across the door gap at " + str(c), not c in cells)
	check("west wall on x = -32 is there once", cells.count(Vector2i(-32, -10)) == 1)

	var found := {}
	for c in m.data_chunks():
		for ct in m.plan(c)["containers"]:
			found[ct["id"]] = found.get(ct["id"], 0) + 1
			check("container in its own chunk " + str(ct["id"]), MapData.chunk_of(Vector3(ct["pos"].x, 0, ct["pos"].y)) == c)
	check("each container appears once", found == {"c_L0_0": 1, "c_L0_1": 1}, str(found))
	var scanned: Array = m.scan_world()["containers"].map(func(ct): return ct["id"])
	check("scan_world returns both containers", _sorted(scanned) == ["c_L0_0", "c_L0_1"], str(scanned))

	var c0 := Vector2i(0, 0)
	var before: Dictionary = m.plan(c0).duplicate(true)
	m.drop_plan(c0)
	check("plan is the same after drop_plan", m.plan(c0) == before)

	var p: Array = MapChecker.check(m)
	check("mall passes the checker", p.is_empty(), str(p))
	var img: Image = MapRenderer.render(m, Rect2i(-64, -64, 128, 128), 1)
	var px := img.get_pixel(-32 + 64, -10 + 64)
	var line := MapRenderer.WALL.blend(MapRenderer.GRID)  # x = -32 is also a chunk border line
	check("west wall is drawn", absf(px.r - line.r) < 0.01 and absf(px.g - line.g) < 0.01, str(px))


func _borders_on_walls() -> void:
	# East wall on x = 32 and south wall on z = 32: chunks that hold only a wall line, no floor.
	var m = _large_map("lines", [{"template": "mall", "x": -40, "z": -8}])
	_check_walls("walls on multiples of 32", m)
	var line_only := _pieces(m).filter(func(p): return p[0] == Vector2i(1, -1))
	check("a chunk with only the east wall has a piece", line_only.size() == 1 and not line_only[0][1]["rect"].has_area()
		and not GEOM.wall_cells(line_only[0][1]).is_empty(), str(line_only))
	var seg: Array = [[Vector2i(-40, 32), Vector2i(8, 32)]]
	check("clip: wall on z = 32 is in row 1", GEOM.clip_segments(seg, Vector2i(-1, 0), 32).is_empty()
		and GEOM.clip_segments(seg, Vector2i(-1, 1), 32) == [[Vector2i(-32, 32), Vector2i(0, 32)]])

	# A pump stands in front of the building, in a chunk the building itself does not reach.
	m = _large_map("pump", [{"template": "mall", "x": -32, "z": -12}], {}, {"pumps": [[10, 52]]})
	var pumps: Array = m.plan(Vector2i(-1, 1))["containers"].filter(func(ct): return ct["kind"] == "pump")
	check("pump beyond the building is in its chunk", pumps.size() == 1 and pumps[0]["id"] == "c_L0_2", str(pumps))


func _bad_large() -> void:
	var m = _large_map("unknown", [{"template": "nope", "x": 0, "z": 0}])
	var p: Array = MapChecker.check(m)
	check("unknown template reported", _has(p, "unknown template"), str(p))
	for bad in [["edge", 0], ["on_edge", -8]]:  # past the east edge, and with the east wall on it
		p = MapChecker.check(_large_map(bad[0], [{"template": "mall", "x": bad[1], "z": -16}]))
		check("hall at x = %d sticks out" % bad[1], _has(p, "sticks out"), str(p))
	p = MapChecker.check(_large_map("overlap", [{"template": "mall", "x": -32, "z": -16}],
		{"0_0": {"buildings": [{"template": "hut", "x": 8, "z": 8}]}}))
	check("hut inside the hall overlaps", _has(p, "overlap"), str(p))
	for bad in [["mall"], [{"template": "mall"}], [{"template": "mall", "x": [], "z": 0}], {"template": "mall"}]:
		m = _large_map("garbage", bad)
		check("bad large %s rejected" % str(bad), _has(m.errors, "large"), str(m.errors))

	# Ordinary buildings keep their ids.
	var city = MapData.load_map("city")
	var houses: Array = city.plan(Vector2i(-6, -6))["buildings"]
	check("city door ids unchanged", not houses.is_empty() and houses.all(func(b):
		return b["door_id"].begins_with("d_-6_-6_") and b["full"] == b["rect"] and not b.has("large")), str(houses.size()))
