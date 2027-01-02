extends SceneTree
## Headless touch test: real screen touch, drag and mouse events in the real game.
## Run: godot --headless --path <project> --script res://tests/touch_unit.gd

var fails := 0
var p
var w
var c
var home := Vector3.ZERO
var zombies_made := 0
var settings
var kept := {}  # the settings as they were before the test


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
	settings = root.get_node("/root/Settings")
	for key in ["button_pos", "button_size", "left_handed", "joystick_size", "stick_shown", "attack_shown", "view_yaw",
			"lock_stick", "drive_swapped", "stick_pos"]:
		kept[key] = settings.get(key)
	settings.button_pos = {}
	settings.stick_pos = []
	settings.button_size = 1.0
	settings.left_handed = false
	settings.joystick_size = 1.0
	settings.lock_stick = false
	settings.drive_swapped = false
	settings.view_yaw = PI / 4.0  # the angles below are for the starting view, not where it was last left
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
	var gap: float = attack.distance_to(use) - c._r("attack") - c._r("use")
	check("USE stands well apart from ATTACK", gap >= 100.0, "gap %.0f" % gap)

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
		check("ATTACK dragged %s does not turn the view" % d[0], is_equal_approx(p.cam_yaw, p.CAM_YAW), str(p.cam_yaw))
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
	for b in [["USE", use], ["SNEAK", c._crouch_pos()], ["WEAPON", c._at("weapon")], ["empty ground on the right", Vector2(size.x * 0.6, 200)]]:
		await calm()
		touch(0, b[1], true)
		n = await swings(30)
		var was_aiming: bool = p.aiming
		touch(0, b[1], false)
		n += await swings(20)
		check("tap on %s does not attack" % b[0], n == 0 and not was_aiming and not p.aiming, "swings %d aiming %s" % [n, was_aiming])
		if b[0] == "SNEAK":
			p.crouching = false

	# A drag that starts on a button is that button's: the view stays.
	for b in [["SNEAK", c._crouch_pos()], ["RUN", c._at("run")], ["WEAPON", c._at("weapon")]]:
		await calm()
		touch(0, b[1], true)
		await frames(1)
		for i in 5:
			drag(0, b[1] - Vector2(30 * (i + 1), 0), Vector2(-30, 0))
			await frames(1)
		touch(0, b[1] - Vector2(150, 0), false)
		await frames(5)
		check("a drag from %s does not turn the view" % b[0], is_equal_approx(p.cam_yaw, p.CAM_YAW), str(p.cam_yaw))
		p.crouching = false
		c.sprint_held = false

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
		var hurt: bool = not is_instance_valid(z) or z.hp < 100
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
	for other in [[attack, c._r("attack"), "ATTACK"], [use, c._r("use"), "USE"]]:
		var room: float = reload.distance_to(other[0]) - c._r("reload") - other[1]
		check("RELOAD and %s are apart" % other[2], room >= 15.0, "gap %.0f" % room)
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
	p.hud.toggle_panel(false)
	await frames(3)

	_check_places()
	await _check_moved_attack()
	_check_layouts()
	await _check_turn()
	await _check_run()
	await _check_switcher()
	await _check_scroll()
	await _check_world()
	_check_look()
	_check_eye()
	await _check_locks()
	await _check_driving()
	_check_reset()
	await _check_hud()
	_restore_settings()
	_end()


## The default places: USE near WEAPON but apart, RUN by the stick on a screen of any width and clear of the stick's
## ring, and nothing on a place the HUD keeps, at any button size, right or left handed.
func _check_places() -> void:
	var view: Vector2 = c.get_viewport_rect().size
	var want := {"attack": Vector2(200, 175), "use": Vector2(476, 267), "reload": Vector2(370, 163),
		"weapon": Vector2(325, 300), "sneak": Vector2(188, 345)}
	for pair in [["attack", "reload"], ["attack", "sneak"], ["attack", "weapon"], ["reload", "weapon"], ["weapon", "sneak"],
			["weapon", "use"], ["reload", "use"]]:
		var a: Dictionary = c.button_at(pair[0], view)
		var b: Dictionary = c.button_at(pair[1], view)
		var space: float = a["pos"].distance_to(b["pos"]) - a["r"] - b["r"]
		check("%s and %s are evenly spaced" % pair, absf(space - 30.0) <= 2.0, "%.0f" % space)
	for name in want:
		check("%s is in its default place" % name, c.button_at(name, view)["pos"] == view - want[name], str(c.button_at(name, view)))
	var editor = load("res://scripts/layout_editor.gd")
	for screen in [Vector2(1600, 720), Vector2(1280, 720), Vector2(1680, 720)]:
		for left in [false, true]:
			for size in [0.8, 1.0, 1.15, 1.3]:
				settings.left_handed = left
				settings.button_size = size
				var run: Dictionary = c.button_at("run", screen)
				# Left handed it stands left of the pause, chat and menu column.
				var at := Vector2(minf(screen.x - 110.0, screen.x + editor.PAUSE_AT.position.x - run["r"] - 6.0) if left else 110.0, screen.y - 405.0)
				var bad: Array = []
				if not run["pos"].is_equal_approx(at):
					bad.append("RUN at %s" % run["pos"])
				if run["pos"].distance_to(Vector2(screen.x - 260.0 if left else 260.0, screen.y - 230.0)) < run["r"] + 100.0:
					bad.append("RUN on the stick")
				var taken: Array = [editor.PAUSE_AT, editor.BAG_AT, editor.MAP_AT].map(func(r): return Rect2(r.position + Vector2(screen.x, 0), r.size))
				taken.append_array([Rect2(editor.CHAT_AT.position + Vector2(screen.x, 0), editor.CHAT_AT.size), editor.BARS_AT])
				for name in c.BUTTONS:
					var b: Dictionary = c.button_at(name, screen)
					for r: Rect2 in taken:
						if b["pos"].distance_to(b["pos"].clamp(r.position, r.end)) < b["r"]:
							bad.append("%s on %s" % [name, r])
				var gap: float = c.button_at("use", screen)["pos"].distance_to(c.button_at("weapon", screen)["pos"]) \
					- c.button_at("use", screen)["r"] - c.button_at("weapon", screen)["r"]
				if gap < 12.0:  # the owner wants USE close to WEAPON
					bad.append("USE %.0f from WEAPON" % gap)
				check("places are clear on %s, left handed %s, size %s" % [screen, left, size], bad.is_empty(), str(bad))
	settings.left_handed = false
	settings.button_size = 1.0


## A moved or resized ATTACK still aims when dragged, wherever it was put: on USE's place, on the stick's half.
func _check_moved_attack() -> void:
	var view: Vector2 = c.get_viewport_rect().size
	p.inv.clear()
	p.inv.add("pipe", 1)
	p.inv.add("pistol", 1)
	for weapon in [0, 1]:
		p.inv.equipped = p.inv.stacks[weapon]
		for put in [["where USE was", [470.0, 130.0], 1.0, false], ["on the stick's half", [view.x * 0.6, 200.0], 1.0, false],
				["left handed, past the middle", [view.x * 0.6, 200.0], 1.0, true], ["large", [], 1.3, false], ["small", [], 0.8, false]]:
			settings.button_size = put[2]
			settings.left_handed = put[3]
			settings.button_pos = {} if put[1].is_empty() else {"attack": put[1]}
			await calm()
			var at: Vector2 = c._attack_pos()
			touch(0, at, true)
			await frames(1)
			drag(0, at + Vector2(0, -85), Vector2(0, -85))
			await frames(20)
			check("%s: ATTACK %s aims when dragged" % [_held(), put[0]], c.aiming and p.aiming and off_by(p.aim_dir, 90.0) < 5.0
				and c.move_vector == Vector2.ZERO, "aiming %s move %s at %s" % [c.aiming, c.move_vector, at])
			touch(0, at + Vector2(0, -85), false)
			await frames(3)
	# A release lost by the phone does not leave ATTACK dead.
	settings.button_pos = {}
	settings.left_handed = false
	settings.button_size = 1.0
	await calm()
	touch(0, c._attack_pos(), true)
	await frames(2)
	touch(0, c._attack_pos(), true)
	await frames(1)
	drag(0, c._attack_pos() + Vector2(0, -85), Vector2(0, -85))
	await frames(3)
	check("a second press of the same finger starts over", c.aiming)
	touch(0, c._attack_pos(), false)
	p.inv.clear()
	await frames(3)


## At every button size, on both hands and common phone shapes, no button lies on another, on a place the HUD keeps
## or off the screen; a button the player moved stays where it was put when there is room for it.
func _check_layouts() -> void:
	var editor = load("res://scripts/layout_editor.gd")
	var views := [Vector2(1280, 720), Vector2(1440, 720), Vector2(1560, 720), Vector2(1600, 720), Vector2(1680, 720), Vector2(1280, 960)]
	var moves := [{}, {"attack": [470.0, 130.0]}, {"use": [130.0, 130.0]}, {"attack": [300.0, 300.0], "reload": [130.0, 130.0]},
		{"weapon": [10.0, 10.0], "run": [60.0, 700.0], "sneak": [130.0, 130.0]}, {"reload": [700.0, 300.0]}]
	var bad: Array = []
	var lost: Array = []
	for view: Vector2 in views:
		var taken: Array = [editor.PAUSE_AT, editor.BAG_AT, editor.MAP_AT].map(func(r): return Rect2(r.position + Vector2(view.x, 0), r.size))
		taken.append_array([Rect2(editor.CHAT_AT.position + Vector2(view.x, 0), editor.CHAT_AT.size), editor.BARS_AT])
		for left in [false, true]:
			for size in [0.8, 0.9, 1.0, 1.1, 1.2, 1.3]:
				for moved: Dictionary in moves:
					settings.left_handed = left
					settings.button_size = size
					settings.button_pos = moved.duplicate()
					var all := {}
					for name in c.BUTTONS:
						all[name] = c.button_at(name, view)
					var tag := "%s %s %s %s" % [view, "left" if left else "right", size, moved.keys()]
					for name in all:
						var b: Dictionary = all[name]
						if not Rect2(Vector2.ZERO, view).grow(-b["r"] + 0.5).has_point(b["pos"]):
							bad.append("%s: %s off screen %s" % [tag, name, b])
						for other in all:
							if other > name and b["pos"].distance_to(all[other]["pos"]) < b["r"] + all[other]["r"]:
								bad.append("%s: %s on %s" % [tag, name, other])
						for r: Rect2 in taken:
							if b["pos"].distance_to(b["pos"].clamp(r.position, r.end)) < b["r"] - 0.5:
								bad.append("%s: %s on %s" % [tag, name, r])
					# One moved button with room for it is exactly where it was put.
					if moved.size() == 1 and moved.has("reload"):
						var x: float = moved["reload"][0] if left else view.x - moved["reload"][0]
						var want := Vector2(x, view.y - moved["reload"][1])
						if all["reload"]["pos"].distance_to(want) > 0.5:
							lost.append("%s: %s not %s" % [tag, all["reload"]["pos"], want])
	check("no button overlaps or leaves the screen at any size, hand or shape", bad.is_empty(), "%d: %s" % [bad.size(), str(bad.slice(0, 8))])
	check("a moved button stays where it was put", lost.is_empty(), str(lost.slice(0, 4)))
	settings.button_pos = {}
	settings.left_handed = false
	settings.button_size = 1.0


## RUN is a button: a tap turns running on, another off. The stick alone only walks.
func _check_run() -> void:
	await calm()
	var from := Vector2(300, 500)
	touch(0, from, true)
	await frames(1)
	drag(0, from + Vector2(0, -c._radius() * 1.6), Vector2(0, -c._radius() * 1.6))
	await frames(10)
	check("the stick alone never runs", not c.sprint_held and not p.sprinting)
	touch(1, c._at("run"), true)
	await frames(2)
	touch(1, c._at("run"), false)
	await frames(10)
	check("RUN turns running on", c.sprint_held and p.sprinting)
	touch(1, c._at("run"), true)
	await frames(2)
	touch(1, c._at("run"), false)
	await frames(10)
	check("RUN again walks", not c.sprint_held and not p.sprinting)
	touch(0, from, false)
	await frames(3)


func _tap(at: Vector2) -> void:
	touch(0, at, true)
	await frames(2)
	touch(0, at, false)
	await frames(3)


func _held() -> String:
	return "" if p.inv.equipped.is_empty() else str(p.inv.equipped["id"])


func _check_switcher() -> void:
	await calm()
	p.inv.clear()
	p.inv.add("pipe", 1)
	p.inv.add("pistol", 1)
	p.equip_stack(p.inv.stacks[0])
	await frames(3)
	p.equip_stack(p.inv.stacks[1])
	await frames(3)
	var button: Vector2 = c._at("weapon")
	await _tap(button)
	check("a tap on WEAPON swaps to the last weapon", _held() == "pipe", _held())
	await _tap(button)
	check("and another tap swaps back", _held() == "pistol", _held())
	check("the wheel lists fists and each weapon", c.weapons.size() == 3, str(c.weapons))
	for pick in [[1, "pipe"], [0, ""], [2, "pistol"]]:
		touch(0, button, true)
		var held_since := Time.get_ticks_msec()  # the wheel opens by the clock, not by game time
		while Time.get_ticks_msec() - held_since < 450:
			await physics_frame
		await frames(2)
		var opened: bool = c.wheel_open
		var at: Vector2 = c._wheel_at(pick[0])
		drag(0, at, at - button)
		await frames(2)
		touch(0, at, false)
		await frames(4)
		check("holding WEAPON and sliding picks %s" % (pick[1] if pick[1] != "" else "fists"),
			opened and not c.wheel_open and _held() == pick[1], "%s %s" % [opened, _held()])
	p.inv.clear()
	await frames(3)


## A drag that starts on an item scrolls the list; only a finger that stays put picks one.
func _check_scroll() -> void:
	await calm()
	p.inv.clear()
	for i in 40:
		p.inv.add("knife", 1)  # clothes alike would share one square
	p.hud.toggle_panel(true)
	p.hud._set_tab(0)
	await frames(5)
	var list: ScrollContainer = p.hud._inv_box.get_parent()
	var at := list.get_global_rect().get_center()
	for b in list.find_children("*", "Button", true, false):
		if list.get_global_rect().encloses(b.get_global_rect()):
			at = b.get_global_rect().get_center()  # the last button wholly in view
	touch(0, at, true)
	await frames(2)
	for i in 8:
		drag(0, at - Vector2(0, 25.0 * (i + 1)), Vector2(0, -25))
		await frames(1)
	touch(0, at - Vector2(0, 200), false)
	await frames(3)
	check("a drag starting on an item scrolls the bag", list.scroll_vertical >= 150, str(list.scroll_vertical))
	check("and picks nothing", p.hud._sel.is_empty(), str(p.hud._sel))
	# The same again, but down where it started: the finger ends on the item it went down on.
	var was := list.scroll_vertical
	touch(0, at, true)
	await frames(2)
	drag(0, at - Vector2(0, 60), Vector2(0, -60))
	await frames(1)
	drag(0, at, Vector2(0, 60))
	await frames(1)
	touch(0, at, false)
	await frames(3)
	check("a finger that wandered back picks nothing either", p.hud._sel.is_empty() and list.scroll_vertical == was,
		"%s %d %d" % [p.hud._sel, list.scroll_vertical, was])
	await _tap(at)
	check("a tap still picks", not p.hud._sel.is_empty())
	p.hud.toggle_panel(false)
	p.inv.clear()
	for i in 9:
		p.inv.add("water_bottle", 1)
	check("water bottles picked up one at a time make one stack", p.inv.stacks.size() == 1, str(p.inv.stacks.size()))
	p.hud.toggle_panel(true)
	var bar := list.get_v_scroll_bar()
	check("the scroll bar is wide enough for a finger", bar.size.x >= 24.0, str(bar.size.x))
	p.hud.toggle_panel(false)
	p.inv.clear()
	await frames(3)


## One finger dragged on empty screen turns the view and it stays there; two pinch without turning it. So does the
## middle mouse button.
func _check_turn() -> void:
	await calm()
	p.cam_yaw = p.CAM_YAW
	var at := Vector2(1100, 300)
	touch(5, at, true)
	await frames(2)
	for i in 10:
		drag(5, at + Vector2(20 * (i + 1), 0), Vector2(20, 0))
		await frames(1)
	touch(5, at + Vector2(200, 0), false)
	await frames(10)
	var turned: float = p.cam_yaw
	check("a drag on empty screen turns the view", turned < p.CAM_YAW - 0.8 and turned > p.CAM_YAW - 1.3, str(turned))
	check("the camera follows", is_equal_approx(p.cam.rotation.y, turned))
	await frames(30)
	check("the view stays where it was left", is_equal_approx(p.cam_yaw, turned))
	var zoom: float = p._cam_size
	touch(5, at, true)
	touch(6, at + Vector2(200, 0), true)
	await frames(2)
	for i in 5:
		drag(6, at + Vector2(200 + 30 * (i + 1), 0), Vector2(30, 0))
		await frames(1)
	touch(6, at + Vector2(350, 0), false)
	drag(5, at + Vector2(100, 0), Vector2(100, 0))
	await frames(2)
	touch(5, at + Vector2(100, 0), false)
	await frames(5)
	check("a pinch zooms and does not turn the view", p._cam_size < zoom and is_equal_approx(p.cam_yaw, turned),
		"%s %s" % [p._cam_size, p.cam_yaw])
	p.zoom_view(zoom / p._cam_size)
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_MIDDLE
	e.pressed = true
	e.button_mask = MOUSE_BUTTON_MASK_MIDDLE
	Input.parse_input_event(e)
	await frames(2)
	var m := InputEventMouseMotion.new()
	m.button_mask = MOUSE_BUTTON_MASK_MIDDLE
	m.relative = Vector2(-100, 0)
	m.position = at
	Input.parse_input_event(m)
	await frames(3)
	var up: InputEventMouseButton = e.duplicate()
	up.pressed = false
	up.button_mask = 0
	Input.parse_input_event(up)
	await frames(2)
	check("a middle button drag turns the view", p.cam_yaw > turned + 0.4, str(p.cam_yaw))
	await create_timer(p.YAW_SAVE_S + 0.2).timeout
	var cfg := ConfigFile.new()
	cfg.load("user://settings.cfg")
	var saved: float = cfg.get_value("controls", "view_yaw", INF)
	check("the turned view is saved", is_equal_approx(saved, p.cam_yaw), "%s %s" % [saved, p.cam_yaw])
	p.cam_yaw = p.CAM_YAW
	p.mouse_aim = false


## Furniture and the edge of the map stop the player, and the camera zooms only so far.
func _check_world() -> void:
	await calm()
	p.zoom_view(100.0)
	check("zooming out stops at the cap", is_equal_approx(p._cam_size, p.CAM_SIZE_MAX))
	p.zoom_view(0.001)
	check("zooming in stops at the cap", is_equal_approx(p._cam_size, p.CAM_SIZE_MIN))
	p.zoom_view(p.CAM_SIZE / p._cam_size)

	var solid: StaticBody3D = load("res://scripts/container.gd").new("fridge", "test_fridge", 0)
	solid.position = home + Vector3(2.0, 0, 0)
	w.add_child(solid)
	await frames(2)
	p.velocity = Vector3.ZERO
	var hit: KinematicCollision3D = KinematicCollision3D.new()
	check("furniture stops the player", p.test_move(p.global_transform, Vector3(3.0, 0, 0), hit) and hit.get_collider() == solid)
	solid.free()

	var map = w.map
	var edge: float = map.world_rect().end.x
	p.global_position = Vector3(edge - 3.0, home.y, map.CHUNK * 0.5)
	await frames(5)
	check("the edge of the map stops the player", p.test_move(p.global_transform, Vector3(8.0, 0, 0)))
	p.global_position = home
	var car: CharacterBody3D = load("res://scripts/vehicle.gd").new()
	car.id = "test_car"
	car.position = Vector3(edge - 7.0, home.y, map.CHUNK * 0.5)
	car.rotation.y = PI * 0.5  # nose to the east
	w.add_child(car)
	car.set_physics_process(false)
	await frames(2)
	check("the edge of the map stops a car", car.test_move(car.global_transform, Vector3(12.0, 0, 0)))
	car.free()


## The detection eye: hidden, filling white then yellow, red only when seen, gone a moment later.
func _check_eye() -> void:
	var eye = c.get_node("Eye")
	eye.set_process(false)
	var needs_were: bool = settings.always_needs
	var view_was: Vector2i = root.size
	for size: Vector2i in [Vector2i(1600, 720), Vector2i(1280, 720)]:
		root.size = size
		for on in [true, false]:
			settings.always_needs = on
			await frames(3)
			var seen := Rect2(eye.spot() - eye.HALF, eye.HALF * 2.0)
			var under: Array = [p.hud._health, p.hud._stamina, p.hud._needs, p.hud._chat_btn, p.hud._clock.get_parent().get_parent(),
				p.hud.minimap.small].filter(func(n): return seen.intersects(n.get_global_rect()))
			check("the eye is clear of the status bars, %s, needs %s" % [size, on], under.is_empty(),
				"%s over %s" % [seen, under.map(func(n): return n.get_global_rect())])
	root.size = view_was
	settings.always_needs = needs_were
	var run := func(seconds: float, notice: float):
		for i in roundi(seconds * 20.0):
			eye.step(0.05, notice)
	run.call(2.0, 0.0)
	check("the eye is hidden while nobody notices", eye.alpha == 0.0 and eye.level == 0.0)
	run.call(0.05, 0.3)
	check("it fills gradually", eye.level > 0.0 and eye.level < 0.3, str(eye.level))
	run.call(1.0, 0.3)
	check("noticing is white and faint", eye.color() == eye.UI.BONE and eye.alpha > 0.0 and eye.alpha < 0.7, str(eye.alpha))
	run.call(1.0, 0.75)
	check("then yellow", eye.color() == eye.UI.YELLOW)
	run.call(0.3, 1.0)
	check("red once seen", eye.color() == eye.RED and eye.alpha > 0.0)
	run.call(2.0, 1.0)
	check("and it fades out after about a second", eye.alpha == 0.0, str(eye.alpha))
	run.call(1.0, 0.75)
	check("it comes back yellow while they still search", eye.alpha > 0.0 and eye.color() == eye.UI.YELLOW)
	run.call(2.0, 0.0)
	check("and goes when they give up", eye.alpha == 0.0)
	eye.set_process(true)


func _check_look() -> void:
	var data = load("res://scripts/character_data.gd")
	var saved: Dictionary = p.look_base.duplicate()
	var look: Dictionary = data.sanitize({"gender": "female", "hair_style": "ponytail", "top_style": "hoodie", "shoe_color": "#8a1f1f"})
	p.look_base = look
	var state: Dictionary = p.to_save()
	p.look_base = data.defaults()
	p.load_save(state)
	check("the look is kept through save and load", p.look_base == look, str(p.look_base))
	p.look_base = saved


## A locked stick stays where it rests.
func _check_locks() -> void:
	await calm()
	for left in [false, true]:
		settings.left_handed = left
		settings.button_size = 1.3
		settings.joystick_size = 1.5
		var view: Vector2 = c.get_viewport_rect().size
		var run: Dictionary = c.button_at("run", view)
		check("the largest stick ring stays off the largest RUN, left handed %s" % left,
			run["pos"].distance_to(c._stick_rest()) >= c._radius() + run["r"] - 1.0, str(run))
	settings.left_handed = false
	settings.button_size = 1.0
	settings.joystick_size = 1.0
	settings.lock_stick = true
	var rest := Vector2(260, c.get_viewport_rect().size.y - 230)
	touch(0, rest + Vector2(0, -80), true)
	await frames(3)
	check("a locked stick pushes at once, from its own middle", c.move_vector.y < -0.7 and absf(c.move_vector.x) < 0.05, str(c.move_vector))
	drag(0, rest + Vector2(80, 0), Vector2(80, 80))
	await frames(3)
	check("and stays there", c._origin == rest and c.move_vector.x > 0.7, "%s %s" % [c._origin, c.move_vector])
	touch(0, rest + Vector2(80, 0), false)
	await frames(2)
	touch(0, Vector2(600, 300), true)
	await frames(3)
	drag(0, Vector2(600, 200), Vector2(0, -100))
	await frames(3)
	check("far from it a thumb does not walk", c.move_vector == Vector2.ZERO, str(c.move_vector))
	touch(0, Vector2(600, 200), false)
	await frames(2)
	settings.lock_stick = false
	p.cam_yaw = p.CAM_YAW


## Driving: arrows instead of the stick, held together, a thumb sliding between left and right, both sides swappable.
func _check_driving() -> void:
	await calm()
	var car: CharacterBody3D = load("res://scripts/vehicle.gd").new()
	car.id = "test_drive"
	car.position = home
	w.add_child(car)
	await frames(2)
	p.enter_vehicle(car, 0)
	await frames(10)
	check("driving shows the driving controls", c.vehicle_mode)
	var view: Vector2 = c.get_viewport_rect().size
	for swapped in [false, true]:
		settings.drive_swapped = swapped
		var side := "swapped" if swapped else "default"
		check("%s: gas is on its side, left stays left of right" % side,
			(c.drive_at("up").x < view.x * 0.5) != swapped and (c.drive_at("left").x > view.x * 0.5) != swapped
			and c.drive_at("left").x < c.drive_at("right").x and c.drive_at("up").y < c.drive_at("down").y)
		touch(0, c.drive_at("up"), true)
		await frames(2)
		check("%s: UP is gas" % side, c.move_vector == Vector2(0, -1), str(c.move_vector))
		touch(1, c.drive_at("left"), true)
		await frames(30)
		check("%s: gas and LEFT together" % side, c.move_vector == Vector2(-1, -1) and car.speed > 0.5, "%s %s" % [c.move_vector, car.speed])
		drag(1, c.drive_at("right"), c.drive_at("right") - c.drive_at("left"))
		await frames(3)
		check("%s: the thumb slides to RIGHT, gas held" % side, c.move_vector == Vector2(1, -1), str(c.move_vector))
		touch(1, c.drive_at("right"), false)
		await frames(2)
		check("%s: letting go of RIGHT keeps the gas" % side, c.move_vector == Vector2(0, -1), str(c.move_vector))
		touch(0, c.drive_at("up"), false)
		touch(0, c.drive_at("down"), true)
		await frames(2)
		check("%s: DOWN brakes" % side, c.move_vector == Vector2(0, 1), str(c.move_vector))
		touch(0, c.drive_at("down"), false)
		await frames(2)
		check("%s: nothing held, nothing pressed" % side, c.move_vector == Vector2.ZERO)
		var lit: bool = car.lights
		await _tap(c.drive_at("lights"))
		check("%s: LIGHTS switches the lamps" % side, car.lights != lit)
		touch(0, c.drive_at("horn"), true)
		check("%s: HORN is not a stick" % side, c.move_vector == Vector2.ZERO)
		touch(0, c.drive_at("horn"), false)
		await frames(2)
		var bad: Array = []
		for size in [0.8, 1.0, 1.3]:
			settings.button_size = size
			var all := {}
			for name in ["up", "down", "left", "right", "horn", "lights", "exit"]:
				all[name] = [c.drive_at(name), c._r("use") if name == "exit" else (c.HORN_R if name in ["horn", "lights"] else c.ARROW * 0.5) * size]
			for a in all:
				for b in all:
					if a < b and all[a][0].distance_to(all[b][0]) < all[a][1] + all[b][1]:
						bad.append("%s %s on %s" % [size, a, b])
		settings.button_size = 1.0
		check("%s: driving controls are apart at every size" % side, bad.is_empty(), str(bad))
		car.speed = 0.0
	settings.drive_swapped = false
	touch(0, c.drive_at("up"), true)
	await frames(2)
	await _tap_finger(1, c._interact_pos())
	await frames(5)
	check("EXIT leaves the car and lets go of the gas", p.driving == null and not c.vehicle_mode and c.move_vector == Vector2.ZERO,
		"%s %s %s" % [p.driving, c.vehicle_mode, c.move_vector])
	touch(0, Vector2.ZERO, false)
	car.free()
	await frames(3)


func _tap_finger(i: int, at: Vector2) -> void:
	touch(i, at, true)
	await frames(2)
	touch(i, at, false)


## Places saved before the new layout are dropped once; places saved since are kept.
func _check_reset() -> void:
	var was: Dictionary = settings.button_pos.duplicate()
	var cfg := ConfigFile.new()
	cfg.set_value("controls", "button_pos", {"attack": [300.0, 300.0]})
	cfg.save("user://settings.cfg")
	settings.load_settings()
	check("places saved before the new layout are dropped", settings.button_pos.is_empty(), str(settings.button_pos))
	settings.button_pos = {"attack": [300.0, 300.0]}
	settings.save_settings()
	settings.button_pos = {}
	settings.load_settings()
	check("places saved since are kept", settings.button_pos.has("attack"), str(settings.button_pos))
	settings.button_pos = was


## The HUD: the ATTACK stick, the needs row over the status chips, the chat button, steady dirt and the store toast.
func _check_hud() -> void:
	await calm()
	var UI = load("res://scripts/ui.gd")
	var hud = p.hud
	var net = root.get_node("/root/Net")
	var base: Vector2 = c._attack_pos()
	check("the ATTACK knob rests on its base", c._knob_at() == base, str(c._knob_at()))
	touch(0, base, true)
	await frames(2)
	drag(0, base + Vector2(0, -85), Vector2(0, -85))
	await frames(2)
	var knob: Vector2 = c._knob_at()
	check("the knob moves with the drag", knob.y < base.y - 20.0 and absf(knob.x - base.x) < 1.0, str(knob - base))
	touch(0, base + Vector2(0, -85), false)
	await frames(2)
	check("and goes back", c._knob_at() == base, str(c._knob_at()))

	var effects := [{"id": "bleeding", "name": "Bleeding"}, {"id": "hungry", "name": "Hungry"}]
	var was_needs: bool = settings.always_needs
	var tops: Array = []
	for on in [true, false]:
		settings.always_needs = on
		hud.set_process(false)
		hud._status_ids = ""
		hud._refresh_status(effects)
		hud.set_process(true)
		await frames(1)
		hud.set_process(false)
		hud._status_ids = ""
		hud._refresh_status(effects)
		await frames(3)
		var row: Rect2 = hud._needs.get_global_rect()
		var chips: Rect2 = hud._status.get_global_rect()
		check("needs %s: the row is straight under the bars" % on,
			hud._needs.get_index() == hud._stamina.get_index() + 1 and row.position.y - hud._stamina.get_global_rect().end.y < 12.0, str(row))
		check("needs %s: every chip is below the row" % on, hud._status.get_child_count() > 0 and chips.position.y >= row.end.y, "%s %s" % [row, chips])
		tops.append(chips.position.y)
		hud.set_process(true)
	check("hiding the needs does not move the chips up", tops[0] == tops[1], str(tops))
	await frames(3)
	var hidden_chip: Button = hud._needs.get_child(0)
	check("hidden needs are not seen or touched", hud._needs.modulate.a == 0.0 and hidden_chip.mouse_filter == Control.MOUSE_FILTER_IGNORE
		and not c.blocked.has(hidden_chip.get_global_rect()))
	settings.always_needs = true
	await frames(3)
	var wide: float = hidden_chip.size.x
	var held: float = p.hunger
	p.hunger = 7.0
	await frames(3)
	check("a need chip keeps its width", hidden_chip.size.x == wide, "%s %s" % [wide, hidden_chip.size.x])
	p.hunger = held
	settings.always_needs = was_needs

	hud.set_vehicle_text("Repairing 5%")
	await frames(2)
	var card_at: Rect2 = hud._vehicle.get_global_rect()
	hud.set_vehicle_text("Repairing 100%")
	await frames(2)
	check("the task sign does not shift as it counts", hud._vehicle.get_global_rect() == card_at, "%s %s" % [card_at, hud._vehicle.get_global_rect()])
	hud.set_action("Prying", 40)
	hud.toast("Picked up stones")
	await frames(3)
	check("an action reads Verbing... NN%", hud._vehicle.text == "Prying... 40%", hud._vehicle.text)
	var line: Control = hud._vehicle_card
	check("a message steps below the action line", hud._toast_card.get_global_rect().position.y >= line.get_global_rect().end.y
		and line.offset_top == hud.ACTION_TOP, "%s %s" % [line.get_global_rect(), hud._toast_card.get_global_rect()])
	hud.set_vehicle_text("")
	await frames(2)
	check("and takes the same place without one", hud._toast_card.offset_top == hud.ACTION_TOP)

	var a = UI.plate("red", UI.BONE)
	var b = UI.plate("red", UI.BONE)
	check("a plate made again keeps its dirt", a.seed_at == b.seed_at, "%s %s" % [a.seed_at, b.seed_at])
	check("another kind of plate has other dirt", a.seed_at != UI.plate("yellow", UI.INK, 0).seed_at)

	check("no chat button alone", net.solo and not hud._chat_btn.visible)
	var chat_was: bool = settings.chat_enabled
	settings.chat_enabled = true
	net.solo = false
	await frames(2)
	check("a chat button with others, in the world", hud._chat_btn.visible)
	for screen in [["the bag", func(): hud.toggle_panel(true), func(): hud.toggle_panel(false)],
			["the pause menu", func(): hud.toggle_pause(true), func(): hud.toggle_pause(false)],
			["the big map", func(): hud.minimap.open(), func(): hud.minimap.close()],
			["character creation", func(): hud.show_creation(), func(): hud.hide_creation()],
			["the death screen", func(): p.dead = true, func(): p.dead = false]]:
		screen[1].call()
		await process_frame
		await process_frame
		check("no chat button over %s" % screen[0], not hud._chat_btn.visible)
		screen[2].call()
		await process_frame
		await process_frame
	check("and it is back", hud._chat_btn.visible)
	net.solo = true
	settings.chat_enabled = chat_was

	p.inv.clear()
	p.inv.add("cloth", 3)
	p.inv.add("knife", 1)
	var ItemText = load("res://scripts/item_text.gd")
	for i in 2:
		hud.toggle_panel(true)
		hud._set_tab(0)
		hud._sel = {}
		hud._select({"stack": p.inv.stacks[i]})
		await frames(3)
		var said: Array = hud._action.find_children("*", "Label", true, false).filter(func(l): return not l.is_queued_for_deletion()) \
			.map(func(l): return l.text)
		var id: String = p.inv.stacks[i]["id"]
		var want := "0.1 kg each" if id == "cloth" else "%d damage, 0.5 kg, 100/100 durability" % root.get_node("/root/ItemDB").info(id)["damage"]
		check("the %s card is its name, one sentence and its figures" % id,
			said.size() == 3 and said[1] == ItemText.about(id) and said[2] == want, str(said))
		hud.toggle_panel(false)
	p.inv.clear()

	hud._cont_cap = 0.0
	hud._drag_store({})
	check("storing where nothing can be stored says so", hud._toast.text.replace("\n", " ") == "Nothing can be stored here", hud._toast.text)


func _restore_settings() -> void:
	for key in kept:
		settings.set(key, kept[key])
	settings.save_settings()


func _end() -> void:
	print("---- touch unit done: ", fails, " failure(s) ----")
	quit(1 if fails > 0 else 0)
