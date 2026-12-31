extends SceneTree
## Runs the real game windowed and saves the in-game screens to build/screenshots/built_*.png: Status, Gear, Craft,
## and the touch controls. A second argument pair gives another size, saved with its width in the name.
## Usage: godot --path . --script res://tools/ui_shots.gd [-- width height]    (needs a window)

const PORT := 8938  # not the game port, so a running game does not block it

var size := Vector2i(1600, 720)
var tag := ""
var out := ""


func _initialize() -> void:
	_run()


func frames(n: int) -> void:
	for i in n:
		await process_frame


func shot(name: String) -> void:
	await frames(40)
	var path := out.path_join("built_%s%s.png" % [name, tag])
	var err := root.get_texture().get_image().save_png(path)
	print("%s %s" % ["wrote" if err == OK else "FAILED to write", path])


func _run() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	if args.size() >= 2:
		size = Vector2i(int(args[0]), int(args[1]))
		tag = "_%d" % size.x
	out = ProjectSettings.globalize_path("res://build/screenshots")
	DirAccess.make_dir_recursive_absolute(out)
	DisplayServer.window_set_size(size)
	root.get_node("/root/SaveSystem").dir = "user://screenshot_saves"  # never touch real saves
	root.get_node("/root/GameState").map_name = "town"
	var settings = root.get_node("/root/Settings")
	var kept: Dictionary = {"button_pos": settings.button_pos, "button_size": settings.button_size, "left_handed": settings.left_handed}
	settings.button_pos = {}
	settings.button_size = 1.0
	settings.left_handed = false
	var net = root.get_node("/root/Net")
	net.pending_load = {}
	net.host(PORT, 1, true)
	change_scene_to_file("res://scenes/world.tscn")
	var p: Node = null
	for i in 2000:
		await process_frame
		p = get_first_node_in_group("local_player")
		if p != null and current_scene._world_ready:
			break
	p.create_character({"profession": "carpenter", "gender": "male", "hair_style": "short", "beard": "stubble"})
	p.invulnerable = true
	while current_scene.loading:  # the loading screen covers the HUD until the start has settled
		await process_frame
	await frames(60)
	var state = root.get_node("/root/GameState")
	state.time = 12.0
	state.weather = "clear"
	state.weather_until = 1e9
	current_scene._spawn_timer = 1e9
	p.inv.clear()
	for it in [["cloth", 11], ["plank", 8], ["nails", 14], ["bandage", 3], ["antibiotics", 1], ["water_bottle", 1],
			["hammer", 1], ["bat", 1], ["pistol", 1], ["ammo_9mm", 30], ["beanie", 1], ["jacket", 1], ["leather_jacket", 1],
			["raincoat", 1], ["jeans", 1], ["boots", 1], ["raw_chicken", 2]]:
		p.inv.add(it[0], it[1])
	for s in p.inv.stacks:
		if s["id"] in ["beanie", "jacket", "jeans", "boots"]:
			p.wear_stack(s)
		if s["id"] == "bat":
			p.equip_stack(s)
			s["dur"] = 22
		if s["id"] == "jacket":
			s["dur"] = 42
	var hud = p.hud

	# Controls, with everything that can show: a gun in hand and something to use.
	p.equip_stack(p.inv.stacks.filter(func(s): return s["id"] == "pistol")[0])
	await frames(5)
	p.controls.set_use("SEARCH")
	p.near_verb = "SEARCH"
	await shot("controls")
	settings.left_handed = true
	p.controls.queue_redraw()
	await shot("controls_left")
	var editor: Control = load("res://scripts/layout_editor.gd").new()
	hud._root.add_child(editor)
	await shot("layout_left")
	settings.left_handed = false
	editor.queue_redraw()
	await shot("layout")
	editor.queue_free()
	p.equip_stack(p.inv.stacks.filter(func(s): return s["id"] == "bat")[0])

	for w in [["head", "scratch", false], ["torso", "laceration", true], ["arms", "bite", false], ["legs", "fracture", false]]:  # the bitten arm bleeds too
		p._add_wound(w[0], w[1])
		p.wounds[-1]["treated"] = w[2]
	p.infect("arms")
	p.health = 58.0
	p.thirst = 27.0
	p.hunger = 64.0
	p.fatigue = 83.0
	hud._open_health()
	await frames(10)
	hud._toast_t = 0.0
	await shot("status")
	hud.status_screen.pick("arms")
	hud._toast_t = 0.0
	await shot("status_popup")
	p.inv.remove("antibiotics", 1)
	p.inv.remove("bandage", 3)
	hud.status_screen.pick("arms")
	hud._toast_t = 0.0
	await shot("status_none")
	p.wounds.clear()
	p.clear_infection()
	p.health = 100.0
	p.thirst = 80.0
	p.inv.add("antibiotics", 1)
	p.inv.add("bandage", 2)

	hud._on_tab(hud.Tab.GEAR)
	hud._toast_t = 0.0
	await shot("gear")

	hud.show_recipe("barricade_kit")
	hud._toast_t = 0.0
	await shot("craft")
	hud.show_recipe("first_aid_kit")
	hud._toast_t = 0.0
	await shot("craft_missing")
	hud.toggle_panel(false)
	hud.show_cook("stove")
	hud._toast_t = 0.0
	await shot("craft_cook")
	for key in kept:
		settings.set(key, kept[key])
	quit(0)
