extends SceneTree
## Headless touch test: real screen touch, drag and mouse events in the real game.
## Run: godot --headless --path <project> --script res://tests/touch_unit.gd

var fails := 0
var p
var w
var c
var home := Vector3.ZERO
var zombies_made := 0


func check(name: String, cond: bool, detail: String = "") -> void:
	if cond:
		print("PASS  ", name)
	else:
		fails += 1
		print("FAIL  ", name, "  ", detail)


func _initialize():
	_run()


func touch(i: int, pos: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = i
	e.position = pos
	e.pressed = down
	Input.parse_input_event(e)


func drag(i: int, pos: Vector2, rel: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = i
	e.position = pos
	e.relative = rel
	Input.parse_input_event(e)


func mouse_move(pos: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = pos
	e.global_position = pos
	Input.parse_input_event(e)


func mouse_button(pos: Vector2, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	e.position = pos
	e.global_position = pos
	e.pressed = down
	Input.parse_input_event(e)


func frames(k: int) -> void:
	for i in k:
		await physics_frame


## A world direction as an angle on the screen, degrees (0 right, 90 up).
func angle_of(v: Vector3) -> float:
	var a := v.rotated(Vector3.UP, -PI / 4.0)
	return rad_to_deg(atan2(-a.z, a.x))


func off_by(v: Vector3, deg: float) -> float:
	return absf(wrapf(angle_of(v) - deg, -180.0, 180.0))


## Runs k frames and counts the attacks made in them.
func swings(k: int) -> int:
	var n := 0
	var last: float = p._attack_cd
	for i in k:
		await physics_frame
		if p._attack_cd > last:
			n += 1
		last = p._attack_cd
	return n


func calm() -> void:
	p.mouse_aim = false
	p.position = home
	p.rotation.y = 0.0
	for z in get_nodes_in_group("zombies"):
		z.free()
	await frames(40)


func _run() -> void:
	await process_frame
	root.size = Vector2i(1600, 720)
	root.get_node("/root/SaveSystem").dir = "user://touch_test_saves"  # never touch real saves
	root.get_node("/root/GameState").map_name = "lab"
	var net = root.get_node("/root/Net")
	net.pending_load = {}
	net.host(18981, 1, true)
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
	w = current_scene
	w._spawn_timer = 1.0e9
	p.create_character({"profession": "carpenter"})
	p.invulnerable = true
	await frames(120)
	home = p.position
	c = p.controls
	check("touch also acts as a mouse (menus need it)", Input.is_emulating_mouse_from_touch())
	var size: Vector2 = c.get_viewport_rect().size
	var attack: Vector2 = c._attack_pos() if c.has_method("_attack_pos") else size - Vector2(130, 130)
	var use: Vector2 = c._interact_pos()
	var gap: float = attack.distance_to(use) - 75.0 - c.INTERACT_R
	check("ATTACK and USE are well apart", gap >= 100.0, "gap %.0f" % gap)

	# Walking only: no aim, no attack.
	await calm()
	touch(0, Vector2(300, 500), true)
	await frames(2)
	drag(0, Vector2(300, 420), Vector2(0, -80))
	var n: int = await swings(60)
	check("moving does not attack", n == 0 and not p.aiming, "swings %d aiming %s" % [n, p.aiming])
	touch(0, Vector2(300, 420), false)
	n = await swings(30)
	check("lifting the move finger does not attack", n == 0 and not p.aiming, "swings %d aiming %s" % [n, p.aiming])

	# A tap, or a finger held still, neither aims nor attacks.
	await calm()
	touch(0, attack, true)
	await frames(4)
	touch(0, attack, false)
	var n2: int = await swings(40)
	check("a tap on ATTACK does not attack", n2 == 0 and not p.aiming, "swings %d aiming %s" % [n2, p.aiming])
	await calm()
	touch(0, attack, true)
	n = await swings(120)
	check("holding ATTACK still does nothing", n == 0 and not p.aiming and not p.readying, "swings %d aiming %s" % [n, p.aiming])
	touch(0, attack, false)
	await frames(3)

	# Dragging ATTACK aims that way; with nothing near it does not attack.
	for d in [["right", Vector2(85, 0), 0.0], ["up", Vector2(0, -85), 90.0], ["left", Vector2(-85, 0), 180.0], ["down", Vector2(0, 85), -90.0]]:
		await calm()
		touch(0, attack, true)
		await frames(1)
		drag(0, attack + d[1], d[1])
		n = await swings(60)
		check("ATTACK dragged %s aims there, without attacking" % d[0],
			p.aiming and p.readying and off_by(p.aim_dir, d[2]) < 5.0 and n == 0,
			"aiming %s angle %.0f swings %d" % [p.aiming, angle_of(p.aim_dir), n])
		touch(0, attack + d[1], false)
		await frames(3)

	await calm()
	touch(0, attack, true)
	await frames(1)
	drag(0, attack + Vector2(85, 0), Vector2(85, 0))
	await frames(10)
	drag(0, attack + Vector2(10, 0), Vector2(-75, 0))
	await frames(3)
	check("the thumb back at the start ends the stance", not p.aiming and not p.readying)
	drag(0, attack + Vector2(85, 0), Vector2(75, 0))
	await frames(3)
	touch(0, attack + Vector2(85, 0), false)
	n = await swings(30)
	check("lifting the finger ends the stance without an attack", n == 0 and not p.readying, "swings %d" % n)

	await calm()
	touch(0, Vector2(300, 500), true)
	await frames(1)
	drag(0, Vector2(300, 420), Vector2(0, -80))
	await frames(1)
	touch(1, attack, true)
	await frames(1)
	drag(1, attack + Vector2(85, 0), Vector2(85, 0))
	await frames(60)
	check("walking up, a second finger aims right", p.aiming and off_by(p.aim_dir, 0.0) < 5.0, "angle %.0f" % angle_of(p.aim_dir))
	touch(1, attack + Vector2(85, 0), false)
	touch(0, Vector2(300, 420), false)
	await frames(3)

	# The other buttons never attack.
	for b in [["USE", use], ["SNEAK", c._crouch_pos()], ["RUN", c._sprint_pos()], ["empty ground on the right", Vector2(size.x * 0.6, 200)]]:
		await calm()
		touch(0, b[1], true)
		n = await swings(30)
		var was_aiming: bool = p.aiming
		touch(0, b[1], false)
		n += await swings(20)
		check("tap on %s does not attack" % b[0], n == 0 and not was_aiming and not p.aiming, "swings %d aiming %s" % [n, was_aiming])
		if b[0] == "SNEAK":
			p.crouching = false

	# The hit lands on the side the stick points to.
	var left: Vector3 = Vector3(-1.0, 0, 0).rotated(Vector3.UP, PI / 4.0)
	for side in [["pushed side", 1.0, true], ["opposite side", -1.0, false]]:
		await calm()
		var z = load("res://scripts/zombie.gd").new()
		zombies_made += 1
		z.name = "Touch%d" % zombies_made
		z.position = p.position + left * side[1] * 1.1
		w.entities.add_child(z)
		z.set_physics_process(false)
		z.add_to_group("zombies")
		await frames(2)
		touch(0, attack, true)
		await frames(1)
		drag(0, attack + Vector2(-85, 0), Vector2(-85, 0))
		await frames(35)
		var hurt: bool = not is_instance_valid(z) or z.hp < 50
		check("a zombie on the %s %s hurt" % [side[0], "is" if side[2] else "is not"], hurt == side[2])
		touch(0, attack + Vector2(-85, 0), false)
		await frames(3)

	# A real mouse still aims and fires.
	await calm()
	var at: Vector2 = size * 0.5 + Vector2(300, 0)
	mouse_move(at)
	await frames(10)
	check("a real mouse aims at the cursor", p.aiming and off_by(p.aim_dir, 0.0) < 20.0, "aiming %s angle %.0f" % [p.aiming, angle_of(p.aim_dir)])
	mouse_button(at, true)
	n = await swings(60)
	check("a real left click attacks", n >= 1, "swings %d" % n)
	mouse_button(at, false)
	n = await swings(40)
	check("releasing the mouse stops", n == 0, "swings %d" % n)

	# RELOAD: only with a gun in hand, and never an attack.
	await calm()
	var reload: Vector2 = c._reload_pos()
	for other in [[attack, 75.0, "ATTACK"], [use, c.INTERACT_R, "USE"]]:
		var room: float = reload.distance_to(other[0]) - c.BTN_R - other[1]
		check("RELOAD and %s are apart" % other[2], room >= 40.0, "gap %.0f" % room)
	var db = root.get_node("/root/ItemDB")
	p.inv.clear()
	p.inv.add("pipe", 1)
	p.inv.equipped = p.inv.stacks[0]
	await frames(3)
	touch(0, reload, true)
	n = await swings(10)
	touch(0, reload, false)
	check("with a pipe there is no RELOAD", not c.gun_mode and not p.reloading and n == 0)
	p.inv.clear()
	p.inv.add("pistol", 1)
	p.inv.add("ammo_9mm", 20)
	p.inv.equipped = p.inv.stacks[0]
	p.inv.equipped["dur"] = db.with_loaded(int(p.inv.equipped["dur"]), 3)
	await frames(3)
	check("a part-full pistol waits to be reloaded", c.gun_mode and not p.reloading)
	touch(0, reload, true)
	n = await swings(10)
	touch(0, reload, false)
	check("RELOAD starts a reload and makes no attack", p.reloading and n == 0 and not p.aiming and c.reload_part > 0.0)
	p.inv.clear()
	await frames(3)

	# Menu buttons still answer to touch.
	await calm()
	var bag: Vector2 = p.hud._bag_btn.get_global_rect().get_center()
	touch(0, bag, true)
	await frames(3)
	touch(0, bag, false)
	n = await swings(10)
	check("a tap on BAG opens the bag", p.hud.is_panel_open() and n == 0)
	_end()


func _end() -> void:
	print("---- touch unit done: ", fails, " failure(s) ----")
	quit(1 if fails > 0 else 0)
