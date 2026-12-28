extends SceneTree
## Headless unit test: map loading and validation.
## Run: godot --headless --path <project> --script res://tests/map_unit.gd

const MapData := preload("res://scripts/map_data.gd")
const FIXTURES := "res://tests/fixtures/maps"

var fails := 0


func check(name: String, cond: bool, detail: String = "") -> void:
	if cond:
		print("PASS  ", name)
	else:
		fails += 1
		print("FAIL  ", name, "  ", detail)


func _has(m, text: String) -> bool:
	for e in m.errors:
		if str(e).contains(text):
			return true
	return false


func _process(_delta: float) -> bool:
	var m = MapData.load_map("town")
	check("town loads without errors", m.ok(), str(m.errors))
	check("every town chunk file is valid", m.validate_all().is_empty(), str(m.errors))
	check("town bounds", m.chunk_min == Vector2i(-3, -3) and m.chunk_max == Vector2i(2, 2) and m.chunk_count() == 36)
	check("town has spawn points", m.spawn_points.size() == 3)
	check("town has data hash", m.data_hash.length() == 64)
	check("hash is stable", MapData.load_map("town").data_hash == m.data_hash)
	check("chunk_of floors negatives", MapData.chunk_of(Vector3(-0.5, 0, 31.9)) == Vector2i(-1, 0))
	check("in_bounds", m.in_bounds(Vector2i(2, 2)) and not m.in_bounds(Vector2i(3, 0)) and not m.in_bounds(Vector2i(0, -4)))

	var buildings := 0
	var containers := 0
	var door_ids := {}
	var container_ids := {}
	var vehicles := 0
	var inside := true
	for cx in range(m.chunk_min.x, m.chunk_max.x + 1):
		for cz in range(m.chunk_min.y, m.chunk_max.y + 1):
			var c := Vector2i(cx, cz)
			var p: Dictionary = m.plan(c)
			var area := Rect2i(c * MapData.CHUNK, Vector2i(MapData.CHUNK, MapData.CHUNK))
			for b in p["buildings"]:
				buildings += 1
				door_ids[b["door_id"]] = true
				if not area.encloses(b["rect"]):
					inside = false
				var rooms_area := 0
				for room in b["rooms"]:
					rooms_area += room["rect"].get_area()
				if rooms_area != b["rect"].get_area():
					inside = false
			for ct in p["containers"]:
				containers += 1
				container_ids[ct["id"]] = true
			vehicles += p["vehicles"].size()
	check("town has buildings", buildings > 10, "buildings=%d" % buildings)
	check("door ids are unique", door_ids.size() == buildings)
	check("container ids are unique", container_ids.size() == containers and containers > 10)
	check("buildings sit inside their chunk and rooms fill them", inside)
	check("all_vehicles matches chunks", m.all_vehicles().size() == vehicles and vehicles > 3)
	var ids := {}
	for v in m.all_vehicles():
		ids[v["id"]] = true
	check("vehicle ids are unique", ids.size() == vehicles)
	check("empty chunk plan is empty", m.plan(Vector2i(50, 50))["buildings"].is_empty())
	var sp: Vector3 = m.random_spawn()
	check("spawn point is a listed one", m.spawn_points.has(sp))

	# Worker thread: a plan requested in the background arrives and matches the synchronous one.
	var t = MapData.load_map("town")
	var c := Vector2i(0, 0)
	t.request_plan(c)
	t.request_plan(c)  # a second request while pending is harmless
	var waited := 0
	while not t.plan_ready(c) and waited < 5000:
		OS.delay_msec(10)
		waited += 10
	check("worker thread delivers a plan", t.plan_ready(c), "waited %d ms" % waited)
	check("threaded plan equals the direct plan", t.plan(c) == m.plan(c))
	t.drop_plan(c)
	check("dropped plan is gone", not t.plan_ready(c))
	check("plan can be rebuilt after drop", t.plan(c) == m.plan(c))

	# Handshake check.
	var net = root.get_node("/root/Net")
	check("same map and hash is accepted", net.map_problem("town", m.data_hash) == "")
	check("different hash is refused", net.map_problem("town", "abc").contains("differs"))
	check("unknown map is refused", net.map_problem("atlantis", "abc").contains("does not have"))

	var bad = MapData.load_map("nope")
	check("missing map reported", not bad.ok() and _has(bad, "not found"), str(bad.errors))
	bad = MapData.load_map("bad_template", FIXTURES)
	bad.validate_all()
	check("unknown template reported", _has(bad, "unknown template 'castle'"), str(bad.errors))
	bad = MapData.load_map("bad_border", FIXTURES)
	bad.validate_all()
	check("building across chunk border reported", _has(bad, "crosses the chunk border"), str(bad.errors))
	bad = MapData.load_map("bad_door", FIXTURES)
	bad.validate_all()
	check("bad door reported", _has(bad, "door_x"), str(bad.errors))
	check("room outside building reported", _has(bad, "room sticks out"), str(bad.errors))
	check("container outside building reported", _has(bad, "outside the building"), str(bad.errors))

	print("map unit done: %d failure(s)" % fails)
	quit(fails)
	return true
