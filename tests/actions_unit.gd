extends SceneTree
## Headless test of timed eating and cooking, ambush zombies, falls and road stones.
## Run: godot --headless --fixed-fps 60 --path <project> --script res://tests/actions_unit.gd

var fails := 0
var world
var p
var idb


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


func seconds(s: float) -> void:
	await frames(int(ceil(s * 60.0)))


func _run() -> void:
	await process_frame
	root.get_node("/root/SaveSystem").dir = "user://actions_test_saves"  # never touch real saves
	root.get_node("/root/GameState").map_name = "town"
	idb = root.get_node("/root/ItemDB")
	var net = root.get_node("/root/Net")
	net.pending_load = {}
	net.host(18994, 1, true)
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
		_clear_zombies()
		await _check_use()
		await _check_ambush()
		await _check_falls()
	print("%d failed" % fails)
	quit(1 if fails > 0 else 0)


func _clear_zombies() -> void:
	for z in get_nodes_in_group("zombies"):
		z.free()


func _stack(id: String) -> Dictionary:
	return p.inv.stacks.filter(func(s): return s["id"] == id)[0]


func _check_use() -> void:
	p.inv.clear()
	p.inv.add("crackers", 2)
	p.hunger = 20.0
	p.use_stack(_stack("crackers"))
	await frames(5)
	check("eating takes a while", p.hunger <= 20.0 and p.inv.count_of("crackers") == 2, str(p.hunger))
	check("eating is the pose, and its percentage shows", p.Anim.STATES[p.pose_state] == "eat" and p.hud._vehicle.text.begins_with("Eating... "))
	await seconds(p.Anim.seconds("eat") + 0.2)
	check("eating feeds when the ring is full", p.hunger > 20.0 and p.inv.count_of("crackers") == 1)

	p.hunger = 20.0
	p.use_stack(_stack("crackers"))
	await frames(5)
	p.controls.move_vector = Vector2(1, 0)
	await frames(5)
	p.controls.move_vector = Vector2.ZERO
	await seconds(3.0)
	check("moving stops eating and keeps the food", p.hunger < 21.0 and p.inv.count_of("crackers") == 1)

	p.use_stack(_stack("crackers"))
	await frames(5)
	p.invulnerable = false
	p.health = 100.0
	p.take_damage(1.0, false)
	p.invulnerable = true
	await seconds(3.0)
	check("being hit stops eating and keeps the food", p.hunger < 21.0 and p.inv.count_of("crackers") == 1)

	p.inv.add("raw_chicken", 1)
	check("cooking takes 14 s, 35% faster", is_equal_approx(p.COOK_SECONDS, 14.0 / 1.35))
	p.cook(idb.COOK[0])
	await seconds(9.5)
	check("nothing is cooked early", p.inv.count_of("raw_chicken") == 1 and p.inv.count_of("cooked_chicken") == 0
		and p.Anim.STATES[p.pose_state] == "cook")
	await seconds(1.3)
	check("cooked after 10.4 s", p.inv.count_of("raw_chicken") == 0 and p.inv.count_of("cooked_chicken") == 1)

	p.inv.add("raw_chicken", 1)
	p.cook(idb.COOK[0])
	await frames(30)
	p.controls.move_vector = Vector2(0, 1)
	await frames(5)
	p.controls.move_vector = Vector2.ZERO
	await seconds(15.0)
	check("moving stops cooking, nothing lost", p.inv.count_of("raw_chicken") == 1)

	p.inv.add("raw_chicken", 1)
	p.cook(idb.COOK[0])
	p.cook(idb.COOK[0])
	await seconds(14.5)
	check("two asked for: one done, the next under way", p.inv.count_of("raw_chicken") == 1
		and p.Anim.STATES[p.pose_state] == "cook")
	await seconds(14.0)
	check("then the other", p.inv.count_of("raw_chicken") == 0)


func _check_ambush() -> void:
	_clear_zombies()
	var at: Vector3 = p.position
	world._add_zombie(at + Vector3(12, 0, 0), true)
	var z: Node3D = get_first_node_in_group("zombies")
	await seconds(2.0)
	check("one lying in wait stays down while nobody is near", z.lurking and z.position.distance_to(at + Vector3(12, 0, 0)) < 0.5)
	check("it looks dead: no red tint, lying flat", z._model.lurking and not z._model.downed and z._model.rotation.x < -1.4,
		str(z._model.rotation.x))
	z.shove(Vector3(1, 0, 0), 1.0)
	z.knock_down()
	check("a shove does not move what lies", z.lurking and not z.downed)
	z.position = p.position + Vector3(1.6, 0, 0)
	await seconds(0.8)
	check("it rises when a player is near", not z.lurking and not z._model.lurking)
	await seconds(2.0)
	check("and stands", z._model.rotation.x > -0.3, str(z._model.rotation.x))
	z.free()
	world._add_zombie(at + Vector3(12, 0, 0), true)
	z = get_first_node_in_group("zombies")
	z.damage(5)
	check("hitting it wakes it", not z.lurking and z.hp == z.MAX_HP - 5)
	z.knock_down()
	await seconds(z.DOWN_MAX + 0.3)
	check("a knocked down one gets up again", not z.downed)
	z.free()


func _up() -> void:
	p._fall_t = 0.0
	p._fall_immune = 0.0


func _check_falls() -> void:
	_clear_zombies()
	p.inv.clear()
	p.invulnerable = false
	p.health = 100.0
	_up()
	p.take_damage(5.0, false)
	await frames(3)
	check("a light hit alone does not floor", p._fall_t <= 0.0)
	p.take_damage(p.HEAVY_HIT, false)
	await frames(10)
	check("a heavy one does", p.Anim.STATES[p.pose_state] == "fall", str(p.pose_state))
	var from: Vector3 = p.position
	p.controls.move_vector = Vector2(1, 0)
	await frames(30)
	check("the fallen cannot walk", p.position.distance_to(from) < 0.05)
	p.controls.move_vector = Vector2.ZERO
	check("and lies on the floor", p._model.rotation.x < -1.2, str(p._model.rotation.x))
	await seconds(p.FALL_SECONDS - 0.3)
	check("then gets up", p.Anim.STATES[p.pose_state] == "getup")
	await seconds(p.Anim.seconds("getup"))
	check("and is up within 3 s", p._fall_t <= 0.0 and p.Anim.STATES[p.pose_state] == "")
	check("and cannot be floored again at once", not p.fall())
	await seconds(p.FALL_IMMUNE + 0.2)
	check("but can a few seconds later", p.fall())

	_up()
	p.health = 100.0
	p.wounds.clear()
	for i in 3:
		world._add_zombie(p.position + Vector3(0.9, 0, i * 0.3))
	await frames(2)
	var floored := 0
	seed(3)
	for i in 40:
		if p._floored_by(5.0):
			floored += 1
	check("a crowd floors now and then", floored > 3 and floored < 30, str(floored))
	_clear_zombies()

	_up()
	p.exhausted = false
	p.stamina = 0.4
	p.controls.sprint_held = true
	p.controls.move_vector = Vector2(1, 0)
	await frames(10)
	p.controls.sprint_held = false
	p.controls.move_vector = Vector2.ZERO
	check("running out of breath brings them down", p._fall_t > 0.0 and p.exhausted)

	_up()
	var car: Node3D = get_first_node_in_group("vehicles")
	check("there is a vehicle to be hit by", car != null)
	if car != null:
		p.position = car.position
		car.driver = 99
		car._est_speed = 6.0
		check("a moving vehicle is on them", p._car_hits())
		car._est_speed = 0.0
		check("a still one is not", not p._car_hits())
		car.driver = 0
	_up()
	p.exhausted = false
	p.health = 100.0
	p.invulnerable = true
	check("the test hook blocks falls", not p.fall())
