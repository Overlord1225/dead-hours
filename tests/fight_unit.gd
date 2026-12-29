extends SceneTree
## Headless fighting test: zombies that fall and stagger.
## Run: godot --headless --fixed-fps 60 --path <project> --script res://tests/fight_unit.gd

const SPOT := Vector3(30, 0, 14)  # open ground on the lab map
const EAST := Vector3(1, 0, 0)

var fails := 0
var world
var p
var made := 0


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


func wall(at: Vector3) -> Node3D:
	var w = load("res://scripts/wall.gd").new()
	w.size = Vector3(0.3, 2.4, 6.0)
	w.position = at + Vector3(0, 1.2, 0)
	world.add_child(w)
	return w


func zombie(at: Vector3) -> Node3D:
	var z = load("res://scripts/zombie.gd").new()
	made += 1
	z.name = "Fight%d" % made
	z.position = at
	world.entities.add_child(z)
	z.set_physics_process(false)
	z.add_to_group("zombies")
	return z


func clear_zombies() -> void:
	for z in get_nodes_in_group("zombies"):
		z.free()


func _run() -> void:
	await process_frame
	root.get_node("/root/SaveSystem").dir = "user://fight_test_saves"  # never touch real saves
	root.get_node("/root/GameState").map_name = "lab"
	var net = root.get_node("/root/Net")
	net.pending_load = {}
	net.host(18989, 1, true)
	change_scene_to_file("res://scenes/world.tscn")
	for i in 1200:
		await process_frame
		p = get_first_node_in_group("local_player")
		if p != null and current_scene._world_ready:
			break
	check("lab world loads", p != null)
	if p == null:
		_end()
		return
	world = current_scene
	p.create_character({"profession": "carpenter"})
	p.invulnerable = true
	world._spawn_timer = 1.0e9
	p.position = SPOT
	await frames(120)
	clear_zombies()

	await _check_falling()
	_end()


func _check_falling() -> void:
	var z := zombie(SPOT + EAST * 3.0)
	z.strike(10, 1.0)
	check("a hit takes hp and can knock down", z.hp == 40 and z.downed, "hp=%d" % z.hp)
	z.free()
	z = zombie(SPOT + EAST * 3.0)
	z.strike(10, 0.0)
	check("a hit with no chance does not knock down", z.hp == 40 and not z.downed)
	z.strike(60, 1.0)
	await frames(3)
	check("a killing hit removes the zombie", not is_instance_valid(z))

	# Down: it neither moves nor bites, then gets up.
	z = zombie(SPOT + EAST * 0.9)
	z.rotation.y = -PI * 0.5
	p.invulnerable = false
	p.health = 100.0
	z.knock_down()
	z.set_physics_process(true)
	var at: Vector3 = z.position
	await frames(120)
	check("a downed zombie does not move", z.position.distance_to(at) < 0.05, str(z.position))
	check("a downed zombie does not bite", p.health > 99.0, str(p.health))
	await frames(132)
	check("a downed zombie is up within 4.2 s", not z.downed)
	p.invulnerable = true
	p.health = 100.0
	p.wounds.clear()
	p.infected = false
	z.free()

	# Shoved: pushed away, and it stands dazed.
	p.position = SPOT
	z = zombie(SPOT + EAST * 1.0)
	z.set_physics_process(true)
	var from: float = z.position.x
	z.shove(EAST * 1.2, 0.0)
	await frames(20)
	var pushed: float = z.position.x - from
	check("a shove pushes the zombie back", pushed >= 1.0 and pushed <= 1.3, str(pushed))
	await frames(19)
	check("a staggered zombie does not walk back", absf(z.position.x - from - pushed) < 0.05, str(z.position.x))
	z.free()
	var w := wall(SPOT + EAST * 1.6)
	z = zombie(SPOT + EAST * 1.0)
	z.set_physics_process(true)
	await frames(2)
	z.shove(EAST * 1.2, 0.0)
	await frames(30)
	check("a shove does not go through a wall", z.position.x < w.position.x, str(z.position.x))
	z.free()
	w.free()

	# Nobody alive: a fallen zombie still gets up.
	z = zombie(SPOT + EAST * 3.0)
	p.dead = true
	z.knock_down()
	z.set_physics_process(true)
	await frames(252)
	check("with the only player dead a downed zombie still gets up", not z.downed)
	p.dead = false
	z.free()


func _end() -> void:
	print("---- fight unit done: ", fails, " failure(s) ----")
	quit(1 if fails > 0 else 0)
