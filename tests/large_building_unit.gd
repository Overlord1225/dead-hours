extends SceneTree
## Headless unit test: buildings with several entrances (walls, door nodes, checker, renderer).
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
