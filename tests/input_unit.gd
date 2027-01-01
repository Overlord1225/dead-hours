extends SceneTree
## Headless test of the device in use: a finger, a key and a real mouse switch between the touch screen and the
## keyboard; the mouse Godot makes of a finger does not.
## Run: godot --headless --path <project> --script res://tests/input_unit.gd

var fails := 0
var settings


func check(name: String, cond: bool, detail: String = "") -> void:
	if cond:
		print("PASS  ", name)
	else:
		fails += 1
		print("FAIL  ", name, "  ", detail)


func _initialize():
	_run()


func frames(k: int) -> void:
	for i in k:
		await process_frame


func send(e: InputEvent) -> void:
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func key(code: int) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = down
		send(e)


func finger(at: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.position = at
	e.pressed = down
	send(e)


func click(at: Vector2, down: bool, device := 0) -> void:
	var e := InputEventMouseButton.new()
	e.device = device
	e.button_index = MOUSE_BUTTON_LEFT
	e.position = at
	e.global_position = at
	e.pressed = down
	send(e)


func move(at: Vector2, by: Vector2, device := 0) -> void:
	var e := InputEventMouseMotion.new()
	e.device = device
	e.position = at
	e.global_position = at
	e.relative = by
	send(e)


func _run() -> void:
	await process_frame
	root.size = Vector2i(1600, 720)
	root.get_node("/root/SaveSystem").dir = "user://input_test_saves"  # never touch real saves
	root.get_node("/root/GameState").map_name = "lab"
	settings = root.get_node("/root/Settings")
	var net = root.get_node("/root/Net")
	net.pending_load = {}
	net.host(18983, 1, true)
	change_scene_to_file("res://scenes/world.tscn")
	var p: Node = null
	for i in 1200:
		await process_frame
		p = get_first_node_in_group("local_player")
		if p != null and current_scene._world_ready:
			break
	check("lab world loads", p != null)
	if p == null:
		quit(1)
		return
	p.create_character({"profession": "carpenter"})
	p.invulnerable = true
	while current_scene.loading:
		await process_frame
	await frames(30)
	var c: Control = p.controls
	var spot := Vector2(700, 300)

	check("starts on touch", settings.touch)
	c.sprint_held = true
	key(KEY_BACK)
	check("a phone's back key is not a keyboard", settings.touch)
	key(KEY_W)
	check("a game key switches to the keyboard", not settings.touch)
	check("RUN does not stay on with no button for it", not c.sprint_held)
	check("words follow the device", settings.words("touch", "keys") == "keys")
	var wp: Vector2 = c._weapon_pos()
	check("with keys the weapon sits in the corner", wp.x > c.get_viewport_rect().size.x - 130.0 and c.on_weapon(wp), str(wp))
	finger(spot, true)
	finger(spot, false)
	check("a finger switches back", settings.touch)
	check("with touch the weapon is among the buttons", c._weapon_pos() == c.button_at("weapon", c.get_viewport_rect().size)["pos"])
	click(spot, true, InputEvent.DEVICE_ID_EMULATION)
	move(spot, Vector2(40, 0), InputEvent.DEVICE_ID_EMULATION)
	click(spot, false, InputEvent.DEVICE_ID_EMULATION)
	check("the mouse made of a finger changes nothing", settings.touch)
	move(spot, Vector2(40, 0))
	check("a mouse event right after a finger changes nothing", settings.touch)
	await create_timer(1.0).timeout
	move(spot, Vector2(1, 0))
	check("a jitter of the mouse changes nothing", settings.touch)
	move(spot, Vector2(20, 0))
	check("a real mouse switches to the keyboard", not settings.touch)

	finger(spot, true)
	finger(spot, false)
	var edit := LineEdit.new()
	p.hud.add_child(edit)
	edit.grab_focus()
	key(KEY_W)
	check("typing a name does not switch", settings.touch)
	edit.free()

	var panel: Control = load("res://scripts/settings_panel.gd").new()
	p.hud.add_child(panel)
	var tab: Button = panel._tabs.back()
	check("no Keyboard page on a phone", tab.text == "Keyboard" and tab.visible == OS.has_feature("pc"), "%s %s" % [tab.text, tab.visible])
	key(KEY_E)
	check("the Keyboard page is there with a keyboard", tab.visible)
	panel.free()
	finger(spot, true)
	finger(spot, false)

	print("FAILURES: ", fails)
	quit(0 if fails == 0 else 1)
