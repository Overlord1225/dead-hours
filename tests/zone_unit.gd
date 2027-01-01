extends SceneTree
## Headless unit test: zombie zones and zone spawning.
## Run: godot --headless --path <project> --script res://tests/zone_unit.gd

const MapData := preload("res://scripts/map_data.gd")
const Zones := preload("res://scripts/zone_spawner.gd")

var fails := 0


func check(name: String, cond: bool, detail: String = "") -> void:
	if cond:
		print("PASS  ", name)
	else:
		fails += 1
		print("FAIL  ", name, "  ", detail)


func _process(_delta: float) -> bool:
	var town = MapData.load_map("town")
	var city = MapData.load_map("city")
	check("town and city load with zones", town.ok() and city.ok() and town.zones.size() == 1 and city.zones.size() >= 6,
		str(town.errors) + str(city.errors))
	check("zone_at inside town", town.zone_at(0, 0).get("id") == "town")
	check("zone_at outside the map", town.zone_at(500, 0).is_empty())
	check("no zone off the map", city.zone_at(0, 4100).is_empty())
	check("cbd zone in city center", city.zone_at(-250, -250).get("id") != null)

	var zone := {"density": 2.0, "day": 1.0, "night": 1.5}
	var day_t: float = Zones.local_target(zone, false)
	check("night asks for more zombies", absf(Zones.local_target(zone, true) - day_t * 1.5) < 0.001)
	check("density scales the target", absf(day_t - 1.5 * 2.0 * PI * 1600.0 / 1024.0) < 0.001)
	check("half again as many as the density alone", Zones.MORE == 1.5 and Zones.INDOOR_CHANCE > 0.299 and Zones.INDOOR_CHANCE < 0.301)

	var free_all := func(_c: Vector2i) -> bool: return true
	var rng := RandomNumberGenerator.new()
	rng.seed = 7

	# A zone fills toward its target and stops there.
	var players: Array = [Vector3(0, 0, 0)]
	var zeds: Array = []
	var cap := 100
	for _i in 200:
		zeds.append_array(Zones.plan(town, players, zeds, cap, false, rng, 2, free_all))
	var target: float = Zones.local_target(town.zones[0], false)
	check("zone fills toward its target", zeds.size() >= 3, str(zeds.size()))
	check("zone stops filling", zeds.size() <= int(target * 6.0), "%d zombies, local target %.1f" % [zeds.size(), target])

	# Never inside any player's view distance.
	var two: Array = [Vector3(-40, 0, 0), Vector3(40, 0, 10)]
	var near := 0
	var rng2 := RandomNumberGenerator.new()
	rng2.seed = 11
	var seen_spots: Array = []
	for _i in 300:
		for s in Zones.plan(town, two, seen_spots, 500, true, rng2, 2, free_all):
			seen_spots.append(s)
			for p in two:
				if s.distance_to(p) < Zones.VIEW_DIST:
					near += 1
	check("spawns happened", seen_spots.size() > 5, str(seen_spots.size()))
	check("never spawns within view distance", near == 0, str(near))

	# Respects the global cap, and nothing spawns where cells are not free or outside zones.
	var capped: Array = []
	for _i in 100:
		capped.append_array(Zones.plan(town, players, capped, 3, true, rng, 2, free_all))
	check("global cap respected", capped.size() == 3, str(capped.size()))
	check("no free cells, no spawns", Zones.plan(town, players, [], 50, false, rng, 5, func(_c): return false).is_empty())
	check("player off the map, no zone around", Zones.plan(city, [Vector3(0, 0, 4200)], [], 50, false, rng, 5, free_all).is_empty())
	check("no players, no spawns", Zones.plan(town, [], [], 50, false, rng, 5, free_all).is_empty())

	# Difficulty: the cap and how full a zone gets.
	var gs = root.get_node("/root/GameState")
	var caps := func(day: int, time: float) -> Array:
		gs.day = day
		gs.time = time
		return [0.6, 1.0, 1.5].map(func(m): return gs.zombie_cap(m))
	check("cap on day 1 at noon", caps.call(1, 12.0) == [3, 5, 7], str(caps.call(1, 12.0)))
	check("cap on day 1 at night", caps.call(1, 22.0) == [4, 6, 9], str(caps.call(1, 22.0)))
	check("cap on day 60 keeps the limit", caps.call(60, 12.0) == [36, 60, 60], str(caps.call(60, 12.0)))
	var filled := func(mult: float) -> int:
		var r := RandomNumberGenerator.new()
		r.seed = 5
		var out: Array = []
		for _i in 400:
			out.append_array(Zones.plan(town, players, out, 200, false, r, 2, free_all, mult))
		return out.size()
	check("a denser difficulty fills a zone further", filled.call(1.5) > filled.call(1.0), "%d and %d" % [filled.call(1.5), filled.call(1.0)])

	# Sleeping zombies.
	var home: Array = [Vector3.ZERO]
	check("near zombie awake", not Zones.asleep(home, Vector3(10, 0, 0)))
	check("far zombie asleep", Zones.asleep(home, Vector3(100, 0, 0)))
	check("farthest sleeper chosen", Zones.farthest_sleeper(home, [Vector3(10, 0, 0), Vector3(100, 0, 0), Vector3(200, 0, 0), Vector3(70, 0, 0)]) == 2)
	check("no sleeper, none removed", Zones.farthest_sleeper(home, [Vector3(10, 0, 0), Vector3(30, 0, 5)]) == -1)

	# Zombies waiting inside houses.
	var house := func(x: int, z: int) -> Dictionary:
		return {"full": Rect2i(x, z, 8, 6), "rooms": [{"rect": Rect2i(x, z, 4, 6), "type": "living"},
			{"rect": Rect2i(x + 4, z, 4, 6), "type": "bedroom"}]}
	var houses: Array = [house.call(2, 2), house.call(20, 2), house.call(2, 20)]
	var here := Vector2i.ZERO
	var spots: Array = Zones.indoor_spots(5, houses, here, 1.0)
	check("one indoor spot per building at chance 1", spots.size() == 3, str(spots))
	var inside := spots.size() == 3
	for i in spots.size():
		var flat := Vector2(spots[i].x, spots[i].z)
		inside = inside and spots[i].y == 0.0 and houses[i]["rooms"].any(func(r): return Rect2(r["rect"]).has_point(flat))
	check("each spot is in a room of its building", inside, str(spots))
	check("same seed and chunk, same spots", Zones.indoor_spots(5, houses, here, 1.0) == spots)
	check("another seed, other spots", Zones.indoor_spots(6, houses, here, 1.0) != spots)
	check("chance 0 gives none", Zones.indoor_spots(5, houses, here, 0.0).is_empty())
	check("a building starting in the next chunk gives none",
		Zones.indoor_spots(5, [house.call(34, 2)], here, 1.0).is_empty()
		and Zones.indoor_spots(5, [house.call(-2, 2)], here, 1.0).is_empty())
	check("that building counts in its own chunk", Zones.indoor_spots(5, [house.call(34, 2)], Vector2i(1, 0), 1.0).size() == 1)
	var many: Array = []
	for x in 20:
		for z in 20:
			many.append({"full": Rect2i(x, z, 1, 1), "rooms": [{"rect": Rect2i(x, z, 1, 1), "type": "living"}]})
	var share: int = Zones.indoor_spots(5, many, here, 0.15).size()
	check("chance 0.15 haunts some buildings", share > 30 and share < 90, str(share))
	var one_free := func(c: Vector2i) -> bool: return c == Vector2i(7, 4)
	check("only a free cell is used", Zones.indoor_spots(5, [house.call(2, 2)], here, 1.0, one_free) == [Vector3(7.5, 0.0, 4.5)])
	check("no free cell, no spot",
		Zones.indoor_spots(5, [house.call(2, 2)], here, 1.0, func(_c): return false).is_empty())

	# Validation.
	var bad = MapData.new()
	bad.chunk_min = Vector2i(0, 0)
	bad.chunk_max = Vector2i(1, 1)
	bad._load_zones([{"id": "a", "rects": [[0, 0, 10, 10]]}, {"id": "a", "rects": [[0, 0, 5, 5]]}, {"id": "b", "rects": [[0, 0, 500, 10]]},
		{"id": "c", "rects": []}, {"rects": [[0, 0, 1, 1]]}])
	check("zone validation finds 5 problems", bad.errors.size() == 5, str(bad.errors))
	check("valid zone kept", bad.zones.size() == 1)

	print("zone unit done: %d failure(s)" % fails)
	quit(fails)
	return true
