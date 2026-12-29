extends SceneTree
## Headless fighting test: zombies that fall and stagger, stamina, stomp and shove.
## Run: godot --headless --fixed-fps 60 --path <project> --script res://tests/fight_unit.gd

const SPOT := Vector3(30, 0, 14)  # open ground on the lab map
const EAST := Vector3(1, 0, 0)
const Combat := preload("res://scripts/combat.gd")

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
	_check_stamina()
	_check_stomp()
	_check_shove()
	_check_tired()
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


## A rested fighter with no modifiers at SPOT, aiming east with `weapon` ("" for fists) and no zombie left.
## Nothing may be awaited before the attack: the next frame reads the controls again and drops the aim.
func ready_up(weapon: String = "") -> void:
	clear_zombies()
	p.profession = ""
	p.skills.reset()
	p._apply_modifiers()
	p.inv.clear()
	p.inv.equipped = {}
	if weapon != "":
		p.inv.add(weapon, 1)
		p.inv.equipped = p.inv.stacks[0]
		if weapon == "pistol":
			p.inv.add("ammo_9mm", 5)
	p.position = SPOT
	p.stamina = 100.0
	p.exhausted = false
	p.heavy = false
	p._attack_cd = 0.0
	p._shove_cd = 0.0
	p._recoil = 0.0
	p._moving = false
	p.aiming = true
	p.aim_dir = EAST


## Stamina one attack into empty air costs.
func cost(weapon: String) -> float:
	ready_up(weapon)
	p._attack()
	return 100.0 - p.stamina


func _check_stamina() -> void:
	check("a pipe swing costs 8 stamina, also into empty air", is_equal_approx(cost("pipe"), 8.0))
	check("a punch costs 5 stamina", is_equal_approx(cost(""), 5.0))
	check("a pistol shot costs no stamina", is_equal_approx(cost("pistol"), 0.0))
	ready_up("pipe")
	var three: Array = []
	for side in [-0.4, 0.0, 0.4]:
		three.append(zombie(SPOT + EAST.rotated(Vector3.UP, side) * 1.2))
	p._attack()
	var hurt: int = three.filter(func(z): return z.hp < 50).size()
	check("a pipe swing reaches two of three zombies", hurt == 2, str(hurt))


func _check_stomp() -> void:
	ready_up("pipe")
	var z := zombie(SPOT + EAST * 1.5)
	z.knock_down()
	p._attack()
	check("a swing does not hurt a downed zombie", z.hp == 50, str(z.hp))
	for weapon in ["", "pipe", "pistol"]:
		ready_up(weapon)
		z = zombie(SPOT + EAST * 1.0)
		z.knock_down()
		var dur: int = int(p.inv.equipped.get("dur", 0))
		p._attack()
		var named: String = weapon if weapon != "" else "fists"
		check("%s: a downed zombie is stomped for 25" % named, z.hp == 25, str(z.hp))
		check("%s: a stomp costs 6 stamina" % named, is_equal_approx(p.stamina, 94.0), str(p.stamina))
		check("%s: a stomp costs no durability or ammo" % named,
			int(p.inv.equipped.get("dur", 0)) == dur and (weapon != "pistol" or p.inv.count_of("ammo_9mm") == 5))
	ready_up("pipe")
	z = zombie(SPOT + EAST * 1.0)
	z.knock_down()
	var up := zombie(SPOT + EAST * 1.2)
	p._attack()
	check("a standing zombie is hit before a downed one is stomped", up.hp < 50 and z.hp == 50)


func _check_shove() -> void:
	ready_up("pipe")
	var east := zombie(SPOT + EAST * 0.8)
	var west := zombie(SPOT - EAST * 1.2)
	p._attack()
	check("a pressed zombie makes the player shove all around",
		(east._stagger_t > 0.0 or east.downed) and (west._stagger_t > 0.0 or west.downed))
	check("a shove does no damage", east.hp == 50 and west.hp == 50)
	check("a shove costs 12 stamina", is_equal_approx(p.stamina, 88.0), str(p.stamina))
	check("a shove recovers in half a second", is_equal_approx(p._attack_cd, 0.5), str(p._attack_cd))
	east.get_up()
	p._attack()
	check("the next attack swings while the shove cools down", east.hp < 50)


func _check_tired() -> void:
	ready_up("pipe")
	p.stamina = 4.0
	p._attack()
	check("a swing without the stamina still happens and leaves you out of breath",
		p.stamina == 0.0 and p.exhausted)
	ready_up("pipe")
	p.exhausted = true
	p.stamina = 10.0
	var z := zombie(SPOT + EAST * 0.8)
	p._attack()
	check("out of breath there is no shove", z._stagger_t == 0.0)
	check("out of breath a swing still hurts", z.hp < 50)
	var st: Dictionary = p.weapon_stats()
	check("out of breath a swing takes 1.5 times longer", is_equal_approx(p._attack_cd, float(st["cooldown"]) * 1.5), str(p._attack_cd))
	var slow: float = p._move_speed()
	p.exhausted = false
	check("out of breath you move at 0.8 speed", is_equal_approx(slow, p._move_speed() * 0.8))


func _end() -> void:
	print("---- fight unit done: ", fails, " failure(s) ----")
	quit(1 if fails > 0 else 0)
