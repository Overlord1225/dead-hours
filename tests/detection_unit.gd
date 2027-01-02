extends SceneTree
## Headless zombie detection test: sight stopped by walls and shortened at night, searching, and noise through walls.
## Run: godot --headless --fixed-fps 60 --path <project> --script res://tests/detection_unit.gd

const SPOT := Vector3(30, 0, 14)  # open ground on the lab map
const EAST := Vector3(1, 0, 0)
const Senses := preload("res://scripts/senses.gd")
const Rules := preload("res://scripts/server_rules.gd")
const Config := preload("res://scripts/server_config.gd")

var fails := 0
var world
var p
var net
var state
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


func wall(at: Vector3, height := 2.4) -> Node3D:
	var w = load("res://scripts/wall.gd").new()
	w.size = Vector3(0.3, height, 6.0)
	w.position = at + Vector3(0, height * 0.5, 0)
	world.add_child(w)
	return w


## A zombie that faces east and does not think until told to.
func zombie(at: Vector3) -> Node3D:
	var z = load("res://scripts/zombie.gd").new()
	made += 1
	z.name = "Sense%d" % made
	z.position = at
	z.rotation.y = PI * 0.5
	world.entities.add_child(z)
	z.set_physics_process(false)
	z.add_to_group("zombies")
	return z


func clear_zombies() -> void:
	for z in get_nodes_in_group("zombies"):
		z.free()


## Whether a zombie at SPOT sees the player put `d` metres east of it.
func sees_at(d: float) -> bool:
	p.position = SPOT + EAST * d
	await frames(2)
	var z = zombie(SPOT)
	var out: bool = z._look() != null
	z.free()
	return out


func _run() -> void:
	_pure()
	await process_frame
	root.get_node("/root/SaveSystem").dir = "user://detection_test_saves"  # never touch real saves
	state = root.get_node("/root/GameState")
	state.map_name = "lab"
	net = root.get_node("/root/Net")
	net.pending_load = {}
	net.host(18991, 1, true)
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
	p.set_physics_process(false)
	world._spawn_timer = 1.0e9
	clear_zombies()
	await frames(5)
	world.guard._joined = true  # no safety of one just joined: zombies would leave the player alone
	world.guard.safe = 0.0
	await _sight()
	await _closest()
	await _memory()
	await _noise()
	await _footsteps()
	_end()


func _pure() -> void:
	check("day sight is 14 m and night sight 8 m", Senses.sight_range(1.0, false, 1.0, 1.0) == 14.0 and Senses.sight_range(0.0, false, 1.0, 1.0) == 8.0)
	check("lights show a player from 16 m, sneaking or not", Senses.sight_range(0.0, true, 0.5, 1.0) == 16.0)
	check("seen in the cone, sensed close behind, not behind at range", Senses.notice(10.0, 14.0, 3.5, true) == 1.0
		and Senses.notice(3.0, 14.0, 3.5, false) == 1.0 and Senses.notice(5.0, 14.0, 3.5, false) == 0.0)
	var half := Senses.notice(16.0, 14.0, 3.5, true)
	check("just out of range is half noticed, far out not at all", half > 0.0 and half < 1.0 and Senses.notice(19.0, 14.0, 3.5, true) == 0.0, str(half))
	check("a wall halves how far a noise carries", Senses.hears(9.0, 10.0, 1.0, false) and not Senses.hears(9.0, 10.0, 1.0, true)
		and Senses.hears(4.0, 10.0, 1.0, true))
	check("the settings are Normal unless said", Rules.sanitize({})["sight"] == "normal" and Rules.sanitize({"memory": "HIGH"})["memory"] == "high"
		and Rules.sanitize({"hearing": "deaf"})["hearing"] == "normal")
	var r := Config.parse("[server]\nsight=low\nhearing=\"high\"\nmemory=never\n")
	check("the settings file sets them", r["config"]["sight"] == "low" and r["config"]["hearing"] == "high"
		and r["config"]["memory"] == "normal" and r["errors"].size() == 1, str(r["errors"]))


func _sight() -> void:
	state.time = 12.0
	check("seen at 12 m by day", await sees_at(12.0))
	state.time = 0.0
	check("not seen at 12 m by night", not await sees_at(12.0))
	check("seen at 7 m by night", await sees_at(7.0))
	net.rules["sight"] = "low"
	check("low sight sees less far", not await sees_at(7.0))
	net.rules["sight"] = "normal"
	state.time = 12.0

	var w = wall(SPOT + EAST * 4.0)
	check("a wall blocks sight", not await sees_at(8.0))
	w.free()
	w = wall(SPOT + EAST * 1.5, 1.0)
	check("seen over something low", await sees_at(2.5))
	w.free()
	w = wall(SPOT + EAST * 0.5)
	check("a wall blocks the close sense too", not await sees_at(1.0))

	# The player is within reach, behind a thin wall: no bite.
	p.position = SPOT + EAST * 0.9
	var z = zombie(SPOT)
	z.set_physics_process(true)
	p.invulnerable = false
	var health: float = p.health
	await frames(90)
	check("no bite through a wall", p.health == health, "%s -> %s" % [health, p.health])
	p.invulnerable = true
	z.free()
	w.free()


## A zombie looking at a far player takes a nearer one behind it, unless a wall or the guard protects that one.
func _closest() -> void:
	state.time = 12.0
	var near = load("res://scenes/player.tscn").instantiate()
	near.name = "999"
	near.position = SPOT - EAST * 4.5
	world.entities.add_child(near)
	p.position = SPOT + EAST * 8.0
	await frames(2)
	var z = zombie(SPOT)
	world.guard._heard[999] = Time.get_ticks_msec()  # heard from, so not guarded
	world.guard._until.erase(999)
	check("a nearer player behind it is the target", z._look() == near)
	var w = wall(SPOT - EAST * 2.0)
	await frames(2)
	world.guard._heard[999] = Time.get_ticks_msec()
	check("not through a wall", z._look() == p)
	w.free()
	await frames(2)
	world.guard._heard.erase(999)
	check("not while the nearer one is guarded", z._look() == p)
	z.free()
	near.free()


func _memory() -> void:
	p.position = SPOT + EAST * 6.0
	await frames(2)
	var z = zombie(SPOT)
	z.set_physics_process(true)
	await frames(30)
	check("the player is noticed", p.notice == 1.0, str(p.notice))
	var seen_at: Vector3 = p.position
	p.position = SPOT + Vector3(0, 0, 40)  # gone from sight, far off
	await frames(20)
	check("it walks to where it last saw the player", z._after_sight and z._investigate.distance_to(seen_at) < 0.1, str(z._investigate))
	for i in 600:
		await physics_frame
		if z._search_t > 0.0:
			break
	check("it gets there and searches", z._search_t > 7.0 and z.position.distance_to(seen_at) < 2.0, "%s %s" % [z._search_t, z.position])
	await frames(120)
	check("notice falls during the search", p.notice > 0.0 and p.notice < 0.75, str(p.notice))
	await frames(420)
	check("it gives up after 8 s", z._search_t <= 0.0 and z._hunted == "" and p.notice == 0.0, "%s %s" % [z._search_t, p.notice])
	net.rules["memory"] = "high"
	check("high memory searches longer", z._search_seconds() == 16.0)
	net.rules["memory"] = "normal"
	z.free()


func _noise() -> void:
	p.position = SPOT + Vector3(0, 0, 40)
	var z = zombie(SPOT)
	await frames(2)
	world.noise(SPOT + EAST * 8.0, 10.0)
	check("a noise in the open is heard", z._investigate_t > 0.0)
	z._investigate_t = 0.0
	var w = wall(SPOT + EAST * 4.0)
	await frames(2)
	world.noise(SPOT + EAST * 8.0, 10.0)
	check("not through a wall at that distance", z._investigate_t == 0.0)
	world.noise(SPOT + EAST * 8.0, 20.0)
	check("a loud one gets through", z._investigate_t > 0.0)
	z._investigate_t = 0.0
	w.free()
	await frames(2)
	net.rules["hearing"] = "low"
	world.noise(SPOT + EAST * 8.0, 10.0)
	check("low hearing misses it", z._investigate_t == 0.0)
	net.rules["hearing"] = "normal"
	z.free()


func _footsteps() -> void:
	p.position = SPOT + EAST * 3.0
	var z = zombie(SPOT)
	await frames(2)
	for e in [["crouching is silent", true, 3.0, false], ["walking is heard at 3 m", false, 3.0, true],
			["walking is not heard at 5 m", false, 5.0, false]]:
		p.position = SPOT + EAST * float(e[2])
		p.crouching = e[1]
		p._moving = true
		p.sprinting = false
		p._sprint_noise_t = 0.0
		z._investigate_t = 0.0
		p._tick_steps(0.1)
		check(e[0], (z._investigate_t > 0.0) == e[3])
	p._moving = false
	p.crouching = false
	z.free()


func _end() -> void:
	print("%d failures" % fails)
	quit(1 if fails > 0 else 0)
