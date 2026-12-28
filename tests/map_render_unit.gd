extends SceneTree
## Headless unit test: the map preview renderer.
## Run: godot --headless --path <project> --script res://tests/map_render_unit.gd

const MapData := preload("res://scripts/map_data.gd")
const MapRenderer := preload("res://scripts/map_renderer.gd")

var fails := 0


func check(name: String, cond: bool, detail: String = "") -> void:
	if cond:
		print("PASS  ", name)
	else:
		fails += 1
		print("FAIL  ", name, "  ", detail)


func _near(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) < 0.02 and absf(a.g - b.g) < 0.02 and absf(a.b - b.b) < 0.02


func _process(_delta: float) -> bool:
	var m = MapData.load_map("town")
	var world := Rect2i(m.world_rect())
	var img := MapRenderer.render(m, world, 1)
	check("full image is 1 px per meter", img.get_size() == world.size, str(img.get_size()))
	var origin := world.position
	# Chunk (0,0): road along its north edge from x 0..32, z 0..6. A point on the road, off any grid line.
	var road_px := img.get_pixel(10 - origin.x, 3 - origin.y)
	check("road is drawn gray", _near(road_px, MapRenderer.ROAD), str(road_px))
	# Spawn point (3, 3) is marked red, and sits on that road.
	var sp := img.get_pixel(3 - origin.x, 3 - origin.y)
	check("spawn point is drawn red", _near(sp, MapRenderer.SPAWN), str(sp))
	# A building: its floor is not ground and not road.
	var plan: Dictionary = m.plan(Vector2i(0, 0))
	check("test chunk has a building", plan["buildings"].size() == 1)
	var b: Dictionary = plan["buildings"][0]
	var r: Rect2i = b["rect"]
	var door_px := img.get_pixel(b["door_x"] - origin.x, r.end.y - origin.y)
	check("door is drawn yellow", _near(door_px, MapRenderer.DOOR), str(door_px))
	var wall_px := img.get_pixel(r.position.x - origin.x, r.position.y + 1 - origin.y)
	check("wall is drawn dark", _near(wall_px, MapRenderer.WALL), str(wall_px))
	var floor_px := img.get_pixel(r.position.x + 2 - origin.x, r.position.y + 2 - origin.y)
	check("building floor has the kind color or a container",
		_near(floor_px, MapRenderer.KIND_COLORS[b["kind"]]) or _near(floor_px, MapRenderer.CONTAINER), str(floor_px))
	var empty_px := img.get_pixel(origin.x * -1 + 28, 28 - origin.y)  # inside the lot corner, no building there
	check("open ground stays dark", empty_px.v < 0.5, str(empty_px))

	var crop := MapRenderer.render(m, Rect2i(0, 0, 64, 64), 2)
	check("crop is 2 px per meter", crop.get_size() == Vector2i(128, 128), str(crop.get_size()))
	var labelled := false
	for y in range(3, 8):
		for x in range(3, 12):
			if _near(crop.get_pixel(x, y), Color(1, 1, 1, 0.75)):
				labelled = true
	check("chunk label is drawn in crops", labelled)

	var out := ProjectSettings.globalize_path("user://render_test")
	var files := MapRenderer.render_all(m, out)
	check("render_all writes full and one crop for a small map", files.size() == 2, str(files))
	var back := Image.load_from_file(out.path_join("full.png"))
	check("saved PNG loads back", back != null and back.get_size() == world.size)

	print("map render unit done: %d failure(s)" % fails)
	quit(fails)
	return true
