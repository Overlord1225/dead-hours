extends SceneTree
## Headless unit test of map walls and tilled soil: loading, too_close, the chunk builder, the checker, the renderer.
## Run: godot --headless --path <project> --script res://tests/walls_unit.gd

const MapData := preload("res://scripts/map_data.gd")
const MapChecker := preload("res://scripts/map_checker.gd")
const MapRenderer := preload("res://scripts/map_renderer.gd")
const GEOM := preload("res://scripts/building_geometry.gd")
const BASE := "user://wall_maps"

var fails := 0
var _ran := false
var _frames := 0


## Just what chunk_builder.gd needs from world.gd (as in large_building_unit.gd).
class StubWorld:
	extends Node
	var WALL_SCRIPT: GDScript = load("res://scripts/wall.gd")
	var DOOR_SCRIPT: GDScript = load("res://scripts/door.gd")
	var CONTAINER_SCRIPT: GDScript = load("res://scripts/container.gd")
	const WALL_T := 0.3
	const WALL_H := 2.4
	const ROOM_COLORS := {}
	var door_state := {}
	var door_barricade := {}
	var container_meta := {}
	var map: RefCounted = load("res://scripts/map_data.gd").new()

	## An empty map far larger than what the tests build, so no chunk of theirs is on its edge.
	func _init() -> void:
		map.chunk_min = Vector2i(-100, -100)
		map.chunk_max = Vector2i(100, 100)

	func _mat(_color: Color) -> StandardMaterial3D:
		return null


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


## A 2 x 2 chunk map (0..64) with a 6 x 6 hut at (40, 40) and `chunks` ("<x>_<z>" -> chunk dict) on top of it.
func _map(name: String, chunks: Dictionary) -> RefCounted:
	var hut := {"kind": "house", "size": [6, 6], "door_x": 3, "partition": null,
		"rooms": [{"rect": [0, 0, 6, 6], "type": "living"}], "containers": [{"pos": [1.5, 1.5], "kind": "cupboard", "table": "living"}]}
	var dir := "%s/%s" % [BASE, name]
	_write(dir + "/map.json", {"name": name, "format": 1, "chunk_min": [0, 0], "chunk_max": [1, 1], "spawn_points": [[2, 2]]})
	_write(dir + "/buildings.json", {"hut": hut})
	for key in ["0_0", "1_0", "0_1", "1_1"]:
		DirAccess.remove_absolute("%s/chunks/%s.json" % [dir, key])
	var all := {"1_1": {"buildings": [{"template": "hut", "x": 40, "z": 40}]}}
	for key in chunks:
		all[key] = all.get(key, {}).merged(chunks[key], true)
	for key in all:
		_write("%s/chunks/%s.json" % [dir, key], all[key])
	return MapData.load_map(name, BASE)


func _has(list: Array, text: String) -> bool:
	for e in list:
		if str(e).contains(text):
			return true
	return false


func _seg(a: Array) -> Array:
	return [Vector2i(a[0], a[1]), Vector2i(a[2], a[3])]


func _process(_delta: float) -> bool:
	if not _ran:
		_ran = true
		_loading()
		_too_close()
		_built()
		_posts()
		_checked()
		_drawn()
		_rug()
		_dim()
		_cuts()
		# The looping ambience of the Sfx autoload leaks at exit unless the audio thread gets time to drop it.
		for p in root.get_node("Sfx").get_children():
			p.stop()
		return false
	_frames += 1
	if _frames < 10:
		OS.delay_msec(10)
		return false
	print("walls unit done: %d failure(s)" % fails)
	quit(fails)
	return true


class Wall extends Node3D:
	var cut := false
	func set_cut(on: bool) -> void: cut = on


class Plan:
	func chunk_of(_pos) -> Vector2i: return Vector2i.ZERO
	func plan(_chunk) -> Dictionary:
		return {"buildings": [{"rooms": [{"rect": Rect2(0, 0, 6, 6)}, {"rect": Rect2(6, 0, 6, 6)}], "upper": []}]}


## Only what hides the player's room, or the player, is cut down.
func _cuts() -> void:
	var w = load("res://scripts/world.gd").new()
	w.map = Plan.new()
	w._toward = Vector2.ONE
	var house := Rect2(0, 0, 12, 6)
	var chunk := Node3D.new()
	var walls := {"mine": Rect2(0, 5.85, 6, 0.3), "theirs": Rect2(8, 5.85, 4, 0.3), "near": Rect2(4, 8, 4, 0.3), "far": Rect2(20, 20, 4, 0.3)}
	var view: Array = []
	var nodes := {}
	for k in walls:
		nodes[k] = Wall.new()
		chunk.add_child(nodes[k])
		view.append({"node": nodes[k], "rect": walls[k], "full": house if k in ["mine", "theirs"] else Rect2(walls[k]), "floor": 0})
	chunk.set_meta("view", view)
	w._chunks[Vector2i.ZERO] = chunk
	w._building = house
	w._cut_walls(Vector2(2, 2), 0, {house: true, walls["near"]: true, walls["far"]: true})
	check("the front wall of your room is cut", nodes["mine"].cut)
	check("the front wall of another room stays", not nodes["theirs"].cut)
	check("a building far off your view stays", not nodes["far"].cut)
	check("what blocks the view of you is cut", w._blocks(Rect2(3, 3, 2, 2), 2.4, Vector2(2, 2), false))
	check("what does not block it is not", not w._blocks(Rect2(14, 2, 4, 4), 2.4, Vector2(2, 2), false))
	chunk.free()
	w.free()


## Rooms the player is not in are extremely dim, and nobody in them or out of sight is drawn.
func _dim() -> void:
	var view = load("res://scripts/indoor_view.gd").new()
	check("unseen rooms are extremely dim", is_equal_approx(view.DIM_ALPHA, 0.96), str(view.DIM_ALPHA))
	# The player stands in the west room of a two room building, with no sight line out of it.
	view._building = Rect2(0, 0, 12, 6)
	view._lit.append(Rect2(0, 0, 6, 6))
	view._dark.append(Rect2(6, 0, 6, 6))
	view._eye = Vector2(3, 3)
	view._bins.resize(view.SIGHT_BINS)
	check("the dark is lighter near the player", is_equal_approx(view.DIM_NEAR_ALPHA, 0.75) and view.DIM_FAR == 10.0)
	var code: String = view.SHADER.code
	check("the shader fades the dark by distance", code.contains("uniform float near_share") and code.contains("smoothstep(DIM_FROM, dim_far"))
	check("someone in the player's room is seen", view.sees(Vector3(2, 0, 2)))
	check("someone in a dark room is not seen", not view.sees(Vector3(9, 0, 3)))
	check("someone in another building out of sight is not seen", not view.sees(Vector3(30, 0, 3)))
	view.free()


## Two surfaces at one height flicker: a rug lies over the floor, whose top is 0.02 m up.
func _rug() -> void:
	var low := 1.0
	for p in load("res://scripts/container.gd")._parts("rug", 0):
		low = minf(low, p[5])
	check("a rug is not level with the floor under it", low >= 0.025, str(low))


func _loading() -> void:
	var m = _map("load", {"0_1": {"walls": [[0, 32, 8, 32]], "soil": [[2, 34, 6, 4]]}})
	var errs: Array = m.validate_all()
	check("map with a wall loads", errs.is_empty(), str(errs))
	var found: Array = []
	for c in m.data_chunks():
		for w in m.plan(c).get("walls", []):
			found.append([c, w])
	check("wall on z = 32 appears once, in chunk (0, 1)", found == [[Vector2i(0, 1), _seg([0, 32, 8, 32])]], str(found))
	check("soil is in the plan", m.plan(Vector2i(0, 1)).get("soil") == [Rect2i(2, 34, 6, 4)])
	var empty: Dictionary = m.plan(Vector2i(0, 0))
	check("walls and soil are always present", empty.get("walls") == [] and empty.get("soil") == [], str(empty))

	for bad in [["diagonal", [0, 0, 4, 4]], ["backwards", [8, 4, 0, 4]], ["upside down", [4, 8, 4, 0]],
			["over x = 32", [28, 4, 36, 4]], ["wrong chunk", [0, 32, 8, 32]], ["no length", [4, 4, 4, 4]],
			["not whole", [0, 4.5, 8, 4.5]], ["short", [0, 4, 8]]]:
		m = _map("bad", {"0_0": {"walls": [bad[1]]}})
		errs = m.validate_all()
		check("%s wall is a load error" % bad[0], _has(errs, "wall"), str(errs))
		check("%s wall is left out" % bad[0], m.plan(Vector2i(0, 0)).get("walls") == [])
	for bad in [[0, 0, 4], [0, 0, 0, 4], [0, 0, 4.5, 4]]:
		m = _map("bad", {"0_0": {"soil": [bad]}})
		errs = m.validate_all()
		check("soil %s is a load error" % str(bad), _has(errs, "soil"), str(errs))


func _too_close() -> void:
	for c in [["z 10 and 11 overlapping", [0, 10, 8, 10], [4, 11, 12, 11], true],
			["1 m opening on one line", [0, 10, 4, 10], [5, 10, 9, 10], true],
			["z 10 and 12", [0, 10, 8, 10], [0, 12, 8, 12], false],
			["vertical, 1 m apart", [10, 0, 10, 8], [11, 4, 11, 12], true],
			["1 m apart, end to end", [0, 10, 4, 10], [4, 11, 8, 11], false],
			["touching on one line", [0, 10, 4, 10], [4, 10, 8, 10], false],
			["2 m opening", [0, 10, 4, 10], [6, 10, 9, 10], false],
			["crossing", [0, 10, 8, 10], [4, 11, 4, 20], false]]:
		check("too_close " + c[0], GEOM.too_close(_seg(c[1]), _seg(c[2])) == c[3]
			and GEOM.too_close(_seg(c[2]), _seg(c[1])) == c[3])


func _built() -> void:
	var m = _map("built", {"0_0": {"walls": [[4, 8, 10, 8], [20, 4, 20, 9]], "soil": [[2, 20, 5, 3]]}})
	var world := StubWorld.new()
	var builder = load("res://scripts/chunk_builder.gd").new(world)
	var solid: Array = []
	var chunk: Node3D = builder.build(Vector2i.ZERO, m.plan(Vector2i.ZERO), solid, [], [], [], {})
	var want: Array = []
	for x in range(4, 10):
		want.append(Vector2i(x, 8))
	for z in range(4, 9):
		want.append(Vector2i(20, z))
	# Rubbish and wrecks block their cells too, after the walls.
	var rubbish: StaticBody3D = chunk.get_node_or_null("PropBody")
	check("wall cells are solid", solid.slice(0, want.size()) == want, str(solid))
	check("soil blocks no cell", solid.all(func(c): return not Rect2i(2, 20, 5, 3).has_point(c)), str(solid))
	check("rubbish is solid: it has a body and blocks cells", rubbish != null and solid.size() > want.size()
		and rubbish.get_children().all(func(n): return Vector2i(Vector2(n.position.x, n.position.z).floor()) in solid))
	# Free walls and soil are merged: one mesh, and one body with a box shape per wall.
	var body: StaticBody3D = chunk.get_node_or_null("WallBody")
	var boxes: Array = [] if body == null else body.get_children().map(func(n): return [n.position, n.shape.size])
	check("one collision box per fence, 1.2 m high", boxes.size() == 2
		and boxes[0][0].is_equal_approx(Vector3(7, 0.6, 8)) and boxes[0][1].is_equal_approx(Vector3(6.3, 1.2, 0.3))
		and boxes[1][0].is_equal_approx(Vector3(20, 0.6, 6.5)) and boxes[1][1].is_equal_approx(Vector3(0.3, 1.2, 5.3)), str(boxes))
	var drawn: AABB = chunk.get_node("Walls").mesh.get_aabb()
	check("the fences are one mesh over both", drawn.position.is_equal_approx(Vector3(3.87, 0, 3.87))
		and drawn.end.is_equal_approx(Vector3(20.13, 1.2, 9.13)), str(drawn))
	check("a map without posts draws none", chunk.get_node_or_null("Posts") == null)
	chunk.free()
	world.free()


func _posts() -> void:
	var m = _map("posts", {"0_0": {"posts": [[4, 8], [6, 8]]}, "1_0": {"posts": [[32, 8]]}})
	var errs: Array = m.validate_all()
	check("map with posts loads", errs.is_empty(), str(errs))
	check("a post on a chunk border is in the chunk after it", m.plan(Vector2i(1, 0))["posts"] == [Vector2i(32, 8)])
	var world := StubWorld.new()
	var chunk: Node3D = load("res://scripts/chunk_builder.gd").new(world).build(Vector2i.ZERO, m.plan(Vector2i.ZERO), [], [],
		[], [], {})
	var drawn: AABB = chunk.get_node("Posts").mesh.get_aabb()
	check("posts are drawn", drawn.position.is_equal_approx(Vector3(3.8, 0, 7.8))
		and drawn.end.is_equal_approx(Vector3(6.2, 1.6, 8.2)), str(drawn))
	check("posts have no collision", chunk.find_children("*", "StaticBody3D", true, false).all(
		func(n): return n.name == "PropBody" and n.get_children().all(func(s):
			return not Rect2(3.8, 7.8, 2.4, 0.4).has_point(Vector2(s.position.x, s.position.z)))))
	chunk.free()
	world.free()
	for bad in [["another chunk", [32, 8]], ["not whole", [4.5, 8]], ["short", [4]]]:
		m = _map("bad", {"0_0": {"posts": [bad[1]]}})
		errs = m.validate_all()
		check("a post in %s is a load error" % bad[0], _has(errs, "post"), str(errs))
		check("a post in %s is left out" % bad[0], m.plan(Vector2i.ZERO)["posts"] == [])


## A square ring of walls, 12 m each side, round a hut and its container, with `gap` m left out of the south side.
func _ring(gap: int) -> Dictionary:
	var south: Array = [[4, 16, 16, 16]] if gap == 0 else [[4, 16, 6, 16], [6 + gap, 16, 16, 16]]
	return {"walls": [[4, 4, 16, 4], [4, 4, 4, 16], [16, 4, 16, 16]] + south,
		"buildings": [{"template": "hut", "x": 7, "z": 7}]}


## The checker's report on the hut map with `chunks` added: exactly the words expected.
func _reports(label: String, word: String, chunks: Dictionary) -> void:
	var p: Array = MapChecker.check(_map("checked", chunks))
	check("checker: " + label, not p.is_empty() and _has(p, word), str(p))


func _clean(label: String, chunks: Dictionary) -> void:
	var p: Array = MapChecker.check(_map("checked", chunks))
	check("checker passes " + label, p.is_empty(), str(p))


## Exactly one narrow report: each pair of walls is told once.
func _narrow_once(label: String, chunks: Dictionary) -> void:
	var p: Array = MapChecker.check(_map("checked", chunks))
	check("checker: " + label, p.size() == 1 and _has(p, "narrow"), str(p))


func _checked() -> void:
	# The hut is at (40, 40), 6 x 6, in chunk (1, 1).
	_clean("the hut map", {})
	_clean("a front yard with a gate", {"1_1": _yard()})
	_reports("wall on a road", "road", {"0_0": {"roads": [[0, 8, 20, 6]], "walls": [[4, 11, 10, 11]]}})
	_reports("wall across a road", "road", {"0_0": {"roads": [[0, 8, 20, 6]], "walls": [[4, 4, 4, 20]]}})
	_clean("walls along both edges of a road",
		{"0_0": {"roads": [[0, 8, 20, 6]], "walls": [[4, 8, 10, 8], [4, 14, 10, 14]]}})
	_reports("wall in water", "water", {"0_0": {"water": [[20, 8, 8, 8]], "walls": [[22, 12, 26, 12]]}})
	_reports("wall through a building", "building", {"1_1": {"walls": [[36, 43, 50, 43]]}})
	_clean("a wall ending at a building", {"1_1": {"walls": [[34, 43, 40, 43], [46, 43, 52, 43]]}})
	_clean("a wall along a building's side", {"1_1": {"walls": [[40, 40, 46, 40]]}})
	for c in [["north", [40, 39, 46, 39]], ["south", [40, 47, 46, 47]], ["west", [39, 40, 39, 46]],
			["east", [47, 40, 47, 46]]]:
		_reports("wall 1 m %s of a building" % c[0], "narrow", {"1_1": {"walls": [c[1]]}})
	_reports("wall 1 m short of a building wall", "narrow", {"1_1": {"walls": [[34, 40, 39, 40]]}})
	# The building's north wall ends at x = 46; the wall goes on in two pieces that leave no opening.
	_clean("a wall carried on from a building wall", {"1_1": {"walls": [[46, 40, 47, 40], [47, 40, 52, 40]]}})
	_narrow_once("walls 1 m apart", {"0_0": {"walls": [[4, 8, 12, 8], [6, 9, 14, 9]]}})
	_narrow_once("vertical walls 1 m apart", {"0_0": {"walls": [[8, 4, 8, 12], [9, 6, 9, 14]]}})
	_narrow_once("a 1 m opening on one line", {"0_0": {"walls": [[4, 8, 8, 8], [9, 8, 14, 8]]}})
	_narrow_once("walls 1 m apart over a chunk border", {"0_0": {"walls": [[4, 31, 12, 31]]}, "0_1": {"walls": [[4, 32, 12, 32]]}})
	_narrow_once("a 1 m opening at a chunk border", {"0_0": {"walls": [[26, 8, 31, 8]]}, "1_0": {"walls": [[32, 8, 38, 8]]}})
	_narrow_once("a wall split at a chunk border, 1 m from another",
		{"0_0": {"walls": [[26, 8, 32, 8], [26, 9, 32, 9]]}, "1_0": {"walls": [[32, 8, 38, 8], [32, 9, 38, 9]]}})
	_clean("a wall carried over a chunk border", {"0_0": {"walls": [[26, 8, 32, 8]]}, "1_0": {"walls": [[32, 8, 38, 8]]}})
	_clean("1 m stair steps", {"0_0": {"walls": [[4, 8, 5, 8], [5, 8, 5, 9], [5, 9, 6, 9], [6, 9, 6, 10], [6, 10, 11, 10]]}})
	_clean("walls touching at a corner", {"0_0": {"walls": [[4, 8, 8, 8], [8, 9, 12, 9]]}})
	_reports("closed ring round a container", "cannot be reached", {"0_0": _ring(0)})
	_clean("a ring with an 8 m gap", {"0_0": _ring(8)})
	_reports("soil on a road", "soil", {"0_0": {"roads": [[0, 8, 20, 6]], "soil": [[4, 10, 6, 8]]}})
	_clean("soil beside a road", {"0_0": {"roads": [[0, 8, 20, 6]], "soil": [[4, 14, 6, 8], [4, 2, 6, 6]]}})
	_reports("soil past the edge", "soil", {"0_0": {"soil": [[-4, 10, 8, 8]]}})


## A yard as tools/osm_convert.py builds it: the fences carry on the hut's side walls and the gate faces its door.
func _yard() -> Dictionary:
	return {"walls": [[40, 46, 40, 50], [46, 46, 46, 50], [40, 50, 42, 50], [44, 50, 46, 50]],
		"posts": [[42, 50], [44, 50]]}


func _drawn() -> void:
	var m = _map("drawn", {"0_0": {"walls": [[4, 8, 10, 8]], "soil": [[12, 12, 4, 4]]}})
	var img: Image = MapRenderer.render(m, Rect2i(0, 0, 32, 32), 1)
	var wall := img.get_pixel(6, 8)
	check("wall is drawn", absf(wall.r - MapRenderer.WALL.r) < 0.01 and absf(wall.g - MapRenderer.WALL.g) < 0.01, str(wall))
	var soil := img.get_pixel(13, 13)
	check("soil is drawn", soil.r > soil.g and soil.g > soil.b, str(soil))
