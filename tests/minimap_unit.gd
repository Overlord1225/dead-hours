extends SceneTree
## Headless test of the minimap and of where a player without a bed respawns, in the real game.
## Run: godot --headless --path <project> --script res://tests/minimap_unit.gd

const MapData := preload("res://scripts/map_data.gd")
const MapRenderer := preload("res://scripts/map_renderer.gd")

var Touch: GDScript  # loaded late: they need the autoloads
var LayoutEditor: GDScript
var fails := 0
var w
var p


func check(name: String, cond: bool, detail: String = "") -> void:
	if cond:
		print("PASS  ", name)
	else:
		fails += 1
		print("FAIL  ", name, "  ", detail)


func _initialize() -> void:
	_run()


func frames(n: int) -> void:
	for i in n:
		await physics_frame


func touch(pos: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.position = pos
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()  # several physics frames can pass before the next input flush


func press(code: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func kinds() -> Array:
	return p.hud.minimap.marks().map(func(m): return m[0])


func reload(data: Dictionary) -> void:
	w._load_save(JSON.parse_string(JSON.stringify(data)))


func _run() -> void:
	await process_frame
	Touch = load("res://scripts/touch_controls.gd")
	LayoutEditor = load("res://scripts/layout_editor.gd")
	root.size = Vector2i(1600, 720)
	root.get_node("/root/SaveSystem").dir = "user://minimap_test_saves"  # never touch real saves
	root.get_node("/root/GameState").map_name = "town"
	var settings = root.get_node("/root/Settings")
	var kept := {"left_handed": settings.left_handed, "button_size": settings.button_size, "button_pos": settings.button_pos}
	var net = root.get_node("/root/Net")
	net.pending_load = {}
	net.host(8961, 1, true)
	change_scene_to_file("res://scenes/world.tscn")
	for i in 600:
		await process_frame
		if current_scene != null and current_scene.name == "World" and not current_scene.loading \
				and get_first_node_in_group("local_player") != null:
			break
	w = current_scene
	p = get_first_node_in_group("local_player")
	p.create_character({"profession": "carpenter", "gender": "male", "hair_style": "short"})
	p.invulnerable = true
	await frames(10)
	var map = p.hud.minimap
	var uid: String = net.player_uid

	# ---- where a player without a bed wakes up
	check("the first start is remembered", w.starts.has(uid) and w.starts[uid].distance_to(p.position) < 1.0,
		"%s, player at %s" % [w.starts.get(uid), p.position])
	var first: Vector3 = w.starts.get(uid, Vector3.ZERO)
	p.position += Vector3(20, 0, 20)
	var same := true
	for i in 10:
		var r: Dictionary = w.respawn_point(uid)
		same = same and not r["bed"] and r["pos"] == first
	check("without a bed a player returns to the first start", same)
	var data: Dictionary = w._save_data()
	w.starts = {}
	reload(data)
	check("the save keeps the first start", w.respawn_point(uid)["pos"].distance_to(first) < 0.01)
	data.erase("starts")
	reload(data)
	var picked: Vector3 = w.respawn_point(uid)["pos"]
	check("an old save picks a start once and remembers it", w.respawn_point(uid)["pos"] == picked and w.starts[uid] == picked)
	w.beds[uid] = {"id": "bed_x", "x": 10.0, "z": 12.0}
	check("a bed still comes first", w.respawn_point(uid)["bed"])
	w.beds.erase(uid)

	# ---- the pictures
	for name in ["town", "city", "suburb"]:
		var m = MapData.load_map(name)
		check("%s has an up to date minimap picture (tools/render_minimaps.gd)" % name,
			ResourceLoader.exists(MapRenderer.mini_path(m)))
	var drawn := MapRenderer.render_mini(MapData.load_map("lab"))
	check("a map can be drawn while the game runs", drawn.get_width() > 0 and drawn.get_width() <= MapRenderer.MINI_SIDE)
	check("the game has the picture", map.has_picture())

	# ---- the loot bag of the last death
	check("no bag is marked before a death", not "bag" in kinds())
	for id in ["canned_beans", "water_bottle", "bandage", "plank", "nails", "hammer", "matches", "pipe"]:
		p.inv.add(id, 3)
	w.request_death.rpc_id(1, p.position, p.to_save())
	await frames(3)
	var bid: int = w.my_bag
	check("the loot bag of a death is marked", bid > 0 and "bag" in kinds(), "bag %d, %s" % [bid, kinds()])
	check("the save keeps which bag it is", int(w._save_data()["last_bags"].get(uid, 0)) == bid)
	w._remove_built.rpc(bid)
	await frames(3)
	check("the mark goes with the bag", not "bag" in kinds())
	check("the player is marked", kinds().back() == "me")
	check("no gas station signs", not "fuel" in kinds(), str(kinds()))
	var zones: Array = w.map.high_value
	w.map.high_value = [{"id": "t", "indoor": 0, "things": [], "area": Rect2(0, 0, 128, 128)}]
	var skulls: Array = map.marks().filter(func(m): return m[0] == "skull")
	check("a red skull marks each high-value zone", skulls.size() == 1 and skulls[0][1] == Vector2(64, 64), str(skulls))
	w.map.high_value = zones
	var plain = MapData.load_map("town")
	var marked = MapData.load_map("town")
	marked.high_value = [{"id": "t", "indoor": 0, "things": [], "area": Rect2(marked.world_rect().position, marked.world_rect().size * 0.5)}]
	check("and the picture has no darkened patch", MapRenderer.render_mini(plain).get_data() == MapRenderer.render_mini(marked).get_data())

	# ---- opening and closing
	await frames(20)
	var middle: Vector2 = map.small.get_global_rect().get_center()
	touch(middle, true)
	await frames(2)
	touch(middle, false)
	await frames(3)
	check("a tap on the minimap opens the big map", map.is_open() and p.hud.is_panel_open() and not p.hud.controls.enabled)
	# North stays up on both maps however the view is turned; only the arrow turns.
	var yaw_was: float = p.cam_yaw
	var faced: float = p.rotation.y
	for yaw in [PI / 4.0, -2.0]:
		p.cam_yaw = yaw
		for view in [map._big_view, map._small_view]:
			var off: Vector2 = view.to_screen(view.centre + Vector2(0, -10)) - view.size * 0.5
			check("north is up on the %s map, view %.1f" % ["big" if view.full else "small", yaw],
				absf(off.x) < 0.01 and off.y < 0.0, str(off))
		for turn in [[0.0, Vector2(0, 1)], [PI / 2.0, Vector2(1, 0)]]:
			p.rotation.y = turn[0]
			var arrow: Vector2 = map.marks().back()[2]
			check("the arrow turns with the player, view %.1f" % yaw, arrow.distance_to(turn[1]) < 0.01, str(arrow))
	p.cam_yaw = yaw_was
	p.rotation.y = faced
	var centre: Vector2 = map._big_view.centre
	map.zoom(4.0)
	map.pan(Vector2(120, 0))
	check("the big map zooms and pans", map._big_view.centre != centre)
	# Place names: at every zoom none lies over another, and zooming in shows more.
	var villa = load("res://scripts/map_data.gd").load_map("suburb")
	check("the suburb names its places", villa.places.size() >= 8, str(villa.places.size()))
	var zoom_was: float = map._big_view.ppm
	var counts: Array = []
	var clear := true
	for ppm in [0.09, 0.2, 0.5, 2.0, 6.0]:
		map._big_view.ppm = ppm
		var labels: Array = map._big_view.place_labels(villa, load("res://scripts/ui.gd").font(true))
		counts.append(labels.size())
		for a in labels.size():
			for b in a:
				clear = clear and not labels[a][1].intersects(labels[b][1])
	map._big_view.ppm = zoom_was
	check("no place name lies over another", clear)
	check("zoomed in, every name has room", counts[-1] == villa.places.size() and counts[0] >= 3, str(counts))
	touch(Vector2(700, 400), true)
	await frames(2)
	touch(Vector2(700, 400), false)
	await frames(3)
	check("a tap does not close it", map.is_open())
	press(KEY_TAB, true)
	await frames(3)
	press(KEY_TAB, false)
	await frames(3)
	check("the bag key does not close it", map.is_open() and not p.hud.panel_open())
	var x: Button = map.big.find_children("*", "Button", true, false)[0]
	touch(x.get_global_rect().get_center(), true)
	await frames(2)
	touch(x.get_global_rect().get_center(), false)
	await frames(3)
	check("the X closes it", not map.is_open() and p.hud.controls.enabled)
	map.toggle()
	p.hud.escape()
	check("Escape closes it", not map.is_open() and not p.hud.is_pause_open())
	map.toggle()
	p.hud.toggle_panel(true)
	check("the bag closes it", not map.is_open())
	p.hud.toggle_panel(false)

	# ---- its place
	for width in [1600, 1280]:
		root.size = Vector2i(width, 720)
		await frames(3)
		var view := Vector2(width, 720)
		var at: Rect2 = map.small.get_global_rect()
		for left in [false, true]:
			for size in [1.0, 1.3]:
				settings.left_handed = left
				settings.button_size = size
				settings.button_pos = {}
				var hit := ""
				for button in Touch.BUTTONS:
					var b: Dictionary = Touch.button_at(button, view)
					if b["pos"].distance_to(b["pos"].clamp(at.position, at.end)) < b["r"]:
						hit += button + " "
				for r in [Rect2(LayoutEditor.PAUSE_AT.position + Vector2(width, 0), LayoutEditor.PAUSE_AT.size),
						Rect2(LayoutEditor.BAG_AT.position + Vector2(width, 0), LayoutEditor.BAG_AT.size),
						Rect2(LayoutEditor.CHAT_AT.position + Vector2(width, 0), LayoutEditor.CHAT_AT.size), LayoutEditor.BARS_AT, p.hud._clock.get_parent().get_parent().get_global_rect()]:
					if at.intersects(r):
						hit += str(r)
				check("minimap is clear at %d, left-handed %s, buttons %.1f" % [width, left, size], hit == "" and view.x >= at.end.x, hit)

	for key in kept:
		settings.set(key, kept[key])
	print("minimap unit done: %d failure(s)" % fails)
	quit(1 if fails > 0 else 0)
