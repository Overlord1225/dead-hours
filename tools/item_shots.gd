extends SceneTree
## Plays batch 5 in the real game, windowed, checks it and saves build/screenshots/items_*.png: dropped items,
## roadside stones, clothes in the bag, dragging to a crate, a searched body and a wreck's trunk.
## Usage: godot --path . --script res://tools/item_shots.gd    (needs a window)

const PORT := 8939  # not the game port, so a running game does not block it
const SIZE := Vector2i(1600, 720)

var out := ""
var fails := 0
var world: Node
var p: Node


func _initialize() -> void:
	_run()


func check(name: String, cond: bool, detail: String = "") -> void:
	if not cond:
		fails += 1
	print(("PASS  " if cond else "FAIL  "), name, "  " if detail != "" else "", detail)


func frames(n: int) -> void:
	for i in n:
		await process_frame
		if world != null:
			world._spawn_timer = 1e9
			root.get_node("/root/GameState").time = 12.0
			root.get_node("/root/GameState").weather = "clear"


func shot(name: String) -> void:
	await frames(30)
	var path := out.path_join("items_%s.png" % name)
	var err := root.get_texture().get_image().save_png(path)
	print("%s %s" % ["wrote" if err == OK else "FAILED to write", path])


func settle() -> void:
	await frames(5)
	for i in 3000:
		if world._wanted.is_empty() and not world.loading:
			break
		await frames(1)
	await frames(60)


func tap(e: InputEvent) -> void:
	Input.parse_input_event(e)
	await frames(2)


## A finger from the middle of one control to the middle of another.
func drag(from: Control, to: Control) -> void:
	var xf := root.get_final_transform()
	var a: Vector2 = xf * from.get_global_rect().get_center()
	var b: Vector2 = xf * to.get_global_rect().get_center()
	var down := InputEventScreenTouch.new()
	down.position = a
	down.pressed = true
	await tap(down)
	var at := a
	for i in range(1, 11):
		var move := InputEventScreenDrag.new()
		move.position = a.lerp(b, i / 10.0)
		move.relative = move.position - at
		at = move.position
		await tap(move)
	var up := InputEventScreenTouch.new()
	up.position = b
	up.pressed = false
	await tap(up)
	await frames(10)


func cell_of(box: Control, item: String) -> Button:
	for b: Button in box.find_children("*", "Button", true, false):
		if not b.is_queued_for_deletion() and str(b.get_meta("item", "")) == item:
			return b
	return null


func _run() -> void:
	await process_frame
	out = ProjectSettings.globalize_path("res://build/screenshots")
	DirAccess.make_dir_recursive_absolute(out)
	DisplayServer.window_set_size(SIZE)
	root.get_node("/root/Settings").view_distance = 2
	root.get_node("/root/SaveSystem").dir = "user://screenshot_saves"  # never touch real saves
	root.get_node("/root/GameState").map_name = "suburb"
	var net = root.get_node("/root/Net")
	net.pending_load = {}
	if net.host(PORT, 1, true) != OK:
		quit(1)
		return
	change_scene_to_file("res://scenes/world.tscn")
	for i in 4000:
		await process_frame
		p = get_first_node_in_group("local_player")
		if p != null and current_scene._world_ready:
			break
	world = current_scene
	p.create_character({"profession": "carpenter", "gender": "male", "hair_style": "short"})
	p.invulnerable = true
	await settle()
	var db = root.get_node("/root/ItemDB")

	# dropped things, a row of each kind
	var ids: Array = db.ITEMS.keys().filter(func(id): return not load("res://scripts/weapon_models.gd").has(id))
	var start: Vector3 = p.position
	var per := 14
	for i in ids.size():
		@warning_ignore("integer_division")
		world.request_drop(ids[i], 1, 0, start + Vector3((i % per) * 0.8 - 5.2, 0.0, (i / per) * 0.8 + 1.2))
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 8.0
	cam.far = 600.0
	world.add_child(cam)
	cam.rotation = p.cam.rotation
	cam.position = Vector3(start.x, 0.0, start.z + 3.0) + cam.basis.z * 200.0
	cam.current = true
	world._env.fog_enabled = false
	await shot("ground")
	p.cam.current = true
	world._env.fog_enabled = true
	await shot("ground_play")
	for gid in world.ground.keys():
		if world.ground[gid]["id"] != "stone":
			world._remove_ground(gid)

	# stones by the roads
	var piles: Array = world.ground.keys().filter(func(gid): return world.ground[gid]["id"] == "stone")
	check("stones lie about after loading", not piles.is_empty(), "%d piles, %d chunks tried" % [piles.size(), world.stone_chunks.size()])
	if not piles.is_empty():
		piles.sort_custom(func(a, b): return world.ground[a]["pos"].distance_to(start) < world.ground[b]["pos"].distance_to(start))
		var pile: Vector3 = world.ground[piles[0]]["pos"]
		p.position = pile + Vector3(0.6, 0.0, 0.6)
		await settle()
		p.rotation.y = atan2(-0.6, -0.6)  # facing it
		await frames(5)
		check("a pile can be picked up", p.near_verb == "PICK UP", p.near_verb)
		await shot("stones")
	p.position = start
	await settle()
	world.request_drop("stone", 4, 0, start + Vector3(-1.2, 0.0, 0.2))
	var close := Camera3D.new()
	close.projection = Camera3D.PROJECTION_ORTHOGONAL
	close.size = 5.0
	close.far = 600.0
	world.add_child(close)
	close.rotation = p.cam.rotation
	close.position = start + close.basis.z * 200.0
	close.current = true
	world._env.fog_enabled = false
	await shot("stones_close")
	world._env.fog_enabled = true
	close.queue_free()
	p.cam.current = true
	var save: Dictionary = world._save_data()
	check("the save keeps which chunks got stones", save["stone_chunks"].size() == world.stone_chunks.size() and not save["stone_chunks"].is_empty())

	# clothes in the bag, a crate beside
	p.position = start
	await settle()
	p.inv.clear()
	for i in 3:
		p.inv.add("tshirt", 1)
	p.inv.add("jeans", 1)
	p.inv.add("jeans", 1, 12)
	p.inv.add("canned_beans", 3)
	p.inv.add("tirador", 1)
	p.inv.add("stone", 6)
	var bid: int = world._next_id
	world._next_id += 1
	world._apply_built(bid, "crate", start + Vector3(1.4, 0.0, 0.0), 0.0, 100, {})
	world.open_container("s_%d" % bid, "")
	await frames(20)
	var hud = p.hud
	var shirt := cell_of(hud._inv_box, "tshirt")
	check("like clothes share a square", shirt != null and hud._inv_box.find_children("*", "Button", true, false) \
		.filter(func(b): return not b.is_queued_for_deletion() and str(b.get_meta("item", "")) == "tshirt").size() == 1)
	shirt.pressed.emit()
	await shot("bag_clothes")
	hud._tear(p.inv.stacks.filter(func(s): return s["id"] == "tshirt")[0])
	check("tearing a shirt gives cloth", p.inv.count_of("tshirt") == 2 and p.inv.count_of("cloth") == 2)
	hud._tear(p.inv.stacks.filter(func(s): return s["id"] == "jeans" and s["dur"] == 12)[0])
	check("worn out jeans give half", p.inv.count_of("cloth") == 3, str(p.inv.count_of("cloth")))
	await frames(10)
	await drag(cell_of(hud._inv_box, "canned_beans"), hud._cont_box.get_parent())
	var held: Array = world.container_state["s_%d" % bid]["items"]
	check("dragging to the crate stores the stack", p.inv.count_of("canned_beans") == 0 and held.size() == 1 and held[0]["count"] == 3, str(held))
	await shot("bag_dragged")
	var beans := cell_of(hud._cont_box, "canned_beans")
	check("the crate shows it", beans != null)
	await drag(beans, hud._inv_box.get_parent())
	check("and dragging back takes it", p.inv.count_of("canned_beans") == 3 and held.is_empty(), str(held))
	await drag(cell_of(hud._inv_box, "canned_beans"), hud._inv_box.get_parent())
	check("let go over its own list, nothing moves", p.inv.count_of("canned_beans") == 3 and held.is_empty())
	cell_of(hud._inv_box, "tirador").pressed.emit()
	await shot("bag_slingshot")
	hud.toggle_panel(false)
	world._remove_built(bid)

	# a body
	var at: Vector3 = p.position + Vector3(0.0, 0.0, 1.0)
	var extras = load("res://scripts/loot_extras.gd")
	var seed_value: int = root.get_node("/root/GameState").world_seed
	var cid: int = world._next_id
	while extras.body_items(db, "z1", seed_value, "body_%d" % cid).is_empty():  # what is in a body goes by its number
		cid += 1
	world._next_id = cid
	world.add_corpse("z1", at, 0.0)
	p.inv.clear()
	p.rotation.y = 0.0
	await frames(30)
	var body: Node = world._corpse_nodes[cid]
	check("a body is offered for a search", p._near == body and p.near_verb == "SEARCH", "%s %s" % [p._near, p.near_verb])
	body.interact(p)
	await frames(10)
	check("it holds something", not world.container_state.get("body_%d" % cid, {}).get("items", []).is_empty())
	await shot("body")
	hud.toggle_panel(false)
	p.inv.add("matches", 1)
	await frames(10)
	check("once searched, matches burn it", body.verb(p) == "BURN")
	world._remove_corpse(cid)
	check("its pockets go with it", not world.container_state.has("body_%d" % cid))

	# a wreck's trunk
	var trunk: Node3D = null
	for step in 30:
		var near: Array = get_nodes_in_group("wreck_trunks")
		if not near.is_empty():
			near.sort_custom(func(a, b): return a.global_position.distance_to(p.position) < b.global_position.distance_to(p.position))
			trunk = near[0]
			break
		p.position += Vector3(64.0, 0.0, 0.0)
		await settle()
	check("there are wrecks with trunks", trunk != null)
	if trunk != null:
		p.inv.clear()
		var back: Vector3 = trunk.global_position
		var jammed: bool = extras.stuck(root.get_node("/root/GameState").world_seed, trunk.cid)
		var away: Vector3 = (Vector3(back.x, 0.0, back.z) - extras.wreck_pos(trunk.cid)).normalized()
		p.position = Vector3(back.x, 0.0, back.z) + away * 0.8
		await settle()
		p.rotation.y = atan2(-away.x, -away.z)
		await frames(5)
		check("the trunk is offered to someone behind the wreck", p._near == trunk, "%s %s" % [p._near, p.near_verb])
		await shot("wreck")
		trunk.interact(p)
		await frames(10)
		check("a jammed lid needs a tool", world.container_state.has(trunk.cid) != jammed)
		p.inv.add("crowbar", 1)
		trunk.interact(p)
		await frames(10)
		check("the trunk opens", world.container_state.has(trunk.cid))
		await shot("wreck_open")
		hud.toggle_panel(false)

	print("%d failed" % fails)
	quit(1 if fails > 0 else 0)
