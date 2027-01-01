extends SceneTree
## Headless test of things that open while used: furniture, trunks, appliances, built things, the noise of it, the
## matching body moves and the glass of a broken window.
## Run: godot --headless --fixed-fps 60 --path <project> --script res://tests/openings_unit.gd

const CONTAINER := "res://scripts/container.gd"

var fails := 0
var world
var p
var Opening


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
		await process_frame


func _run() -> void:
	await process_frame
	root.get_node("/root/SaveSystem").dir = "user://openings_test_saves"  # never touch real saves
	root.get_node("/root/GameState").map_name = "town"
	Opening = load("res://scripts/opening.gd")
	var net = root.get_node("/root/Net")
	net.pending_load = {}
	net.host(18995, 1, true)
	change_scene_to_file("res://scenes/world.tscn")
	for i in 3000:
		await process_frame
		p = get_first_node_in_group("local_player")
		if p != null and current_scene._world_ready and not current_scene.loading:
			break
	check("the town loads", p != null)
	if p != null:
		world = current_scene
		p.create_character({"profession": "carpenter"})
		p.invulnerable = true
		world._spawn_timer = 1.0e9
		await frames(60)
		for z in get_nodes_in_group("zombies"):
			z.free()
		await _check_furniture()
		await _check_built()
		await _check_trunks()
		await _check_noise()
		await _check_motion()
		await _check_glass()
	print("%d failed" % fails)
	quit(1 if fails > 0 else 0)


func _piece(kind: String, cid: String) -> Node3D:
	var n: Node3D = (load(CONTAINER) as GDScript).new()
	n.id = cid
	n.kind = kind
	n.position = p.position + Vector3(0, 0, 2)
	world.add_child(n)
	return n


func _open(n: Node) -> bool:
	return n.get_node_or_null("Opening") != null


func _check_furniture() -> void:
	var fridge := _piece("fridge", "t_fridge")
	check("a shut fridge has nothing extra", not _open(fridge))
	p.open_thing("t_fridge")
	p.hud.toggle_panel(true)
	await frames(20)
	check("an open fridge shows its door", _open(fridge) and fridge.get_node("Opening").get_child_count() > 0)
	var sync: MultiplayerSynchronizer = p.get_node("Sync")
	check("the others are told what is open", sync.replication_config.has_property(^".:opened") and p.opened == "t_fridge")
	p.hud.toggle_panel(false)
	await frames(40)
	check("closing the screen shuts it", not _open(fridge) and p.opened == "")

	p.open_thing("t_fridge")
	p.hud.toggle_panel(true)
	await frames(10)
	var from: Vector3 = p.position
	p.position += Vector3(2, 0, 0)
	await frames(40)
	check("walking away shuts it", not _open(fridge) and p.opened == "")
	p.position = from
	p.hud.toggle_panel(false)

	world._show_container("t_fridge", [], 0.0)
	await frames(20)
	check("the screen of a container opens it", _open(fridge) and p.opened == "t_fridge")
	p.hud.toggle_panel(false)
	await frames(40)

	# Someone else's: only the property arrives.
	var other: Node = load("res://scenes/player.tscn").instantiate()
	other.name = "77"
	other.position = p.position
	world.entities.add_child(other)
	await frames(5)
	other.opened = "t_fridge"
	await frames(20)
	check("what another player has open is seen open", _open(fridge))
	other.free()
	await frames(40)
	check("and shuts when they are gone", not _open(fridge))

	for kind in ["cupboard", "wardrobe", "cabinet", "toolbox", "cart", "stove", "sink", "pump"]:
		var n := _piece(kind, "t_" + kind)
		p.open_thing("t_" + kind, 0.5)
		await frames(15)
		check("%s opens" % kind, _open(n) and n.get_node("Opening").get_child_count() > 0)
		await frames(50)
		check("%s shuts by itself" % kind, not _open(n))
		n.free()
	fridge.free()


func _check_built() -> void:
	var bid := 9000
	for type in ["crate", "locker", "workbench", "campfire", "generator", "barrel"]:
		bid += 1
		world._apply_built(bid, type, p.position + Vector3(0, 0, 2), 0.0, 100, {"fuel": 0.0, "on": false, "water": 0.0})
		var n: Node3D = world._built_nodes[bid]
		p.open_thing("s_%d" % bid, 0.5)
		await frames(15)
		check("%s opens" % type, _open(n) and n.get_node("Opening").get_child_count() > 0)
		await frames(50)
		check("%s shuts" % type, not _open(n))
		world._remove_built(bid)


func _check_trunks() -> void:
	var car: Node3D = (load("res://scripts/vehicle.gd") as GDScript).new()
	car.id = "t_car"
	car.type = "sedan"
	car.position = p.position + Vector3(6, 0, 0)
	world.add_child(car)
	await frames(2)
	var trunk: Node3D = car.get_children().filter(func(c): return c.has_method("open_id"))[0]
	p.open_thing("t_car_trunk", 0.5)
	await frames(15)
	check("a car's trunk lid lifts", _open(trunk))
	await frames(50)
	check("and drops", not _open(trunk))
	car.free()
	var wreck: Node3D = load("res://scripts/wreck_trunk.gd").make({"at": Vector2(p.position.x + 6, p.position.z), "yaw": 0.0})
	world.add_child(wreck)
	p.open_thing(wreck.cid, 0.5)
	await frames(15)
	check("a wreck's trunk lid lifts", _open(wreck))
	var lid_way: Vector3 = wreck.global_basis * Vector3(0, 0, -1)
	check("away from the wreck", lid_way.dot(Vector3(-1, 0, 0)) > 0.9, str(lid_way))
	wreck.free()
	await frames(50)


func _check_noise() -> void:
	world._add_zombie(p.position + Vector3(2.5, 0, 0), false)
	var z = get_first_node_in_group("zombies")
	z._investigate_t = 0.0
	p.open_thing("t_noise", 0.2)
	check("opening is heard close by", z._investigate_t > 0.0)
	z._investigate_t = 0.0
	p.open_thing("t_noise", 0.2)
	check("once, not for as long as it stays open", z._investigate_t == 0.0)
	z.free()
	await frames(30)


func _check_motion() -> void:
	check("low, high and between", Opening.motion("crate") == "crouch" and Opening.motion("wardrobe") == "reach_up"
		and Opening.motion("fridge") == "reach")
	for move in ["reach", "reach_up", "crouch"]:
		check("%s is a move every peer knows" % move, p.Anim.EMOTES.has(move) and p.Anim.CLIPS.has(move)
			and not p.Anim.pose(move, 0.5).is_empty())
	check("the number of moves fits the protocol", p.Anim.EMOTES.size() <= 16)
	var wardrobe := _piece("wardrobe", "t_w2")
	wardrobe.interact(p)
	check("using a wardrobe reaches up", p.Anim.EMOTES[p.emote % 16] == "reach_up", str(p.emote % 16))
	wardrobe.free()
	p.hud.toggle_panel(false)
	await frames(5)


func _check_glass() -> void:
	var Windows = load("res://scripts/windows.gd")
	Windows.forced = Windows.WHOLE
	var bits := func(): return world.get_children().filter(func(c): return c.get_script() == load("res://scripts/fx.gd")).size()
	var before: int = bits.call()
	var id: String = Windows.id_of(Vector2(p.position.x, p.position.z + 2), 0)
	world._apply_window(id, true, 0)
	check("a breaking window sheds glass", bits.call() >= before + 2, "%d %d" % [before, bits.call()])
	before = bits.call()
	world._apply_window(id, true, 0)
	check("a broken one does not again", bits.call() <= before)
	Windows.forced = -1
