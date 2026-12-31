extends SceneTree
## Villa Sampaguita (maps/suburb, made by tools/osm_convert.py): loads, passes the map checker, and its spawn
## points lie among buildings. Reads the whole 10 km map, so it takes a few minutes.

const MapData := preload("res://scripts/map_data.gd")
const MapChecker := preload("res://scripts/map_checker.gd")
const ServerConfig := preload("res://scripts/server_config.gd")

var failures := 0


func check(name: String, cond: bool) -> void:
	if not cond:
		failures += 1
		print("FAIL ", name)


func _initialize() -> void:
	var server: Dictionary = ServerConfig.parse("[server]\nmap=\"suburb\"\n")
	check("a server accepts map suburb", server["errors"].is_empty() and server["config"]["map"] == "suburb")

	var map = MapData.load_map("suburb")
	check("loads", map.ok())
	check("is 188 x 188 chunks", map.world_rect().size == Vector2(6016, 6016))
	check("has 8 spawn points", map.spawn_points.size() == 8)
	check("is revision 16", map.rev == 16)
	check("reads no region at load", map._regions.is_empty())
	check("has a zone at a spawn", not map.zone_at(map.spawn_points[0].x, map.spawn_points[0].z).is_empty())
	var started := Time.get_ticks_msec()
	var problems := MapChecker.check(map, 32, 0.8)  # cots leave pockets of a ward out of reach
	print("checked in %d ms" % (Time.get_ticks_msec() - started))
	for p in problems.slice(0, 20):
		print("  ", p)
	check("the map checker finds no problem", problems.is_empty())

	var large: Array = map.large_buildings()
	var buildings := large.size()
	var trees := 0
	for c in map.data_chunks():
		var plan: Dictionary = map.plan(c)
		buildings += plan["buildings"].filter(func(b): return not b.has("large")).size()
		trees += plan["trees"].size()
		map.drop_plan(c)
	print("%d buildings (%d large), %d trees" % [buildings, large.size(), trees])
	check("has at least 16,000 buildings", buildings >= 16000)

	for spawn in map.spawn_points:
		var at := Vector2(spawn.x, spawn.z)
		var near := 0
		var trees_near := 0
		for b in large:
			if _distance(at, b["rect"]) <= 50.0:
				near += 1
		var middle: Vector2i = MapData.chunk_of(spawn)
		for x in range(middle.x - 2, middle.x + 3):
			for z in range(middle.y - 2, middle.y + 3):
				var plan: Dictionary = map.plan(Vector2i(x, z))
				for b in plan["buildings"]:
					if not b.has("large") and _distance(at, b["rect"]) <= 50.0:
						near += 1
				for t in plan["trees"]:
					if at.distance_to(t) <= 50.0:
						trees_near += 1
		check("spawn %s has at least 6 buildings within 50 m (%d)" % [at, near], near >= 6)
		check("spawn %s has fewer trees than buildings within 50 m" % at, trees_near < near)

	print("suburb unit done: %d failure(s)" % failures)
	quit(failures)


func _distance(p: Vector2, r: Rect2i) -> float:
	return p.distance_to(p.clamp(Vector2(r.position), Vector2(r.end)))
