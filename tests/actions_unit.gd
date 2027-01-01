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
	check("the ring is the eating state", p.Anim.STATES[p.pose_state] == "eat" and p.Anim.RING.has("eat"))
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
	check("cooking takes 20 s", p.COOK_SECONDS == 20.0)
	p.cook(idb.COOK[0])
	await seconds(19.0)
	check("nothing is cooked early", p.inv.count_of("raw_chicken") == 1 and p.inv.count_of("cooked_chicken") == 0
		and p.Anim.STATES[p.pose_state] == "cook")
	await seconds(1.3)
	check("cooked after 20 s", p.inv.count_of("raw_chicken") == 0 and p.inv.count_of("cooked_chicken") == 1)

	p.inv.add("raw_chicken", 1)
	p.cook(idb.COOK[0])
	await frames(30)
	p.controls.move_vector = Vector2(0, 1)
	await frames(5)
	p.controls.move_vector = Vector2.ZERO
	await seconds(21.0)
	check("moving stops cooking, nothing lost", p.inv.count_of("raw_chicken") == 1)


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
