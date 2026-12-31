extends SceneTree
## Headless unit test: the City map (maps/city) loads, is 8 x 8 km, and passes the map checker
## (several minutes). Run: godot --headless --path <project> --script res://tests/city_unit.gd

const MapData := preload("res://scripts/map_data.gd")
const MapChecker := preload("res://scripts/map_checker.gd")

var fails := 0


func check(name: String, cond: bool, detail: String = "") -> void:
	if cond:
		print("PASS  ", name)
	else:
		fails += 1
		print("FAIL  ", name, "  ", detail)


func _process(_delta: float) -> bool:
	var m = MapData.load_map("city")
	check("city loads", m.ok(), str(m.errors))
	check("city is 8 x 8 km", m.chunk_count() == 250 * 250 and m.world_rect().size == Vector2(8000, 8000), str(m.world_rect()))
	check("city has several spawn points", m.spawn_points.size() >= 4)
	var water := 0
	var buildings := 0
	var kinds := {}
	var tables := {}
	var tags := {}
	for c in m.data_chunks():
		var p: Dictionary = m.plan(c)
		water += p["water"].size()
		buildings += p["buildings"].size()
		for b in p["buildings"]:
			kinds[b["kind"]] = true
		for ct in p["containers"]:
			tables[ct["table"]] = true
			for tag in ct["tags"]:
				tags[tag] = true
		m.drop_plan(c)
	check("city has a river and the sea", water > 50, str(water))
	check("city has hundreds of buildings", buildings > 500, str(buildings))
	for k in ["hospital", "police", "civic", "church", "school", "warehouse", "apartment", "market", "gas", "shack", "house", "store"]:
		check("city has a " + k, kinds.has(k))
	for t in ["pharmacy", "hardware", "restaurant", "supermarket", "ward", "police", "classroom", "church", "warehouse", "office"]:
		check("city has containers using the " + t + " table", tables.has(t))
	for tag in ["medical", "food", "hardware", "police"]:
		check("city has buildings tagged " + tag, tags.has(tag))
	var problems: Array = MapChecker.check(MapData.load_map("city"))
	check("city passes the map checker", problems.is_empty(), "\n".join(problems.slice(0, 10)))
	print("city unit done: %d failure(s)" % fails)
	quit(fails)
	return true
