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
var c  # touch controls
var attack := Vector2.ZERO  # the ATTACK button on screen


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
	root.size = Vector2i(1600, 720)
	root.get_node("/root/GameState").map_name = "lab"
	var net = root.get_node("/root/Net")
	net.pending_load = {}
	root.get_node("/root/Settings").view_yaw = PI / 4.0  # the drags below are for the starting view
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
	p.headshots = false
	p.sure_wear = true
	p.invulnerable = true
	load("res://scripts/combat.gd").leg_chance = 0.0  # no lost legs by luck here; anim_unit.gd checks them
	world._spawn_timer = 1.0e9
	p.position = SPOT
	await frames(120)
	clear_zombies()

	await _check_falling()
	_check_stamina()
	_check_stomp()
	_check_shove()
	_check_tired()
	c = p.controls
	attack = c._attack_pos()
	root.get_node("/root/GameState").time = 12.0
	await _check_melee_stance()
	await _check_mouse_and_space()
	await _check_lock()
	await _check_camera()
	await _check_bag()
	await _check_poses()
	await _check_magazines()
	await _check_settling()
	_check_falloff()
	_check_filipino()
	await _check_downed_seen()
	await _check_arms()
	await _check_corpses()
	await _check_disposal()
	await _check_roaming()
	await _check_pinned()
	await _check_stones()  # last: the zombies' looks follow from how many were made before
	_end()


## How far east (+x) the outstretched arms of a zombie reach.
func arm_tip(z: Node3D) -> float:
	var far := -INF
	for arm in [z._model._arm_l, z._model._arm_r]:
		for dx in [-0.075, 0.075]:
			for dz in [-0.075, 0.075]:
				far = maxf(far, (arm.global_transform * Vector3(dx, -0.62, dz)).x)
	return far


## Zombies' arms come down against a wall or a shut door and do not go through it.
func _check_arms() -> void:
	clear_zombies()
	p.position = SPOT
	var at := SPOT + Vector3(0, 0, 5)
	var z := zombie(at)
	z.rotation.y = PI * 0.5
	await frames(30)
	var open := arm_tip(z) - at.x
	check("a zombie in the open holds its arms out", open > 0.55, str(open))
	for gap in [0.36, 0.5]:  # touching it, and a step short
		var w := wall(at + Vector3(gap + 0.15, 0, 0))
		await frames(30)
		var reach := arm_tip(z) - at.x
		check("arms stop short of a wall %.2f m ahead" % gap, z.visible and reach <= gap, str(reach))
		w.free()
	await frames(60)
	check("arms go back out once the wall is gone", arm_tip(z) - at.x > 0.55)
	var door = load("res://scripts/door.gd").new()
	door.position = at + Vector3(0.45, 0, 0)
	door.rotation.y = PI * 0.5
	world.add_child(door)
	await frames(30)
	check("arms stop short of a shut door", arm_tip(z) - at.x < 0.45, str(arm_tip(z) - at.x))
	door.free()
	clear_zombies()


## A downed zombie must not look like a death: it stays in sight, tinted and twitching.
func _check_downed_seen() -> void:
	var gs = root.get_node("/root/GameState")
	var time_was: float = gs.time
	clear_zombies()
	p.aiming = false
	p.position = SPOT
	gs.time = 23.0
	var z := zombie(SPOT + EAST * 10.5)
	await frames(5)
	var torso: MeshInstance3D = z._model._torso
	var first: StandardMaterial3D = torso.material_override
	z.knock_down()
	await frames(5)
	check("a downed zombie in sight is seen", z.visible)
	check("it is marked and tinted", z._model.downed and torso.material_override.albedo_color != first.albedo_color)
	var low := INF
	var high := -INF
	for i in 30:
		await physics_frame
		low = minf(low, z._model._leg_l.rotation.x)
		high = maxf(high, z._model._leg_l.rotation.x)
	check("a downed zombie twitches", high - low > 0.02, str(high - low))
	p.position = SPOT - EAST * 2.5  # 13 m: past the 12.5 m at which a seen zombie is lost at night
	await frames(5)
	check("once seen it stays in sight while down, past the night limit", z.visible)
	z.get_up()
	await frames(60)
	check("and for a while after it got up", z.visible)
	check("up again it has its own colour", not z._model.downed and torso.material_override == first)
	await frames(90)
	check("then the night hides it", not z.visible)
	z.knock_down()
	await frames(5)
	check("a zombie never seen stays hidden when knocked down", not z.visible)
	z.free()
	p.position = SPOT
	z = zombie(SPOT + EAST * 3.0)
	z.knock_down()
	await frames(5)
	z.position.y = 3.0
	await frames(5)
	check("a downed zombie on another floor is hidden", not z.visible)
	z.free()
	gs.time = time_was


## A killed zombie leaves a body that rots, sickens whoever stays by it, and is saved.
func _check_corpses() -> void:
	var gs = root.get_node("/root/GameState")
	var Corpse = load("res://scripts/corpse.gd")
	clear_zombies()
	for cid in world.corpses.keys():
		world._remove_corpse(cid)
	p.position = SPOT
	p.sick = 0.0
	p._corpse_t = 0.0
	var z := zombie(SPOT + EAST * 1.0)
	z.damage(60)
	z.damage(60)
	await frames(3)
	check("a killed zombie leaves one body", world.corpses.size() == 1 and get_nodes_in_group("corpses").size() == 1)
	var body: Node3D = get_nodes_in_group("corpses")[0]
	await frames(160)
	check("the body lies down and is no zombie", body._model.rotation.x < -1.5 and not body.is_in_group("zombies")
		and body.find_children("*", "CollisionShape3D", true, false).is_empty())
	var leg: float = body._model._leg_l.rotation.x
	var colour: Color = body._model._torso.material_override.albedo_color
	await frames(60)
	check("the body never twitches", body._model._leg_l.rotation.x == leg)
	p._corpse_t = 0.0
	p._tick_corpses(19.0)
	check("19 s by a fresh body is not enough", p.sick == 0.0)
	p.position = SPOT - EAST * 0.5  # 1.5 m away
	p._tick_corpses(5.0)
	check("the time wears off away from it", is_equal_approx(p._corpse_t, 14.0), str(p._corpse_t))
	p.position = SPOT
	p._tick_corpses(6.0)
	check("20 s by a body in total makes you sick", p.sick > 0.0)
	p.sick = 0.0
	var day_was: int = gs.day
	gs.day += 1
	await frames(3)
	check("after a day the body rots and changes colour",
		body.is_rotten() and body._model._torso.material_override.albedo_color != colour)
	p.position = SPOT - EAST * 0.8  # 1.8 m away
	p._corpse_t = 0.0
	p._tick_corpses(10.0)
	check("a rotting body sickens in half the time and from 2 m", p.sick > 0.0)
	p.sick = 0.0
	p.position = SPOT
	var saved: Dictionary = JSON.parse_string(JSON.stringify(world._save_data()))
	var born: float = world.corpses.values()[0]["born"]
	var time_was: float = gs.time
	world._load_save(saved)
	check("bodies are saved", world.corpses.size() == 1 and is_equal_approx(world.corpses.values()[0]["born"], born)
		and world.corpses.values()[0]["pos"].distance_to(body.position) < 0.01)
	gs.day = day_was + 3
	gs.time = time_was
	world._world_tick()
	await frames(3)
	check("after 3 days nothing is left", world.corpses.is_empty() and get_nodes_in_group("corpses").is_empty())
	gs.day = day_was
	for i in Corpse.MAX + 1:
		world.add_corpse("Body%d" % i, SPOT + EAST * 5.0, 0.0)
	var names: Array = world.corpses.values().map(func(b): return b["name"])
	check("no more than 40 bodies, the oldest goes first", names.size() == 40 and not names.has("Body0"))
	for cid in world.corpses.keys():
		world._remove_corpse(cid)


## A new body at `at` with the player beside it holding `items`.
func body_at(at: Vector3, items: Array) -> Node3D:
	for cid in world.corpses.keys():
		world._remove_corpse(cid)
	await frames(2)
	p._stop_dispose()
	p.inv.clear()
	p.inv.equipped = {}
	for id in items:
		p.inv.add(id, 1)
	p.position = at + Vector3(1.0, 0, 0)
	p.rotation.y = -PI / 2.0  # facing the body: USE only takes what is in front
	p.stamina = 100.0
	p.exhausted = false
	world.add_corpse("Gone", at, 0.0)
	await frames(2)
	var body: Node3D = get_nodes_in_group("corpses")[0]
	body.searched = true  # its pockets are tools/item_shots.gd's business: USE burns or buries it from the first press
	return body


## Bodies can be burned with matches, which is heard, or buried with a shovel, which is not.
func _check_disposal() -> void:
	var at := SPOT + EAST * 2.0
	world.open_container("c_55_35_0", "kitchen")  # a map container's id: never taken for a body's pockets
	check("a map container still fills when opened", world.container_state.has("c_55_35_0"))
	p.hud.toggle_panel(false)
	var body: Node3D = await body_at(at, ["matches"])
	body.searched = false
	check("a new body is searched before it is burned", body.wants(p) and body.verb(p) == "SEARCH")
	body = await body_at(at, [])
	body.searched = false
	check("a body can be searched with empty hands", body.wants(p) and body.verb(p) == "SEARCH")
	world._empty_seen[body.pockets()] = true
	check("a searched body offers nothing to empty hands", not body.wants(p))

	body = await body_at(at, ["matches"])
	var z := zombie(at + EAST * 15.0)
	check("matches burn it", body.wants(p) and body.verb(p) == "BURN" and p._near == body, str(p._near))
	body.interact(p)
	await frames(270)
	check("burning removes it in a few seconds and uses a match", world.corpses.is_empty() and p.inv.count_of("matches") == 0)
	check("there is a fire, and a zombie 15 m away hears it", not get_nodes_in_group("fires").is_empty() and z._investigate_t > 0.0)
	z.free()

	body = await body_at(at, ["shovel"])
	z = zombie(at + EAST * 6.0)
	var db = root.get_node("/root/ItemDB")
	var dur: int = db.dur_now(int(p.inv.stacks[0]["dur"]))
	check("a shovel buries it", body.verb(p) == "BURY")
	body.interact(p)
	await frames(300)
	check("burying takes longer", world.corpses.size() == 1)
	await frames(330)
	check("then it is gone, the shovel worn and the digger tired", world.corpses.is_empty()
		and db.dur_now(int(p.inv.stacks[0]["dur"])) == dur - 4 and p.stamina < 100.0)
	check("burying is silent", z._investigate_t <= 0.0)
	z.free()

	body = await body_at(at, ["matches", "shovel"])
	var burns: String = body.prompt()
	p.inv.equipped = p.inv.stacks.filter(func(s): return s["id"] == "shovel")[0]
	check("with both, the hand chooses and the prompt says how", burns.begins_with("Burn") and burns.contains("shovel")
		and body.verb(p) == "BURY" and body.prompt().begins_with("Bury"))
	p.position = at + EAST * 10.0
	p.report_state()
	world.request_dispose(body.cid, "burn")
	check("the host refuses from far away", world.corpses.size() == 1)
	p.position = at + EAST
	p.inv.clear()
	p.report_state()
	world.request_dispose(body.cid, "burn")
	check("and without the tool", world.corpses.size() == 1)

	var rect := Rect2()
	for chunk in world._chunks.values():
		for r in chunk.get_meta("rects"):
			rect = r
	var middle := Vector3(rect.get_center().x, 0.0, rect.get_center().y)
	body = await body_at(middle, ["shovel"])
	p.report_state()
	world.request_dispose(body.cid, "bury")
	body.interact(p)
	check("no burying indoors", not world.can_bury(middle) and world.corpses.size() == 1 and p._body == null)
	check("nor upstairs", not world.can_bury(at + Vector3(0, 2.8, 0)))
	for cid in world.corpses.keys():
		world._remove_corpse(cid)


func _check_falling() -> void:
	var z := zombie(SPOT + EAST * 3.0)
	z.strike(10, 1.0)
	check("a hit takes hp and can knock down", z.hp == 90 and z.downed, "hp=%d" % z.hp)
	z.free()
	z = zombie(SPOT + EAST * 3.0)
	z.strike(10, 0.0)
	check("a hit with no chance does not knock down", z.hp == 90 and not z.downed)
	z.strike(110, 1.0)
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
func ready_up(weapon: String = "", count: int = 1) -> void:
	clear_zombies()
	p._cancel_reload()
	p.profession = ""
	p.skills.reset()
	p._apply_modifiers()
	p.inv.clear()
	p.inv.equipped = {}
	if weapon != "":
		p.inv.add(weapon, count)
		p.inv.equipped = p.inv.stacks[0]
		if weapon == "pistol":
			p.inv.equipped["dur"] = root.get_node("/root/ItemDB").with_loaded(int(p.inv.equipped["dur"]), 5)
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
	var hurt: int = three.filter(func(z): return z.hp < 100).size()
	check("a pipe swing reaches two of three zombies", hurt == 2, str(hurt))


func _check_stomp() -> void:
	ready_up("pipe")
	var z := zombie(SPOT + EAST * 1.5)
	z.knock_down()
	p._attack()
	check("a swing does not hurt a downed zombie", z.hp == 100, str(z.hp))
	for weapon in ["", "pipe", "pistol"]:
		ready_up(weapon)
		z = zombie(SPOT + EAST * 1.0)
		z.knock_down()
		var dur: int = int(p.inv.equipped.get("dur", 0))
		p._attack()
		var named: String = weapon if weapon != "" else "fists"
		check("%s: a downed zombie is stomped for 25" % named, z.hp == 75, str(z.hp))
		check("%s: a stomp costs 6 stamina" % named, is_equal_approx(p.stamina, 94.0), str(p.stamina))
		check("%s: a stomp costs no durability or ammo" % named, int(p.inv.equipped.get("dur", 0)) == dur)
	ready_up("pipe")
	z = zombie(SPOT + EAST * 1.0)
	z.knock_down()
	var up := zombie(SPOT + EAST * 1.2)
	p._attack()
	check("a standing zombie is hit before a downed one is stomped", up.hp < 100 and z.hp == 100)


func _check_shove() -> void:
	ready_up("pipe")
	var east := zombie(SPOT + EAST * 0.8)
	var west := zombie(SPOT - EAST * 1.2)
	p._attack()
	check("a pressed zombie makes the player shove all around",
		(east._stagger_t > 0.0 or east.downed) and (west._stagger_t > 0.0 or west.downed))
	check("a shove does no damage", east.hp == 100 and west.hp == 100)
	check("a shove costs 12 stamina", is_equal_approx(p.stamina, 88.0), str(p.stamina))
	check("a shove recovers in half a second", is_equal_approx(p._attack_cd, 0.5), str(p._attack_cd))
	east.get_up()
	p._attack()
	check("the next attack swings while the shove cools down", east.hp < 100)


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
	check("out of breath a swing still hurts", z.hp < 100)
	var st: Dictionary = p.weapon_stats()
	check("out of breath a swing takes 1.5 times longer", is_equal_approx(p._attack_cd, float(st["cooldown"]) * 1.5), str(p._attack_cd))
	var slow: float = p._move_speed()
	p.exhausted = false
	check("out of breath you move at 0.8 speed", is_equal_approx(slow, p._move_speed() * 0.8))


func touch(i: int, pos: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = i
	e.position = pos
	e.pressed = down
	Input.parse_input_event(e)


func drag(i: int, pos: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = i
	e.position = pos
	Input.parse_input_event(e)


func mouse_move(pos: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = pos
	e.global_position = pos
	Input.parse_input_event(e)


func mouse_button(pos: Vector2, button: MouseButton, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = button
	e.position = pos
	e.global_position = pos
	e.pressed = down
	Input.parse_input_event(e)


func key(code: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = down
	Input.parse_input_event(e)


## The screen direction of a flat world direction.
func screen_of(dir: Vector3) -> Vector2:
	var v := dir.rotated(Vector3.UP, -PI / 4.0)
	return Vector2(v.x, v.z).normalized()


## The drag in pixels that puts the crosshair `dist` m out with a weapon reaching `reach`.
func pixels_for(dist: float, reach: float) -> float:
	return 24.0 + dist / reach * 106.0


## Moves the thumb that is on ATTACK.
func steer(dir: Vector3, pixels: float = 130.0) -> void:
	drag(0, attack + screen_of(dir) * pixels)


func hold(dir: Vector3, pixels: float = 130.0) -> void:
	touch(0, attack, true)
	steer(dir, pixels)


## Lifts the thumb and sets up a rested fighter with `weapon`, with the camera at rest.
func rest_with(weapon: String = "", count: int = 1) -> void:
	touch(0, attack, false)
	await frames(2)
	ready_up(weapon, count)
	p.mouse_aim = false
	p.aiming = false
	await frames(2)


## Rounds in the gun in hand.
func ammo() -> int:
	return root.get_node("/root/ItemDB").loaded(int(p.inv.equipped["dur"]))


## Frames until a round is spent, -1 if none within `limit`.
func frames_to_shot(limit: int) -> int:
	var had := ammo()
	for i in limit:
		await physics_frame
		if ammo() < had:
			return i + 1
	return -1


func _check_melee_stance() -> void:
	await rest_with("")
	var z := zombie(SPOT + EAST * 3.0)
	hold(EAST)
	await frames(60)
	check("dragged at a zombie out of reach nothing happens", z.hp == 100 and p.readying and not p.on_target and p.stamina == 100.0)
	z.position = SPOT + EAST * 1.2
	z.hp = 1000
	var hits := 0
	var last: int = z.hp
	for i in 120:
		await physics_frame
		z.get_up()
		if z.hp < last:
			hits += 1
		last = z.hp
	check("a zombie in reach is hurt again and again while held", hits > 1 and p.on_target, str(hits))
	z.free()

	# Walking away while the thumb points back at it.
	await rest_with("")
	hold(EAST)
	touch(1, Vector2(300, 500), true)
	drag(1, Vector2(300, 500) + screen_of(-EAST) * c._radius() * 1.5)
	c.sprint_held = true  # RUN is on
	await frames(40)
	var walk: float = p.SPEED * (1.0 + 0.06 * p.skills.lvl("fitness")) * p._mod("run_speed")
	check("in the stance you walk at the stance speed", absf(p.velocity.length() - walk * load("res://scripts/combat.gd").STANCE_SPEED) < 0.01, str(p.velocity.length()))
	check("and keep facing the aim while walking away", absf(angle_difference(p.rotation.y, PI * 0.5)) < 0.05, str(p.rotation.y))
	check("RUN does not run in the stance", c.sprint_held and not p.sprinting and p.stamina == 100.0, str(p.stamina))
	c.sprint_held = false
	touch(1, Vector2(300, 500), false)
	touch(0, attack, false)
	await frames(3)


func _check_mouse_and_space() -> void:
	await rest_with("pipe")
	var z := zombie(SPOT + EAST * 1.2)
	var at: Vector2 = p.cam.unproject_position(z.position + Vector3(0, 1.0, 0))
	mouse_move(at)
	mouse_button(at, MOUSE_BUTTON_RIGHT, true)
	await frames(40)
	check("the right button takes the stance and does not attack", p.readying and z.hp == 100, str(z.hp))
	mouse_button(at, MOUSE_BUTTON_LEFT, true)
	await frames(5)
	check("the left button attacks in the stance", z.hp < 100)
	mouse_button(at, MOUSE_BUTTON_LEFT, false)
	mouse_button(at, MOUSE_BUTTON_RIGHT, false)
	await frames(3)
	check("letting go of the right button ends the stance", not p.readying)
	z.free()

	await rest_with("pipe")
	key(KEY_SPACE, true)
	await frames(200)
	check("space shoves once, also held down", is_equal_approx(p._shove_cd, 2.5 - 200.0 / 60.0) or p._shove_cd < 0.0, str(p._shove_cd))
	key(KEY_SPACE, false)
	await frames(3)
	ready_up("pipe")
	key(KEY_SPACE, true)
	await frames(10)
	check("a press of space shoves", p._shove_cd > 2.0, str(p._shove_cd))
	key(KEY_SPACE, false)
	await frames(3)


## With no one to go after, a zombie ambles some way off.
func _check_roaming() -> void:
	await rest_with()
	p.position = SPOT + EAST * 40.0  # out of its sight, near enough that it is awake
	var pack: Array = []
	for i in 4:
		pack.append(zombie(SPOT + Vector3(0, 0, i * 2.0)))
	var from: Array = pack.map(func(z): return z.position)
	for z in pack:
		z.set_physics_process(true)
	var far := 0.0
	for i in 20 * 60:
		await physics_frame
		for k in pack.size():
			far = maxf(far, pack[k].position.distance_to(from[k]))
	check("zombies roam more than a few metres from where they stood", far > 5.0, str(far))
	clear_zombies()
	p.position = SPOT


## A stomped zombie stays down, and claws at the legs of whoever stands over it.
func _check_pinned() -> void:
	await rest_with()
	var z := zombie(SPOT + EAST * 0.9)
	z.hp = 100000
	z.set_physics_process(true)
	z.knock_down()
	p.invulnerable = false
	p.inv.worn.clear()
	p.health = p.max_health
	p.wounds.clear()
	var hurt := false
	var stood := false
	for i in 12 * 60:
		if i % 60 == 0:
			z.strike(1, 0.0)
		await physics_frame
		stood = stood or not z.downed
		p._fall_t = 0.0
	hurt = p.health < p.max_health
	check("stomped again and again it stays down", not stood)
	check("and gets at the legs", hurt and p.wounds.all(func(w): return w["part"] == "legs" and w["type"] != "laceration"),
		"%s %s" % [p.health, p.wounds])
	await frames(6 * 60)
	check("left alone it gets up", not z.downed)
	p.invulnerable = true
	p.wounds.clear()
	p.clear_infection()
	p.health = p.max_health
	z.free()


## A stone in hand is only thrown, and not by itself while a zombie is close.
func _check_stones() -> void:
	await rest_with("stone", 3)
	check("a stone is a thrown weapon", root.get_node("/root/ItemDB").is_weapon("stone") and p.weapon_stats()["class"] == "throw")
	var z := zombie(SPOT + EAST * 1.2)
	z.hp = 1000
	await frames(2)
	hold(EAST, pixels_for(1.2, 8.0))
	await frames(60)
	check("up close the hand goes to fists and nothing is thrown", p.inv.equipped.is_empty() and p.inv.count_of("stone") == 3, str(p.inv.equipped))
	z.free()
	touch(0, attack, false)
	await frames(90)
	check("the stones come back with nothing near", p.inv.equipped.get("id", "") == "stone", str(p.inv.equipped))
	z = zombie(SPOT + EAST * 1.2)
	z.hp = 1000
	await frames(90)
	p.equip_stack(p.inv.stacks.filter(func(s): return s["id"] == "stone")[0])  # picked by hand
	await frames(30)
	check("stones picked by hand stay", p.inv.equipped.get("id", "") == "stone", str(p.inv.equipped))
	z.free()
	await rest_with("stone", 1)
	p.inv.add("bat", 1)
	var tool: Dictionary = p.inv.stacks.filter(func(s): return s["id"] == "bat")[0]
	p.equip_stack(tool)
	await frames(5)
	p.equip_stack(p.inv.stacks.filter(func(s): return s["id"] == "stone")[0])
	z = zombie(SPOT + EAST * 1.8)
	await frames(30)
	check("the swap takes the last melee weapon", is_same(p.inv.equipped, tool), str(p.inv.equipped))
	z.position = SPOT + EAST * 2.5
	z.set_physics_process(false)
	await frames(30)
	check("and stays until no zombie is within 3 m", is_same(p.inv.equipped, tool), str(p.inv.equipped))
	z.free()
	# Bare hands hold off only the zombie that was hit.
	await rest_with()
	p.invulnerable = false
	var took: Array = []
	for by in ["hit_one", "another"]:
		p._guards = {"hit_one": 1.0}
		p.health = p.max_health
		p.take_damage(10.0, true, "torso", by)
		took.append(p.max_health - p.health)
	p.invulnerable = true
	check("a bite of another zombie is not held off", took[0] < took[1] * 0.2, str(took))
	await rest_with("stone", 2)
	z = zombie(SPOT + EAST * 5.0)
	z.hp = 1000
	await frames(2)
	hold(EAST, pixels_for(5.0, 8.0))
	await frames(40)
	check("farther off it is thrown and lost", p.inv.count_of("stone") == 1 and not p.inv.equipped.is_empty(), str(p.inv.stacks))
	z.get_up()  # a stone may have floored it, and one down is not aimed at
	await frames(90)
	check("the last one thrown leaves the hand empty", p.inv.count_of("stone") == 0 and p.inv.equipped.is_empty())
	z.free()


func _check_lock() -> void:
	await rest_with("pistol")
	hold(EAST, 130.0)
	await frames(3)
	check("a full drag puts the crosshair at 14 m", absf(p.crosshair.length() - 14.0) < 0.1, str(p.crosshair))
	steer(EAST, 77.0)
	await frames(3)
	check("half the drag puts it at 7 m", absf(p.crosshair.length() - 7.0) < 0.1, str(p.crosshair))
	await frames(120)
	check("aiming at empty ground spends no round", ammo() == 5 and p.locked == null)

	await rest_with("pistol")
	var z := zombie(SPOT + EAST.rotated(Vector3.UP, 0.1) * 5.0)
	z.hp = 1000
	await frames(2)
	hold(EAST, pixels_for(5.0, 14.0))
	var n: int = await frames_to_shot(60)
	check("the crosshair on a zombie locks it", p.locked == z)
	check("the aim points at the locked zombie", p.aim_dir.angle_to((z.position - p.position).normalized()) < deg_to_rad(1.0))
	check("the first shot comes 0.35 s after the lock", n >= 21 and n <= 25, str(n))
	z.free()
	await frames(3)
	check("a removed zombie ends the lock", p.locked == null)

	await rest_with("pistol")
	var near := zombie(SPOT + EAST * 4.0)
	var far := zombie(SPOT + EAST * 9.0)
	await frames(2)
	hold(EAST, pixels_for(9.0, 14.0))
	await frames(5)
	check("the zombie under the crosshair is chosen, not the nearest", p.locked == far)
	near.free()
	far.free()

	await rest_with("pistol")
	var three: Array = []
	for a in [-0.7, 0.0, 0.7]:
		three.append(zombie(SPOT + EAST.rotated(Vector3.UP, a) * 6.0))
	await frames(2)
	hold(EAST.rotated(Vector3.UP, -0.7), pixels_for(6.0, 14.0))
	for a in [-0.7, 0.0, 0.7]:
		steer(EAST.rotated(Vector3.UP, a), pixels_for(6.0, 14.0))
		await frames(6)
	check("sweeping across three zombies spends nothing", ammo() == 5, str(ammo()))
	for t in three:
		t.free()

	await rest_with("pistol")
	var off := zombie(SPOT + EAST.rotated(Vector3.UP, 1.3) * 6.0)  # well off the drag, and off the crosshair
	await frames(2)
	hold(EAST, pixels_for(6.0, 14.0))
	p._attack_cd = 100.0
	await frames(5)
	check("a zombie away from the aim is not taken", p.locked == null)
	steer(EAST.rotated(Vector3.UP, 0.9), pixels_for(6.0, 14.0))
	await frames(5)
	check("dragging towards it takes it", p.locked == off)
	steer(EAST.rotated(Vector3.UP, -1.3), pixels_for(6.0, 14.0))
	await frames(5)
	check("dragging away takes the lock off", p.locked == null)
	off.free()

	await rest_with("pistol")
	var first := zombie(SPOT + EAST * 6.0)
	first.hp = 1000
	await frames(2)
	hold(EAST, pixels_for(6.0, 14.0))
	p._attack_cd = 100.0  # no shot yet: one may knock the zombie down by luck, and the lock rightly leaves it
	await frames(30)
	var other := zombie(SPOT + EAST * 6.0)
	other.hp = 1000
	first.position = SPOT + EAST * 2.0
	await frames(5)
	check("the lock stays while the thumb rests", p.locked == first)
	# A step aside, so that only the other one is near the crosshair.
	other.position = SPOT + EAST.rotated(Vector3.UP, 0.6) * 6.0
	steer(EAST.rotated(Vector3.UP, 0.6), pixels_for(6.0, 14.0))
	await frames(2)
	var had := ammo()
	check("moving the crosshair onto another locks that one", p.locked == other)
	p._attack_cd = 0.0
	await frames(15)
	check("and its first shot waits again", ammo() == had, "%d %d" % [had, ammo()])
	await frames(15)
	check("then it comes", ammo() < had)
	first.free()
	other.free()

	await rest_with("pistol")
	z = zombie(SPOT + EAST * 4.0)
	var w := wall(SPOT + EAST * 2.0)
	await frames(2)
	hold(EAST, pixels_for(4.0, 14.0))
	await frames(30)
	check("a zombie behind a wall is not locked", p.locked == null)
	w.free()
	await frames(3)
	check("without the wall it is", p.locked == z)
	z.position.y = 3.0
	await frames(3)
	check("a zombie upstairs is not locked", p.locked == null)
	z.position.y = 0.0
	await frames(3)
	z.knock_down()
	await frames(3)
	check("a downed zombie is not locked", p.locked == null)
	z.get_up()
	await frames(3)
	z.set_process(false)
	z.visible = false
	await frames(3)
	check("a zombie you cannot see is not locked", p.locked == null)
	z.free()
	touch(0, attack, false)
	await frames(3)


func _on_screen(at: Vector3) -> bool:
	return Rect2(Vector2.ZERO, root.get_visible_rect().size).has_point(p.cam.unproject_position(at))


## Runs `n` frames: true when the character stayed on screen, and the largest camera step.
func watch(n: int) -> Array:
	var inside := true
	var step := 0.0
	var last: Vector3 = p.cam.global_position
	for i in n:
		await physics_frame
		if not (_on_screen(p.position) and _on_screen(p.position + Vector3(0, 1.8, 0))):
			inside = false
		step = maxf(step, p.cam.global_position.distance_to(last))
		last = p.cam.global_position
	return [inside, step]


func _usual_cam() -> Vector3:
	return p.global_position + p.cam.basis * Vector3(0, 0, p.CAM_DISTANCE)


func _check_camera() -> void:
	await rest_with("rifle")
	await frames(90)
	touch(0, attack, true)
	var zoomed: float = p.CAM_SIZE
	for i in 8:
		steer(Vector3(1, 0, 0).rotated(Vector3.UP, i * PI / 4.0))
		var r: Array = await watch(90)
		check("direction %d: crosshair and character are on screen" % i,
			r[0] and _on_screen(p.position + p.crosshair), str(r))
		zoomed = maxf(zoomed, p.cam.size)
	check("a rifle zooms out a little at most", zoomed > p.CAM_SIZE + 0.5 and zoomed < 18.2, str(zoomed))
	var left := Vector3(-1, 0, 0).rotated(Vector3.UP, PI / 4.0)
	var views: Array = []
	for d in [left, -left]:
		steer(d)
		var from: Vector3 = p.cam.global_position
		var r: Array = await watch(90)
		var total: float = from.distance_to(p.cam.global_position)
		views.append(total)
		check("turning the aim glides", r[0] and r[1] <= total * 0.1 + 0.001, "%s %s" % [r, total])
	check("from left to right the view moves a long way", views[1] > 10.0, str(views))
	var from: Vector3 = p.cam.global_position
	touch(0, attack, false)
	var r: Array = await watch(90)
	check("letting go glides back", r[0] and r[1] <= from.distance_to(_usual_cam()) * 0.1 + 0.001, str(r))
	check("back at the usual view", p.cam.global_position.distance_to(_usual_cam()) < 0.05 and absf(p.cam.size - p.CAM_SIZE) < 0.05)

	await rest_with("rifle")
	var at := Vector2(1100, 200)  # clear of the minimap, which takes clicks
	mouse_move(at)
	mouse_button(at, MOUSE_BUTTON_RIGHT, true)
	await frames(180)
	var still: Array = await watch(60)
	check("with the cursor still the view comes to rest", still[1] < 0.001 and p.cam.global_position.distance_to(_usual_cam()) > 1.0, str(still))
	mouse_button(at, MOUSE_BUTTON_RIGHT, false)
	await frames(3)
	p.mouse_aim = false

	await rest_with("pipe")
	await frames(90)
	hold(EAST)
	await frames(60)
	check("with a pipe the camera does not shift", p.cam.global_position.distance_to(_usual_cam()) < 0.05)

	await rest_with("rifle")
	var dir := EAST
	for i in 8:
		dir = Vector3(1, 0, 0).rotated(Vector3.UP, i * PI / 4.0)
		if p._wall_dist(dir) > 23.0:
			break
	var z := zombie(SPOT + dir * 22.0)
	await frames(3)
	check("22 m away is out of sight", not z.visible)
	hold(dir, pixels_for(22.0, 24.0))
	await frames(5)
	check("aiming the rifle shows and locks a zombie 22 m away", z.visible and p.locked == z, "%s %s %s" % [z.visible, p.locked, p._wall_dist(dir)])
	z.free()
	touch(0, attack, false)
	await frames(3)


func _check_bag() -> void:
	await rest_with("pipe")
	var z := zombie(SPOT + EAST * 1.2)
	z.hp = 1000
	hold(EAST)
	await frames(10)
	p.hud.toggle_panel(true)
	await frames(2)
	var hp: int = z.hp
	await frames(60)
	check("no attack while the bag is open", z.hp == hp and not p.readying)
	p.hud.toggle_panel(false)
	await frames(60)
	check("nor after it closes", z.hp == hp and not p.readying, "%d %d" % [hp, z.hp])
	z.free()
	touch(0, attack, false)
	await frames(3)


## The action of one attack as its kind: 0 swing, 1 shot, 2 stomp, 3 shove, -1 for none.
func acted() -> int:
	var had: int = p.action
	p._attack()
	return p.action % 8 if p.action != had else -1


func _check_poses() -> void:
	await rest_with("pipe")
	hold(EAST)
	await frames(3)
	check("dragging with a pipe is the melee stance", p.stance == 1, str(p.stance))
	touch(0, attack, false)
	await frames(3)
	check("letting go ends the pose", p.stance == 0, str(p.stance))
	await rest_with("pistol")
	hold(EAST)
	await frames(3)
	check("with a pistol it is the gun stance", p.stance == 2, str(p.stance))
	p._stand_down()
	check("standing down ends the pose", p.stance == 0, str(p.stance))
	touch(0, attack, false)
	await frames(3)

	ready_up("pipe")
	var k := acted()
	check("a swing is shown", k == 0 and p._model._act == 0, str(k))
	ready_up("pistol")
	k = acted()
	check("a shot is shown", k == 1, str(k))
	ready_up("pipe")
	var z := zombie(SPOT + EAST * 1.0)
	z.knock_down()
	k = acted()
	check("a stomp is shown", k == 2, str(k))
	ready_up("pipe")
	zombie(SPOT + EAST * 0.8)
	k = acted()
	check("a shove is shown", k == 3, str(k))
	ready_up("pipe")
	k = acted()
	var first: int = p.action
	ready_up("pipe")
	k = acted()
	check("two swings in a row are two actions", k == 0 and p.action == first + 8, "%d %d" % [first, p.action])
	clear_zombies()

	var m = load("res://scripts/character_model.gd").new()
	world.add_child(m)
	m.setup(Color.RED, Color.BLUE)
	m.stance = 1
	await frames(30)
	check("the melee stance bends the right arm up", m._joints[1].rotation.x < -0.8 and m._arm_r.rotation.x < -0.3,
		"%s %s" % [m._arm_r.rotation.x, m._joints[1].rotation.x])
	m.stance = 0
	await frames(30)
	check("and lowers it again", m._arm_r.rotation.x > -0.2, str(m._arm_r.rotation.x))
	m.act(2)
	await frames(9)
	check("a stomp lifts the right leg", m._leg_r.rotation.x < -0.7, str(m._leg_r.rotation.x))
	await frames(15)
	await frames(30)
	check("and it is back after the move", absf(m._leg_r.rotation.x) < 0.1, str(m._leg_r.rotation.x))
	m.free()
	z = zombie(SPOT + EAST * 3.0)
	await frames(30)
	check("zombies keep their raised arms", z._model._arm_r.rotation.x < -1.2 and z._model._arm_l.rotation.x < -1.2)
	z.free()


## Rounds in the bag.
func bag() -> int:
	return p.inv.count_of("ammo_9mm")


func load_gun(rounds: int) -> void:
	p.inv.equipped["dur"] = root.get_node("/root/ItemDB").with_loaded(int(p.inv.equipped["dur"]), rounds)


## One trigger pull east, whatever the cooldown.
func shoot() -> void:
	p._attack_cd = 0.0
	p.aiming = true
	p.aim_dir = EAST
	p._attack()


## A rested fighter with a pistol holding `rounds`, and `spare` in the bag.
func armed(rounds: int, spare: int) -> void:
	await rest_with("pistol")
	load_gun(rounds)
	if spare > 0:
		p.inv.add("ammo_9mm", spare)


func _check_magazines() -> void:
	await rest_with("")
	p.inv.add("pistol", 1)
	p.inv.add("ammo_9mm", 20)
	p.inv.equipped = p.inv.stacks[0]
	await frames(90)
	check("an empty pistol starts reloading by itself", p.reloading and p.reload_part > 0.8 and ammo() == 0 and bag() == 20,
		"%s %s %d %d" % [p.reloading, p.reload_part, ammo(), bag()])
	await frames(12)
	check("12 loaded and 8 in the bag after 1.6 s", ammo() == 12 and bag() == 8 and not p.reloading, "%d %d" % [ammo(), bag()])
	for i in 5:
		shoot()
	check("shots come out of the magazine", ammo() == 7 and bag() == 8, "%d %d" % [ammo(), bag()])
	key(KEY_R, true)
	await frames(2)
	key(KEY_R, false)
	check("R reloads by hand", p.reloading)
	await frames(102)
	check("a part-full magazine keeps its rounds", ammo() == 12 and bag() == 3, "%d %d" % [ammo(), bag()])
	p.start_reload(true)
	check("a full magazine is not reloaded", not p.reloading)
	for i in 12:
		shoot()
	await frames(102)
	check("dry, it reloads with what is left", ammo() == 3 and bag() == 0, "%d %d" % [ammo(), bag()])

	await armed(4, 20)
	p.start_reload(true)
	await frames(45)
	touch(1, Vector2(300, 500), true)
	drag(1, Vector2(300, 500.0 - c._radius() * 1.5))
	c.sprint_held = true  # RUN is on
	await frames(6)
	check("sprinting cancels a reload and moves nothing", p.sprinting and not p.reloading and ammo() == 4 and bag() == 20,
		"%s %s %d %d" % [p.sprinting, p.reloading, ammo(), bag()])
	load_gun(0)
	await frames(30)
	check("it does not start by itself while sprinting", p.sprinting and not p.reloading)
	c.sprint_held = false
	touch(1, Vector2(300, 400), false)
	await frames(3)
	check("and starts after", p.reloading)

	await armed(4, 20)
	var gun: Dictionary = p.inv.equipped
	p.inv.add("pipe", 1)
	p.start_reload(true)
	await frames(45)
	p.equip_stack(p.inv.stacks.filter(func(s): return s["id"] == "pipe")[0])
	await frames(3)
	check("another weapon cancels the reload", not p.reloading)
	p.equip_stack(gun)
	await frames(120)
	check("and the gun and bag are as before", ammo() == 4 and bag() == 20 and not p.reloading, "%d %d" % [ammo(), bag()])

	await armed(4, 20)
	p.start_reload(true)
	await frames(10)
	p.rest()
	await frames(3)
	check("resting cancels the reload", not p.reloading and ammo() == 4 and bag() == 20)
	p._resting = 0.0

	await armed(4, 20)
	p.start_reload(true)
	await frames(2)
	var z := zombie(SPOT + EAST * 0.8)
	shoot()
	check("a shove works while reloading", p._shove_cd > 0.0 and p.reloading)
	z.get_up()
	z.position = SPOT + EAST * 2.0
	var hp: int = z.hp
	shoot()
	check("a shot does not", ammo() == 4 and z.hp == hp, "%d %d" % [ammo(), z.hp])
	var down := zombie(SPOT + EAST * 1.0)
	down.knock_down()
	shoot()
	check("a stomp works while reloading, past a standing zombie", down.hp == 75 and z.hp == hp and p.reloading,
		"%d %d" % [down.hp, z.hp])
	down.free()
	z.free()

	await armed(0, 0)
	z = zombie(SPOT + EAST * 2.0)
	shoot()
	await frames(3)
	check("an empty gun with no rounds fires nothing", z.hp == 100 and not p.reloading and ammo() == 0)
	z.free()

	await armed(7, 0)
	p.drop_stack(p.inv.equipped)
	await frames(3)
	check("the dropped gun left the bag", p.inv.count_of("pistol") == 0)
	for gid in world.ground.keys():
		if world.ground[gid]["id"] == "pistol":
			world.request_pickup.rpc_id(1, gid)
	await frames(3)
	var held: Array = p.inv.stacks.filter(func(s): return s["id"] == "pistol")
	check("picked up again it keeps its 7 rounds", held.size() == 1 and root.get_node("/root/ItemDB").loaded(int(held[0]["dur"])) == 7, str(held))

	await armed(5, 0)
	p.inv.equipped["dur"] = root.get_node("/root/ItemDB").with_loaded(1, 5)
	shoot()
	check("a gun that wears out gives its rounds back", p.inv.count_of("pistol") == 0 and bag() == 4, "%d %d" % [p.inv.count_of("pistol"), bag()])


func _check_settling() -> void:
	await rest_with("pistol")
	var z := zombie(SPOT + EAST * 6.0)
	await frames(2)
	p._attack_cd = 1000.0  # no shot: recoil would widen the aim
	hold(EAST, pixels_for(6.0, 14.0))
	for i in 10:
		await physics_frame
		if p.locked == z:
			break
	check("a new lock starts loose", p.locked == z and absf(p.current_spread() - 0.17) < 0.005, str(p.current_spread()))
	var rose := false
	var last: float = p.current_spread()
	var halfway := 0.0
	for i in 56:
		await physics_frame
		rose = rose or p.current_spread() > last + 0.0001
		last = p.current_spread()
		if i == 26:
			halfway = last
	check("and settles over 0.9 s, never widening", not rose and absf(halfway - 0.12) < 0.006 and absf(last - 0.07) < 0.001,
		"%s %s %s" % [rose, halfway, last])

	z.knock_down()  # the lock ends
	await frames(12)
	check("a target lost for 0.2 s leaves at least half", p.locked == null and p.settled() >= 0.5 and p.settled() < 0.7, str(p.settled()))
	z.get_up()
	await frames(40)
	check("the same target goes on from there", p.locked == z and p.settled() == 1.0, str(p.settled()))

	var other := zombie(SPOT + EAST.rotated(Vector3.UP, 0.6) * 6.0)
	await frames(2)
	steer(EAST.rotated(Vector3.UP, 0.6), pixels_for(6.0, 14.0))
	for i in 10:
		await physics_frame
		if p.locked == other:
			break
	check("another target starts loose again", p.locked == other and absf(p.current_spread() - 0.17) < 0.005, str(p.current_spread()))
	await frames(60)
	p._stand_down()
	check("standing down loses the settled aim", p.settled() == 0.0, str(p.settled()))
	await frames(60)
	p.inv.add("shotgun", 1)
	p.equip_stack(p.inv.stacks.filter(func(s): return s["id"] == "shotgun")[0])
	await frames(1)
	check("another weapon starts again", p.settled() < 0.1, str(p.settled()))
	z.free()
	other.free()

	await rest_with("pistol")
	z = zombie(SPOT + EAST * 6.0)
	await frames(90)  # the camera comes to rest, so the cursor stays on the zombie
	p._attack_cd = 1000.0
	mouse_move(p.cam.unproject_position(z.position + Vector3(0, 1.0, 0)))
	await frames(60)
	check("the cursor on a target settles the aim too", p.settled() == 1.0, str(p.settled()))
	z.free()
	await frames(30)
	check("and it loosens with nothing there", p.settled() < 0.1, str(p.settled()))
	p.mouse_aim = false


func _check_falloff() -> void:
	for c in [[4.0, 35], [13.9, 17]]:
		ready_up("pistol")
		var z := zombie(SPOT + EAST * float(c[0]))
		z.hp = 1000
		p.crouching = true  # the tightest cone there is; far off a shot can still miss
		for i in 20:
			p._settle_t = float(p.weapon_stats()["settle"])
			p._recoil = 0.0
			p._attack_cd = 0.0
			shoot()
			if z.hp < 1000:
				break
		check("a pistol hit %s m away takes %d" % c, z.hp == 1000 - int(c[1]), str(1000 - z.hp))
		p.crouching = false
	clear_zombies()


func _check_filipino() -> void:
	ready_up("sibat")
	var far := zombie(SPOT + EAST * 2.7)
	p._attack()
	check("a sibat reaches 2.7 m for 34", far.hp == 66, str(far.hp))
	ready_up("sibat")
	var near := zombie(SPOT + EAST * 1.1)
	near.knock_down()
	near.get_up()
	p._shove_cd = 10.0
	p._attack()
	check("up close a sibat does half", near.hp == 83, str(near.hp))
	ready_up("tirador")
	p._attack()
	check("a tirador with no stones throws nothing", p._attack_cd > 0.0 and p.inv.count_of("stone") == 0)
	ready_up("tirador")
	p.inv.add("stone", 3)
	var z := zombie(SPOT + EAST * 3.0)
	p._settle_t = 5.0
	p.crouching = true
	p._attack()
	p.crouching = false
	check("a tirador takes a stone from the bag for 14", p.inv.count_of("stone") == 2 and z.hp == 86, "%d %d" % [p.inv.count_of("stone"), z.hp])
	_check_attachments()
	clear_zombies()


func _check_attachments() -> void:
	var db = root.get_node("/root/ItemDB")
	ready_up("pistol")
	var gun: Dictionary = p.inv.equipped
	for part in ["suppressor", "ext_mag", "scope"]:
		p.inv.add(part, 1)
		p.use_stack(p.inv.stacks[p.inv.stacks.size() - 1])
	var mods: int = db.mods_of(int(gun["dur"]))
	check("a pistol takes a suppressor and a long magazine, not a scope", mods == 5 and p.inv.count_of("scope") == 1
		and p.inv.count_of("suppressor") == 0, "%d" % mods)
	var st: Dictionary = p.weapon_stats()
	check("half the noise, 18 rounds", st["noise"] == 15.0 and st["mag"] == 18, str([st["noise"], st["mag"]]))
	p.inv.add("suppressor", 1)
	p.use_stack(p.inv.stacks[p.inv.stacks.size() - 1])
	check("only one of each", p.inv.count_of("suppressor") == 1)
	check("rounds and condition live beside the attachments", db.loaded(int(gun["dur"])) == 5 and db.dur_now(int(gun["dur"])) == 100
		and db.mods_of(db.repaired("pistol", db.with_mods(3040, 5), 0)) == 5 and db.loaded(db.with_loaded(int(gun["dur"]), 18)) == 18)
	p.inv.add("rifle", 1)
	var rifle: Dictionary = p.inv.stacks[p.inv.stacks.size() - 1]
	p._attack_cd = 0.0
	p.equip_stack(rifle)
	check("a rifle takes a moment to bring up", is_equal_approx(p._attack_cd, 0.8), str(p._attack_cd))
	p.equip_stack(rifle)
	rifle["dur"] = db.with_mods(int(rifle["dur"]), 16)
	p._attack_cd = 0.0
	p.equip_stack(rifle)
	check("less on a sling", is_equal_approx(p._attack_cd, 0.25), str(p._attack_cd))


func _end() -> void:
	print("---- fight unit done: ", fails, " failure(s) ----")
	quit(1 if fails > 0 else 0)
