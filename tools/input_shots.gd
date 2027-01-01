extends SceneTree
## Windowed: the touch controls and the keyboard and mouse screen, to build/screenshots/review/9_input/.
## Usage: godot --path . --script res://tools/input_shots.gd

var out := ""


func _initialize() -> void:
	_run()


func frames(n: int) -> void:
	for i in n:
		await process_frame


func shot(name: String) -> void:
	await frames(30)
	var path := out.path_join(name + ".png")
	var err := root.get_texture().get_image().save_png(path)
	print("%s %s" % ["wrote" if err == OK else "FAILED to write", path])


func _run() -> void:
	await process_frame
	out = ProjectSettings.globalize_path("res://build/screenshots/review/9_input")
	DirAccess.make_dir_recursive_absolute(out)
	DisplayServer.window_set_size(Vector2i(1600, 720))
	root.get_node("/root/SaveSystem").dir = "user://screenshot_saves"  # never touch real saves
	root.get_node("/root/GameState").map_name = "lab"
	var settings = root.get_node("/root/Settings")
	var kept := {}
	for key in ["button_pos", "button_size", "left_handed", "joystick_size", "stick_shown", "attack_shown"]:
		kept[key] = settings.get(key)
	settings.button_pos = {}
	settings.button_size = 1.0
	settings.left_handed = false
	settings.joystick_size = 1.0
	settings.stick_shown = true
	settings.attack_shown = true
	var net = root.get_node("/root/Net")
	net.pending_load = {}
	net.host(18984, 1, true)
	change_scene_to_file("res://scenes/world.tscn")
	var p: Node = null
	for i in 2000:
		await process_frame
		p = get_first_node_in_group("local_player")
		if p != null and current_scene._world_ready:
			break
	p.create_character({"profession": "carpenter"})
	p.invulnerable = true
	while current_scene.loading:
		await process_frame
	var state = root.get_node("/root/GameState")
	state.time = 12.0
	state.weather = "clear"
	state.weather_until = 1e9
	current_scene._spawn_timer = 1e9
	p.inv.clear()
	p.inv.add("pistol", 1)
	p.inv.add("ammo_9mm", 30)
	p.equip_stack(p.inv.stacks[0])
	await frames(60)
	var c: Control = p.controls
	var hud = p.hud

	for look in [["touch", 1.0, false], ["touch_large", 1.3, false], ["touch_small", 0.8, false], ["touch_left", 1.0, true],
			["touch_left_large", 1.3, true]]:
		settings._use_touch(true)
		settings.button_size = look[1]
		settings.left_handed = look[2]
		c.queue_redraw()
		hud._toast_t = 0.0
		await shot(look[0])
	settings.button_size = 1.0
	settings.left_handed = false

	var editor: Control = load("res://scripts/layout_editor.gd").new()
	var layer := CanvasLayer.new()
	layer.layer = 8
	root.add_child(layer)
	layer.add_child(editor)
	await shot("move_buttons")
	layer.free()

	# By a door, with a keyboard.
	var door: Node3D = get_first_node_in_group("doors")
	if door != null:
		p.position = door.global_position + Vector3(0, -door.global_position.y, 1.0)
		p.rotation.y = PI
	settings._use_touch(false)
	await frames(30)
	hud._toast_t = 0.0
	await shot("keys_door")
	c._hold_weapon(-2, Vector2(800, 360))
	c.wheel_open = true
	c.queue_redraw()
	await shot("keys_wheel")
	c._reset()

	var car: CharacterBody3D = load("res://scripts/vehicle.gd").new()
	car.id = "shot_car"
	car.position = p.position + Vector3(6, 0, 6)
	current_scene.add_child(car)
	await frames(5)
	p.enter_vehicle(car, 0)
	await shot("keys_driving")
	settings._use_touch(true)
	hud._toast_t = 0.0
	await shot("touch_driving")
	p.exit_vehicle()
	settings._use_touch(false)

	hud.toggle_pause(true)
	var panel: Control = hud._pause_settings
	hud._pause_settings.visible = true
	var settings_panels := root.find_children("*", "HBoxContainer", true, false).filter(
		func(n): return n.get_script() != null and n.get_script().resource_path.ends_with("settings_panel.gd"))
	for s in settings_panels:
		if s.is_visible_in_tree():
			s.show_page(2)
			await shot("settings_controls")
			s.show_page(4)
			await shot("settings_keys_pause")
	panel.visible = false
	hud.toggle_pause(false)

	for key in kept:
		settings.set(key, kept[key])
	settings._use_touch(false)
	change_scene_to_file("res://scenes/menu.tscn")
	await frames(30)
	net.leave()
	current_scene._show("settings")
	for s in root.find_children("*", "HBoxContainer", true, false):
		if s.get_script() != null and s.get_script().resource_path.ends_with("settings_panel.gd"):
			s.show_page(4)
	await shot("settings_keys_menu")
	quit(0)
