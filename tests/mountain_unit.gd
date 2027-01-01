extends SceneTree
## Headless unit test: the mountain map data (terraces, bridges, paddies, forest) and the ground under a wheel.
## Run: godot --headless --path <project> --script res://tests/mountain_unit.gd

var fails := 0


func check(name: String, cond: bool, detail: String = "") -> void:
	if cond:
		print("PASS  ", name)
	else:
		fails += 1
		print("FAIL  ", name, "  ", detail)


func _process(_delta: float) -> bool:
	var MapData: Script = load("res://scripts/map_data.gd")
	var m = MapData.load_map("banaue_test")
	check("the test area loads", m.ok(), str(m.errors))
	check("every chunk is valid", m.validate_all().is_empty(), str(m.errors))
	check("it has the mountain theme", m.theme == "mountain")
	var walls: Array = []
	var steps: Array = []
	var bridges: Array = []
	var cells := {}
	for c in m.data_chunks():
		var p: Dictionary = m.plan(c)
		walls.append_array(p["terraces"])
		steps.append_array(p["steps"])
		bridges.append_array(p["bridges"])
		for cell in MapData.terrace_cells(p["terraces"], p["steps"]):
			cells[cell] = true
	check("it has walls, steps and three kinds of bridge", walls.size() > 100 and steps.size() > 20
		and bridges.map(func(b): return b["kind"]).has("hanging") and bridges.size() == 3)
	var shut: Array = steps.filter(func(s): return cells.has(Vector2i(s[0].floor())))
	check("no step is closed to path finding", shut.is_empty(), str(shut.size()))
	var t: Array = walls[0]
	check("a wall blocks the cell of its middle", cells.has(Vector2i(((t[0] + t[1]) * 0.5).floor())))
	check("a wall too long, or listed in the wrong chunk, is refused", not MapData._is_terrace([0, 0, 20, 0], Vector2i.ZERO)
		and not MapData._is_terrace([40, 0, 43, 0], Vector2i.ZERO) and MapData._is_terrace([4, 0, 7, 1.5], Vector2i.ZERO))
	check("a bridge of an unknown kind is refused",
		not MapData._is_bridge({"a": [0, 0], "b": [8, 0], "w": 3, "kind": "rope"}, Vector2i.ZERO))

	var world: Node = load("res://scripts/world.gd").new()
	world.map = m
	var at := func(x: float, z: float) -> String: return world.ground_at(Vector3(x, 0, z))
	check("road", at.call(-31, 56) == "road", at.call(-31, 56))
	check("trail, also on the hanging footbridge", at.call(-40, 20) == "trail" and at.call(22, -40) == "trail",
		at.call(-40, 20) + " " + at.call(22, -40))
	check("jeep track", at.call(-7.5, 40) == "track", at.call(-7.5, 40))
	check("deep forest and woodlot floor", at.call(90, -80) == "forest" and at.call(90, 80) == "woodlot",
		at.call(90, -80) + " " + at.call(90, 80))
	check("grass", at.call(-70, 40) == "grass", at.call(-70, 40))
	var wet := 0
	for c in m.data_chunks():
		for p in m.plan(c)["paddy"]:
			if p[1] < 3 and at.call(p[0].position.x + 0.5, p[0].position.y + 0.5) == "paddy":
				wet += 1
	check("wet paddies", wet > 50, str(wet))
	world.free()
	print("mountain unit done: ", fails, " failure(s)")
	quit(fails)
	return true
