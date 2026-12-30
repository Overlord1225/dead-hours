extends SceneTree
## Headless UI test: main menu screens, server list storage, settings persistence.
## Run: godot --headless --path <project> --script res://tests/ui_test.gd

const ServerStore := preload("res://scripts/server_store.gd")

var fails := 0
var step := 0
var menu
var settings
var frames := 0
var chat_started := false
var chat_done := false


func check(name: String, cond: bool, detail: String = "") -> void:
	if cond:
		print("PASS  ", name)
	else:
		fails += 1
		print("FAIL  ", name, "  ", detail)


func _process(_delta: float) -> bool:
	frames += 1
	if frames == 1:
		root.get_node("/root/SaveSystem").dir = "user://ui_test_saves"  # never touch real saves
		settings = root.get_node("/root/Settings")
		change_scene_to_file("res://scenes/menu.tscn")
		return false
	if chat_started:
		if chat_done:
			print("---- ui done: ", fails, " failure(s) ----")
			quit(1 if fails > 0 else 0)
		return chat_done
	if frames < 5:
		return false
	menu = current_scene
	# Server address parsing.
	var p := ServerStore.parse_address("play.example.com", 8910)
	check("address without port uses default", p.get("host") == "play.example.com" and p.get("port") == 8910)
	p = ServerStore.parse_address(" 10.0.0.5:9000 ", 8910)
	check("address with port parsed", p.get("host") == "10.0.0.5" and p.get("port") == 9000)
	check("bad port rejected", ServerStore.parse_address("host:abc", 8910).is_empty())
	check("port out of range rejected", ServerStore.parse_address("host:70000", 8910).is_empty())
	check("empty address rejected", ServerStore.parse_address("", 8910).is_empty())
	check("address with spaces rejected", ServerStore.parse_address("a b", 8910).is_empty())

	# Saved list round trip.
	var list: Array = []
	ServerStore.add(list, "Home", "10.0.0.5", 9000)
	ServerStore.add(list, "Home renamed", "10.0.0.5", 9000)
	check("duplicate address updates, not duplicates", list.size() == 1 and list[0]["name"] == "Home renamed")
	var backup := ServerStore.load_all()
	ServerStore.save_all(list)
	var loaded := ServerStore.load_all()
	check("server list saves and loads", loaded.size() == 1 and loaded[0]["port"] == 9000)
	ServerStore.save_all(backup)

	# Menu screens.
	check("menu scene is the main menu", menu != null and menu.get_script() != null)
	var screens: Dictionary = menu._screens
	check("the seven screens exist", screens.keys() == ["main", "maps", "servers", "host", "password", "character", "settings"], str(screens.keys()))
	var offered: Array = screens["main"].find_children("*", "Button", true, false).map(func(b): return b.text)
	check("the main menu offers a game, multiplayer, character and settings",
		offered.has("Multiplayer") and offered.has("Character") and offered.has("Settings")
		and offered.any(func(t): return t == "New game" or t.begins_with("Continue")), str(offered))
	var net = root.get_node("/root/Net")
	check("solo host starts on loopback only", net.host(net.GAME_PORT, 1, true) == OK and net._broadcaster == null)
	net.leave()
	check("local host broadcasts for LAN", net.host() == OK and net._broadcaster != null)
	net.leave()
	check("main screen shown first", screens["main"].visible and not screens["servers"].visible)
	menu._show("servers")
	check("servers screen shows", screens["servers"].visible and not screens["main"].visible)
	menu._show("settings")
	check("settings screen shows", screens["settings"].visible)
	menu._show("main")

	# Settings persistence.
	var old_master: float = settings.master
	settings.master = 0.25
	settings.view_distance = 2
	settings.left_handed = true
	settings.apply()
	settings.master = 1.0
	settings.view_distance = 0
	settings.left_handed = false
	settings.load_settings()
	check("settings reload from disk", is_equal_approx(settings.master, 0.25) and settings.view_distance == 2 and settings.left_handed)
	check("view distance maps to chunk radius", settings.load_radius() == 3)
	check("audio buses exist", AudioServer.get_bus_index("Music") != -1 and AudioServer.get_bus_index("SFX") != -1)
	settings.master = old_master
	settings.view_distance = 1
	settings.left_handed = false
	settings.apply()

	# Version handshake constants.
	check("game version set", net.GAME_VERSION != "" and net.PROTOCOL >= 1)
	check("host counts as verified", net.is_verified(1))
	check("unknown peer is not verified", not net.is_verified(12345))

	chat_started = true
	_chat_ui()
	return false


## The chat panel in a solo game.
func _chat_ui() -> void:
	var net = root.get_node("/root/Net")
	root.get_node("/root/SaveSystem").dir = "user://ui_test_saves"  # the main menu points it at the real saves
	menu.save_root = "user://ui_test_saves/menu"
	net.host(net.GAME_PORT, 1, true)
	change_scene_to_file("res://scenes/world.tscn")
	var p: Node = null
	for i in 600:
		await process_frame
		p = get_first_node_in_group("local_player")
		if p != null and current_scene._world_ready:
			break
	check("solo world loads", p != null)
	if p == null:
		chat_done = true
		return
	p.create_character({"profession": "security_guard"})
	p.invulnerable = true
	await process_frame
	var hud = p.hud
	if not hud.has_method("toggle_chat"):
		check("HUD has a chat panel", false)
		chat_done = true
		return
	hud.toggle_chat(true)
	await process_frame
	check("chat opens and counts as a panel", hud.is_chat_open() and hud.is_panel_open() and not p.controls.enabled)
	var panel = hud.chat_panel
	panel.emoji_grid.get_child(0).pressed.emit()
	check("an emoji goes into the text box", panel.input.text == panel.EMOJI[0], panel.input.text)
	check("24 emoji, one code point each", panel.EMOJI.size() == 24 and panel.EMOJI.all(func(e): return e.length() == 1))
	panel.input.text = "hello " + panel.EMOJI[0]
	panel.submit()
	await process_frame
	check("sent text is cleared and listed", panel.input.text == "" and panel.text().contains("hello"), panel.text())
	check("a bubble shows above the speaker", p._bubble.visible and p._bubble.text.begins_with("hello"))
	p._tick_bubble(6.0)
	check("the bubble goes away", not p._bubble.visible)
	hud.escape()
	check("escape closes chat and does not pause", not hud.is_chat_open() and not hud.is_pause_open() and p.controls.enabled)
	panel.input.text = "again"
	panel.submit()
	await process_frame
	await process_frame
	check("a new line shows as a toast while closed", hud._toast.text.contains("again"), hud._toast.text)
	hud.toggle_chat(true)
	hud.toggle_panel(true)
	check("opening the bag closes chat", not hud.is_chat_open())
	hud.toggle_panel(false)
	await _solo_death(p)
	await _host_settings()
	chat_done = true


func _back_to_menu() -> void:
	current_scene.leave_game()
	for i in 120:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == "res://scenes/menu.tscn":
			break
	menu = current_scene


func _enter_world() -> void:
	for i in 600:
		await process_frame
		if current_scene != null and current_scene.name == "World" and current_scene._world_ready:
			break


## The Game settings screen of a local host, and the difficulty picker of Solo.
func _host_settings() -> void:
	var net = root.get_node("/root/Net")
	var saves = root.get_node("/root/SaveSystem")
	var state = root.get_node("/root/GameState")
	menu = current_scene
	menu.save_root = "user://ui_test_saves/menu"  # never touch real saves
	for dir in ["saves", "saves_solo"]:
		var full: String = menu.save_root.path_join(dir)
		for f in DirAccess.get_files_at(full):
			DirAccess.remove_absolute(full.path_join(f))

	menu._show("servers")
	menu._open_host(true)
	check("Continue without a save stays on the Multiplayer screen", menu._current == "servers" and menu._status.text == "No saved game found.")
	menu._open_host(false)
	var c: Dictionary = menu._host_rules
	check("New game opens the settings with the defaults and starts nothing", menu._current == "host" and c["respawn"].button_pressed
		and c["difficulty"].selected == 1 and not c["keep_inventory"].button_pressed and not c["pvp"].button_pressed
		and not c["whitelist"].button_pressed and menu._host_password.text == "" and net.multiplayer.multiplayer_peer is not ENetMultiplayerPeer)
	c["respawn"].button_pressed = false
	c["difficulty"].selected = 0
	c["pvp"].button_pressed = true
	menu._host_password.text = "  open sesame  "
	menu._start_host()
	check("the chosen settings are in force", not net.rules["respawn"] and net.rules["difficulty"] == "easy" and net.rules["pvp"]
		and net.password == "open sesame" and saves.dir == "user://ui_test_saves/menu/saves", "%s %s" % [net.rules, saves.dir])
	await _enter_world()
	current_scene.save_now()
	await _back_to_menu()
	menu._open_host(true)
	c = menu._host_rules
	check("Continue shows the values of the save", menu._current == "host" and not c["respawn"].button_pressed
		and c["difficulty"].selected == 0 and c["pvp"].button_pressed and menu._host_password.text == "open sesame")
	menu._host_password.text = "   "
	c["pvp"].button_pressed = false
	menu._start_host()
	check("what is chosen wins over the save; spaces are no password", not net.rules["pvp"] and net.password == "")
	await _enter_world()
	await _back_to_menu()

	menu._show("maps")
	check("New game has a difficulty picker on Normal", menu._solo_difficulty.selected == 1)
	menu._solo_difficulty.selected = 2
	menu._start_solo(false)
	var hard: Dictionary = net.rules.duplicate()
	hard["difficulty"] = "normal"
	check("a new solo game on Hard has every other setting at its default", net.solo and net.rules["difficulty"] == "hard"
		and hard == load("res://scripts/server_rules.gd").DEFAULTS and net.password == "", str(net.rules))
	await _enter_world()
	current_scene.save_now()
	await _back_to_menu()
	menu._start_solo(true)
	check("solo Continue uses the difficulty of the save", net.rules["difficulty"] == "hard" and state.map_name == "town")
	await _enter_world()
	await _back_to_menu()


## A solo world ends with its character: the save is deleted and nothing brings it back.
func _solo_death(p: Node) -> void:
	var world = current_scene
	var path := "user://ui_test_saves/world_%d.json" % root.get_node("/root/GameState").world_seed
	world.save_now()
	check("the solo world is saved", FileAccess.file_exists(path))
	p.invulnerable = false
	p._die()
	check("dying solo deletes the save at once", not FileAccess.file_exists(path))
	check("the screen says the world is over", p.hud._death.visible and p.hud._death_title.text == "This world is over"
		and p.hud._death_label.text.begins_with("You lasted until day 1. The save is deleted."), p.hud._death_label.text)
	check("no respawn button", not p.hud._respawn_btn.visible)
	check("no loot bag", not world.built.values().any(func(b): return b["type"] == "lootbag"))
	world.save_now()
	world.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	p.respawn()
	for i in 30:
		await process_frame
	check("neither the file nor the character comes back", not FileAccess.file_exists(path) and p.dead)
	var menu_button: Array = p.hud._death.find_children("*", "Button", true, false).filter(func(b): return b.text == "Main menu")
	check("there is a Main menu button", menu_button.size() == 1)
	if menu_button.size() != 1:
		return
	menu_button[0].pressed.emit()
	for i in 120:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == "res://scenes/menu.tscn":
			break
	check("Main menu loads the menu", current_scene != null and current_scene.scene_file_path == "res://scenes/menu.tscn")
	check("and there is still no save", not FileAccess.file_exists(path))
