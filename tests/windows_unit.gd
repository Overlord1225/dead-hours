extends SceneTree
## Headless test of windows (break, climb, peek, board, pry, sight), sleeping until morning, street lights and the
## street things. Run: godot --headless --fixed-fps 60 --path <project> --script res://tests/windows_unit.gd

const Windows := preload("res://scripts/windows.gd")
const Senses := preload("res://scripts/senses.gd")

var fails := 0
var world
var p
var state
var win := {}  # a ground floor window with room on both sides
var outside := Vector3.ZERO
var inside := Vector3.ZERO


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


func reset(kind: int, items: Array = [], at_inside := false) -> void:
	Windows.forced = kind
	world.window_broken.clear()
	world.window_bars.clear()
	world._repaint_windows()
	p.stop_window_task()
	p.inv.clear()
	p.inv.equipped = {}
	for id in items:
		p.inv.add(id, 1)
	p.position = inside if at_inside else outside
	p.rotation.y = atan2(win["at"].x - p.position.x, win["at"].z - p.position.z)


func _find_window() -> void:
	var space: PhysicsDirectSpaceState3D = world.get_world_3d().direct_space_state
	for w in get_nodes_in_group("windowed_walls"):
		if w.global_position.y > 2.0:
			continue
		for spot: Vector2 in Windows.spots(w.global_position, w.size):
			var out := Vector3(w.outward.x, 0, w.outward.y)
			var at := Vector3(spot.x, 0, spot.y)
			var free := true
			for side in [0.75, -0.75]:
				var shape := SphereShape3D.new()
				shape.radius = 0.35
				var query := PhysicsShapeQueryParameters3D.new()
				query.shape = shape
				query.transform = Transform3D(Basis.IDENTITY, at + out * side + Vector3(0, 0.6, 0))
				query.exclude = [p.get_rid()]
				free = free and not space.intersect_shape(query).any(func(h): return h["collider"] is StaticBody3D)
			if not free or not world.is_indoors(at - out * 0.75) or world.is_indoors(at + out * 0.75):
				continue
			p.position = at + out * 0.75
			p.rotation.y = atan2(-out.x, -out.z)
			var found: Dictionary = world.window_near(p)
			await frames(2)
			if found.get("id", "") == Windows.id_of(spot, 0) and p._near == null:
				win = found
				outside = at + out * 0.75
				inside = at - out * 0.75
				return


func _run() -> void:
	await process_frame
	root.get_node("/root/SaveSystem").dir = "user://windows_test_saves"  # never touch real saves
	state = root.get_node("/root/GameState")
	state.map_name = "town"
	_check_pure()
	Windows.forced = Windows.WHOLE
	var net = root.get_node("/root/Net")
	net.pending_load = {}
	net.host(18996, 1, true)
	change_scene_to_file("res://scenes/world.tscn")
	for i in 3000:
		await process_frame
		p = get_first_node_in_group("local_player")
		if p != null and current_scene._world_ready and not current_scene.loading:
			break
	check("the town loads", p != null)
	if p == null:
		_end()
		return
	world = current_scene
	p.create_character({"profession": "carpenter"})
	p.invulnerable = true
	world._spawn_timer = 1.0e9
	await frames(60)
	for z in get_nodes_in_group("zombies"):
		z.free()
	await _find_window()
	check("there is a window with room on both sides", not win.is_empty())
	if not win.is_empty():
		await _check_windows()
	await _check_sleep()
	await _check_street()
	_check_props()
	_end()


func _check_pure() -> void:
	var seen := [0, 0, 0]
	for i in 3000:
		seen[Windows.initial(77, "w_%d_%d_0" % [i, i * 3])] += 1
	check("about half of windows are whole, a third boarded", seen[0] > 1350 and seen[0] < 1650 and seen[1] > 900
		and seen[1] < 1200, str(seen))
	check("a short wall has none, a long one one per 2.6 m", Windows.count(1.3) == 0 and Windows.count(3.3) == 1
		and Windows.count(8.3) == 3)
	var id := Windows.id_of(Vector2(-12.5, 7.15), 0)
	check("an id gives its place back", Windows.pos_of(id).distance_to(Vector3(-12.5, 0, 7.15)) < 0.11)


func _check_windows() -> void:
	var space: PhysicsDirectSpaceState3D = world.get_world_3d().direct_space_state
	var eye := outside + Vector3(0, 1.6, 0)
	var head := inside + Vector3(0, 1.6, 0)

	reset(Windows.WHOLE)
	await frames(3)
	check("outside a whole window USE peeks", p.near_verb == "PEEK", p.near_verb)
	check("sight goes through glass", not Senses.blocked(space, eye, head))
	check("a head below the sill is hidden", Senses.blocked(space, eye, inside + Vector3(0, 1.2, 0)))
	var low := Vector3(0, 1.0, 0)
	check("glass muffles noise", Senses.blocked(space, outside + low, inside + low, true))
	p.window_tap(win)
	await frames(20)
	check("peeking opens the roof", world.is_peeking() and world._indoor_view.peeked_building().has_area())
	check("and shows the room behind the window", world.can_see(inside))
	check("USE then stops looking", p.near_verb == "STOP", p.near_verb)
	p.position = outside + (outside - inside).normalized() * 4.0
	await frames(10)
	check("walking off ends the peek", not world.is_peeking())

	p.position = outside
	p._window_press = {}
	p.controls._use_id = 3
	p.controls._interact_flag = true
	await frames(60)
	check("holding USE starts breaking, with its progress", not p._window_task.is_empty()
		and p.hud._vehicle.text.begins_with("Breaking "), p.hud._vehicle.text)
	await frames(90)
	p.controls._use_id = -9
	check("holding USE breaks the glass", world.window_info(win["id"])["broken"])
	check("a broken one lets noise through", not Senses.blocked(space, outside + low, inside + low, true))
	await frames(3)
	p.controls._interact_flag = true
	await frames(10)
	check("a tap on a broken window looks, it does not climb", world.is_peeking() and p._window_task.is_empty())
	world.toggle_peek(win)

	p.window_force(win)
	check("climbing takes 2 s", not p._window_task.is_empty())
	await frames(100)
	check("still outside before that", not world.is_indoors(p.position))
	await frames(40)
	check("then inside", p._window_task.is_empty() and world.is_indoors(p.position), str(p.position))
	p.window_force(win)
	p.controls.move_vector = Vector2(0, -1)
	await frames(2)
	p.controls.move_vector = Vector2.ZERO
	check("moving stops a climb", p._window_task.is_empty())

	reset(Windows.BOARDED)
	await frames(3)
	check("a boarded window without a tool offers hands", p.near_verb == "PLANKS", p.near_verb)
	check("boards block sight", Senses.blocked(space, eye, head))
	p.window_tap(win)
	await frames(360)
	check("by hand it is not done in 6 s", world.window_info(win["id"])["barricade"] > 0 and not p._window_task.is_empty())
	await frames(390)
	check("by hand the boards come off in 12 s", world.window_info(win["id"])["barricade"] == 0 and p._window_task.is_empty())

	reset(Windows.BOARDED, ["bat"])
	p.inv.equipped = p.inv.stacks[0]
	p.stamina = 100.0
	await frames(3)
	check("a weapon bashes the boards", p.near_verb == "BASH", p.near_verb)
	p.window_tap(win)
	await frames(3)
	check("bashing says how far it is", p.hud._vehicle.text.begins_with("Bashing "), p.hud._vehicle.text)
	for i in 1800:
		await physics_frame
		if world.window_info(win["id"])["barricade"] == 0:
			break
	await frames(3)
	check("and gets through them, keeping no planks", world.window_info(win["id"])["barricade"] == 0
		and p.inv.count_of("plank") == 0 and p._window_task.is_empty())
	reset(Windows.BOARDED, ["crowbar"])
	p.window_tap(win)
	await frames(330)
	check("a crowbar pulls the boards and gives 1 plank", world.window_info(win["id"])["barricade"] == 0
		and p.inv.count_of("plank") == 1, str(p.inv.count_of("plank")))

	reset(Windows.WHOLE, ["barricade_kit", "hammer"])
	await frames(3)
	p.use_stack(p.inv.stacks.filter(func(s): return s["id"] == "barricade_kit")[0])
	var info: Dictionary = world.window_info(win["id"])
	check("a kit boards a window up", info["barricade"] > 0 and info["placed"] and p.inv.count_of("barricade_kit") == 0)
	var saved: Dictionary = JSON.parse_string(JSON.stringify(world._save_data()))
	world.window_bars.clear()
	world._load_save(saved)
	check("and stays so after a load", world.window_info(win["id"])["barricade"] == info["barricade"])
	world.request_board_window(win["id"], 40)
	p.position = outside + Vector3(30, 0, 0)
	world.request_window(win["id"], "planks")
	check("nothing happens from far away", world.window_info(win["id"])["barricade"] > 0)
	Windows.forced = -1


func _check_sleep() -> void:
	p.hunger = 80.0
	p.thirst = 80.0
	p.health = 20.0
	state.day = 3
	state.time = 21.7
	state.weather = "clear"
	p.hud.show_sleep()
	check("the bed asks first", p.hud.is_panel_open() and p.hud._sleep_when.text.contains("day 4 at 06:00"),
		p.hud._sleep_when.text)
	p.hud.escape()
	check("Not now changes nothing", not p.hud.is_panel_open() and state.day == 3 and p.health == 20.0)
	p.sleep()
	await frames(3)
	check("alone, sleep skips to 06:00", state.day == 4 and absf(state.time - 6.0) < 0.1 and not p.asleep,
		"day %d %f" % [state.day, state.time])
	check("no health, -25 food and water", absf(p.health - 20.0) < 1.0 and absf(p.hunger - 55.0) < 1.0
		and absf(p.thirst - 55.0) < 1.0, "%f %f %f" % [p.health, p.hunger, p.thirst])
	state.time = 2.0
	p.hunger = 80.0
	p.thirst = 80.0
	p.sleep()
	check("after midnight the day does not change", state.day == 4 and absf(state.time - 6.0) < 0.1)

	# Two players: the night passes only when both are in bed.
	var other = load("res://scenes/player.tscn").instantiate()
	other.name = "2"
	other.set_multiplayer_authority(2)
	world.entities.add_child(other)
	await frames(2)
	state.time = 23.0
	p.hunger = 80.0
	p.thirst = 80.0
	p.sleep()
	await frames(2)
	check("one of two in bed waits", p.asleep and state.time > 22.0)
	p.stop_sleeping()
	check("and can get up", not world.sleepers.has(1))
	p.sleep()
	world.sleepers[2] = true
	world._check_sleep()
	check("both in bed: morning", not p.asleep and absf(state.time - 6.0) < 0.1)
	other.free()


func _check_street() -> void:
	var Street = load("res://scripts/street.gd")
	var Exterior = load("res://scripts/exterior.gd")
	var lamps := 0
	var working := 0
	var carts := 0
	var placed := {}  # id -> how many, over the whole map
	var at_doors := 0
	var labels := 0
	var on_road := 0
	var cart_at := Vector2.ZERO
	var m = world.map
	for c in m.all_chunks() if m.has_method("all_chunks") else _chunks_around(m):
		var plan: Dictionary = m.plan(c)
		var area := Rect2(Vector2(c * 32), Vector2(32, 32))
		var beyond: Array = []
		for off in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
			beyond.append_array(m.ground_rects(c + off)["roads"].map(func(r): return Rect2(r)))
		var made: Dictionary = Street.build(Exterior.Shape.new(), plan, area, [], beyond)
		for thing in made["placed"]:
			placed[thing["id"]] = placed.get(thing["id"], 0) + 1
			for b in plan["buildings"]:
				if b["doors"].any(func(d): return Vector2(d["pos"]).distance_to(thing["at"]) < 1.5):
					at_doors += 1
		var again: Dictionary = Street.build(Exterior.Shape.new(), plan, area, [], beyond)
		if str(made["solids"]) != str(again["solids"]):
			check("the same street every time", false, str(c))
		for solid in made["solids"]:
			if plan["roads"].any(func(r): return Rect2(r).has_point(solid["at"])):
				on_road += 1
		lamps += made["lamps"].size()
		working += made["lamps"].filter(func(l): return l["on"]).size()
		carts += made["carts"].size()
		labels += made["labels"].size()
		if not made["carts"].is_empty():
			cart_at = made["carts"][0]["at"]
		for label in made["labels"]:
			label.free()
	print("  lamps %d (working %d), carts %d, labels %d, things %s" % [lamps, working, carts, labels, placed])
	check("nothing blocks a door", at_doors == 0, str(at_doors))
	check("street lights stand, about 1 in 3 working", lamps > 20 and working > lamps * 0.2 and working < lamps * 0.47)
	check("there are carts and boards", carts > 0 and labels > 0)
	check("nothing stands on a road", on_road == 0, str(on_road))
	if carts > 0:
		p.position = Vector3(cart_at.x, 0, cart_at.y + 1.2)
		for i in 600:
			await process_frame
			if i > 30 and world._wanted.is_empty() and world._work.is_empty():
				break
		var cid := "cart_%d_%d" % [floori(cart_at.x), floori(cart_at.y)]
		check("the cart is a container", world.container_meta.has(cid), cid)
		world.open_container(cid, "cart")
		check("and holds a little", world.container_state.has(cid) and world.container_state[cid]["items"].size() <= 4)
		p.hud.toggle_panel(false)
	state.day = 2
	state.time = 0.0
	world._update_building_lights()
	var glows := get_nodes_in_group("street_glow")
	check("at night the working lights glow", not glows.is_empty() and glows.all(func(g): return g.visible))
	check("with no more than 3 real lights", world._street_lamps.size() == 3)
	state.day = 30
	world._update_building_lights()
	check("until the power fails", glows.all(func(g): return not g.visible)
		and world._street_lamps.all(func(l): return not l.visible))


## Yard things, rubbish, wrecks and street things keep out of each other and off the mountain paths and paddies. The
## places are ones where they once did not.
func _check_props() -> void:
	var MapData = load("res://scripts/map_data.gd")
	var Street = load("res://scripts/street.gd")
	var Exterior = load("res://scripts/exterior.gd")
	var spots := {"suburb": [Vector2(-1893, -18), Vector2(-2477, 269), Vector2(-2643, -2830), Vector2(-2717, 1545),
			Vector2(-2947, 976), Vector2(-2971, -109), Vector2(-502, 2597)],
		"ulap": [Vector2(397, -1455), Vector2(-2488, -504), Vector2(-767, -475), Vector2(-1776, 3496)]}
	var clashes: Array = []
	var trodden: Array = []
	var seen := 0
	for name: String in spots:
		var m = MapData.load_map(name)
		for spot: Vector2 in spots[name]:
			var c := Vector2i((spot / 32.0).floor())
			var plan: Dictionary = m.plan(c)
			var area := Rect2(Vector2(c * 32), Vector2(32, 32))
			var beyond: Array = []
			for off in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
				beyond.append_array(m.ground_rects(c + off)["roads"].map(func(r): return Rect2(r)))
			var s = Exterior.Shape.new()
			var props: Array = Exterior.yards(s, plan, area)
			props.append_array(Exterior.ruin(s, plan, area, props))
			var made: Dictionary = Street.build(s, plan, area, props, beyond)
			for label in made["labels"]:
				label.free()
			var rects: Array = []  # [Rect2, bool a flower pot: the three of one clump touch]
			for thing in props + made["solids"]:
				var size: Vector3 = thing["size"]
				var yaw: float = thing["yaw"]
				var wide := Vector2(absf(cos(yaw)) * size.x + absf(sin(yaw)) * size.z,
						absf(sin(yaw)) * size.x + absf(cos(yaw)) * size.z)
				rects.append([Rect2(thing["at"] - wide * 0.5, wide).grow(-0.03), is_equal_approx(size.x, 0.36)])
			seen += rects.size()
			for i in rects.size():
				for j in range(i + 1, rects.size()):
					if not (rects[i][1] and rects[j][1]) and rects[i][0].intersects(rects[j][0]):
						clashes.append(rects[i][0].get_center())
				var ways: Array = Exterior._trodden(plan)
				if ways.any(func(w): return w.intersects(rects[i][0])):
					trodden.append(rects[i][0].get_center())
	check("yard things, rubbish and street things keep out of each other", seen > 40 and clashes.is_empty(),
			"%d %s" % [seen, clashes])
	check("nothing solid stands on a mountain path or in a paddy", trodden.is_empty(), str(trodden))


func _chunks_around(m) -> Array:
	var out: Array = []
	for x in range(-8, 9):
		for z in range(-8, 9):
			if m.in_bounds(Vector2i(x, z)):
				out.append(Vector2i(x, z))
	return out


func _end() -> void:
	print("---- windows done: ", fails, " failure(s) ----")
	quit(1 if fails > 0 else 0)
